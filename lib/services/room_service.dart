import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

import '../game/game_rules.dart';
import '../models/card_type.dart';
import '../models/room.dart';

/// Erro de regra de jogo (código inválido, jogada duplicada, etc.).
/// A UI mostra a [message] ao usuário.
class GameException implements Exception {
  GameException(this.message);
  final String message;
  @override
  String toString() => 'GameException: $message';
}

/// Toda a lógica multiplayer vive aqui. Não existe servidor próprio:
/// a consistência é garantida por TRANSAÇÕES do Firestore (leitura +
/// validação + escrita atômicas; se dois clientes escrevem ao mesmo tempo,
/// o Firestore repete a transação perdedora com o dado mais novo).
class RoomService {
  RoomService({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  final Random _random = Random.secure();

  /// UID fixo do oponente controlado pela máquina (partida local contra o bot).
  /// As regras do Firestore já permitem que o host escreva na sala inteira.
  static const botUid = 'bot';
  static const botName = 'Máquina 🤖';

  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // sem O/0/I/1
  static const _codeLength = 4;
  static const _maxLogLines = 8;

  CollectionReference<Map<String, dynamic>> get _rooms =>
      _db.collection('rooms');

  // ---------------------------------------------------------------------------
  // Commit-reveal
  // ---------------------------------------------------------------------------

  /// Gera um "salt" aleatório que só existe na memória do jogador.
  String newSalt() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return base64UrlEncode(bytes);
  }

  /// hash = SHA-256("CODE|round|uid|card|salt").
  /// Sem o salt, o oponente não consegue testar as 4 cartas possíveis e
  /// descobrir a escolha a partir do hash.
  static String commitHash({
    required String code,
    required int round,
    required String uid,
    required CardType card,
    required String salt,
  }) {
    final input = '$code|$round|$uid|${card.name}|$salt';
    return sha256.convert(utf8.encode(input)).toString();
  }

  // ---------------------------------------------------------------------------
  // Lobby
  // ---------------------------------------------------------------------------

  String _randomCode() => List.generate(
      _codeLength, (_) => _codeAlphabet[_random.nextInt(_codeAlphabet.length)]).join();

  /// Stream do documento da sala. Emite `null` se a sala for apagada.
  Stream<Room?> watchRoom(String code) {
    return _rooms.doc(code).snapshots().map(
          (snap) => snap.exists ? Room.fromSnapshot(snap) : null,
        );
  }

  /// Cria uma sala nova com código curto e único. Retorna o código.
  Future<String> createRoom({required String uid, required String name}) async {
    for (var attempt = 0; attempt < 6; attempt++) {
      final code = _randomCode();
      final ref = _rooms.doc(code);
      final created = await _db.runTransaction<bool>((tx) async {
        final snap = await tx.get(ref);
        if (snap.exists) return false; // colisão de código: tenta outro
        tx.set(ref, {
          'code': code,
          'status': RoomStatus.waiting,
          'phase': RoundPhase.choosing,
          'round': 1,
          'hostId': uid,
          'guestId': null,
          'playerIds': [uid],
          'players': {
            uid: PlayerState(
              name: name,
              hp: GameRules.startHp,
              hand: GameRules.newHand(),
            ).toMap(),
          },
          'commits': <String, dynamic>{},
          'reveals': <String, dynamic>{},
          'lastRound': null,
          'log': <String>['Sala $code criada por $name.'],
          'winnerId': null,
          'endReason': null,
          'rematch': <String, dynamic>{},
          'leftIds': <String>[],
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return true;
      });
      if (created) return code;
    }
    throw GameException('Não foi possível gerar um código de sala. Tente de novo.');
  }

  /// Entra numa sala existente como segundo jogador.
  Future<void> joinRoom({
    required String code,
    required String uid,
    required String name,
  }) async {
    final ref = _rooms.doc(code);
    await _db.runTransaction<void>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw GameException('Sala $code não encontrada.');
      final room = Room.fromSnapshot(snap);

      // Reconexão: o jogador já faz parte da sala (ex.: reabriu o app).
      if (room.playerIds.contains(uid)) return;

      if (!room.isWaiting || room.guestId != null) {
        throw GameException('A sala $code já está cheia ou em andamento.');
      }
      tx.update(ref, {
        'guestId': uid,
        'playerIds': [room.hostId, uid],
        'players.$uid': PlayerState(
          name: name,
          hp: GameRules.startHp,
          hand: GameRules.newHand(),
        ).toMap(),
        'status': RoomStatus.playing,
        'phase': RoundPhase.choosing,
        'round': 1,
        'log': _appendLog(room.log, '$name entrou. Que comece o duelo!'),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ---------------------------------------------------------------------------
  // Rodada
  // ---------------------------------------------------------------------------

  /// FASE 1 – o jogador envia apenas o HASH da carta escolhida.
  /// Valida: partida em andamento, fase correta, rodada correta e que o
  /// jogador ainda não confirmou nesta rodada (evita jogada duplicada).
  Future<void> commitCard({
    required String code,
    required String uid,
    required int round,
    required String hash,
  }) async {
    final ref = _rooms.doc(code);
    await _db.runTransaction<void>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw GameException('A sala não existe mais.');
      final room = Room.fromSnapshot(snap);

      if (!room.isPlaying) throw GameException('A partida não está em andamento.');
      if (!room.playerIds.contains(uid)) throw GameException('Você não está nesta sala.');
      if (room.round != round || room.phase != RoundPhase.choosing) {
        throw GameException('Esta rodada já foi encerrada.');
      }
      if (room.commits.containsKey(uid)) {
        throw GameException('Você já confirmou uma carta nesta rodada.');
      }

      final updates = <String, Object?>{
        'commits.$uid': hash,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      // Se o oponente já confirmou, as duas escolhas estão "travadas":
      // passamos para a fase de revelação.
      if (room.commits.length == 1) {
        updates['phase'] = RoundPhase.revealing;
      }
      tx.update(ref, updates);
    });
  }

  /// FASE 2 – revela carta + salt. Quem revelar por último resolve a rodada
  /// dentro da mesma transação (verifica os dois hashes, calcula dano/cura,
  /// renova as mãos, avança a rodada ou encerra a partida).
  ///
  /// Retorna `true` se ESTA chamada resolveu a rodada.
  Future<bool> revealCard({
    required String code,
    required String uid,
    required int round,
    required CardType card,
    required String salt,
  }) async {
    final ref = _rooms.doc(code);
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw GameException('A sala não existe mais.');
      final data = snap.data()!;
      final room = Room.fromSnapshot(snap);

      if (!room.isPlaying || room.phase != RoundPhase.revealing || room.round != round) {
        return false; // rodada já resolvida por uma transação anterior
      }
      if (room.revealedIds.contains(uid)) return false;

      final expected = commitHash(code: code, round: round, uid: uid, card: card, salt: salt);
      if (room.commits[uid] != expected) {
        throw GameException('Revelação não confere com a carta confirmada.');
      }

      final reveals = Map<String, dynamic>.from((data['reveals'] as Map?) ?? const {});
      reveals[uid] = {'card': card.name, 'salt': salt};

      // Ainda falta o oponente revelar: só grava a minha revelação.
      if (reveals.length < 2) {
        tx.update(ref, {
          'reveals.$uid': {'card': card.name, 'salt': salt},
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return false;
      }

      // ---- Os dois revelaram: resolver a rodada ----
      final uidA = room.playerIds[0];
      final uidB = room.playerIds[1];
      final cardA = _verifiedReveal(room, code, round, uidA, reveals[uidA]);
      final cardB = _verifiedReveal(room, code, round, uidB, reveals[uidB]);
      final playerA = room.players[uidA]!;
      final playerB = room.players[uidB]!;

      final outcome = GameRules.resolve(
        hpA: playerA.hp,
        hpB: playerB.hp,
        cardA: cardA,
        cardB: cardB,
      );

      final result = RoundResult(
        round: round,
        cards: {uidA: cardA, uidB: cardB},
        damage: {uidA: outcome.damageToA, uidB: outcome.damageToB},
        heal: {uidA: outcome.healA, uidB: outcome.healB},
        description: outcome.description,
      );

      final winner = GameRules.decideWinner(
        uidA: uidA,
        uidB: uidB,
        hpA: outcome.newHpA,
        hpB: outcome.newHpB,
        round: round,
      );

      var log = _appendLog(
        room.log,
        'R$round: ${playerA.name} jogou ${cardA.label}, '
        '${playerB.name} jogou ${cardB.label}. ${outcome.description}',
      );

      final updates = <String, Object?>{
        'players.$uidA': playerA
            .copyWith(hp: outcome.newHpA, hand: _renewHand(playerA.hand, cardA))
            .toMap(),
        'players.$uidB': playerB
            .copyWith(hp: outcome.newHpB, hand: _renewHand(playerB.hand, cardB))
            .toMap(),
        'lastRound': result.toMap(),
        'commits': <String, dynamic>{},
        'reveals': <String, dynamic>{},
        'phase': RoundPhase.choosing,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (winner == null) {
        updates['round'] = round + 1;
      } else {
        final hpOut = outcome.newHpA <= 0 || outcome.newHpB <= 0;
        updates['status'] = RoomStatus.finished;
        updates['winnerId'] = winner;
        updates['endReason'] = hpOut ? 'hp' : 'maxRounds';
        final winnerName = winner == 'draw'
            ? null
            : (winner == uidA ? playerA.name : playerB.name);
        log = _appendLog(
          log,
          winnerName == null ? 'Fim de jogo: EMPATE!' : 'Fim de jogo: $winnerName venceu!',
        );
      }
      updates['log'] = log;

      tx.update(ref, updates);
      return true;
    });
  }

  /// Confere o hash de um jogador e devolve a carta revelada.
  CardType _verifiedReveal(Room room, String code, int round, String uid, Object? raw) {
    if (raw is! Map) throw GameException('Revelação ausente de um jogador.');
    final card = CardType.fromName(raw['card'] as String);
    final salt = raw['salt'] as String;
    final hash = commitHash(code: code, round: round, uid: uid, card: card, salt: salt);
    if (room.commits[uid] != hash) {
      throw GameException('Hash inválido detectado: possível trapaça.');
    }
    if (!room.players[uid]!.hand.contains(card)) {
      throw GameException('Carta jogada não estava na mão do jogador.');
    }
    return card;
  }

  /// Remove a carta jogada e compra uma nova (mão sempre com 4 cartas).
  List<CardType> _renewHand(List<CardType> hand, CardType played) {
    final next = List<CardType>.from(hand);
    final idx = next.indexOf(played);
    if (idx >= 0) {
      next[idx] = GameRules.randomCard(); // nova carta na mesma posição
    }
    return next;
  }

  // ---------------------------------------------------------------------------
  // Pós-partida
  // ---------------------------------------------------------------------------

  /// Pede revanche. Quando os dois pedem, a sala é reiniciada.
  Future<void> requestRematch({required String code, required String uid}) async {
    final ref = _rooms.doc(code);
    await _db.runTransaction<void>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw GameException('A sala não existe mais.');
      final room = Room.fromSnapshot(snap);
      if (!room.isFinished) return;
      if (room.leftIds.isNotEmpty) {
        throw GameException('O oponente saiu da sala. Revanche indisponível.');
      }

      final wants = {...room.rematch, uid};
      if (wants.length < 2) {
        tx.update(ref, {
          'rematch.$uid': true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      // Ambos querem revanche -> reinicia preservando os nomes.
      final players = <String, dynamic>{
        for (final id in room.playerIds)
          id: PlayerState(
            name: room.players[id]!.name,
            hp: GameRules.startHp,
            hand: GameRules.newHand(),
          ).toMap(),
      };
      tx.update(ref, {
        'players': players,
        'status': RoomStatus.playing,
        'phase': RoundPhase.choosing,
        'round': 1,
        'commits': <String, dynamic>{},
        'reveals': <String, dynamic>{},
        'lastRound': null,
        'winnerId': null,
        'endReason': null,
        'rematch': <String, dynamic>{},
        'log': <String>['Revanche iniciada!'],
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Sai da sala. Durante a partida, sair conta como desistência.
  Future<void> leaveRoom({required String code, required String uid}) async {
    final ref = _rooms.doc(code);
    await _db.runTransaction<void>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final room = Room.fromSnapshot(snap);
      if (!room.playerIds.contains(uid)) return;

      if (room.isWaiting) {
        // Ninguém entrou ainda: o host simplesmente apaga a sala.
        tx.delete(ref);
        return;
      }

      final name = room.players[uid]?.name ?? 'Jogador';
      final updates = <String, Object?>{
        'leftIds': FieldValue.arrayUnion([uid]),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (room.isPlaying) {
        updates['status'] = RoomStatus.finished;
        updates['winnerId'] = room.opponentOf(uid);
        updates['endReason'] = 'abandon';
        updates['log'] = _appendLog(room.log, '$name abandonou a partida.');
      }
      tx.update(ref, updates);
    });
  }

  List<String> _appendLog(List<String> log, String line) {
    final next = [...log, line];
    return next.length > _maxLogLines ? next.sublist(next.length - _maxLogLines) : next;
  }
}
