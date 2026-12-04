import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/card_type.dart';
import '../models/room.dart';
import '../services/auth_service.dart';
import '../services/crashlytics_service.dart';
import '../services/room_service.dart';

/// Segredo local da rodada: a carta escolhida e o salt.
/// NUNCA vai para o Firestore antes da fase de revelação.
class _Secret {
  const _Secret(this.card, this.salt);
  final CardType card;
  final String salt;
}

/// Carta e salt do bot numa rodada específica.
class _BotPick {
  const _BotPick(this.code, this.round, this.secret);
  final String code;
  final int round;
  final _Secret secret;
}

/// Único ChangeNotifier do app (Provider). Faz a ponte entre o stream do
/// Firestore e a UI, guarda o segredo da rodada e registra breadcrumbs.
class GameController extends ChangeNotifier {
  GameController({
    required AuthService auth,
    required RoomService rooms,
    required CrashlyticsService crash,
  })  : _auth = auth,
        _rooms = rooms,
        _crash = crash;

  final AuthService _auth;
  final RoomService _rooms;
  final CrashlyticsService _crash;

  CrashlyticsService get crash => _crash;

  String? uid;
  String playerName = '';
  Room? room;
  String? roomCode;

  /// Índice da carta destacada na mão (seleção local, antes de confirmar).
  int? selectedIndex;

  bool initializing = true;
  bool busy = false;
  String? errorMessage;

  StreamSubscription<Room?>? _sub;
  final Map<String, _Secret> _secrets = {}; // chave: "CODE#round"
  bool _revealInFlight = false;

  // Partida contra a máquina.
  bool _vsBot = false;
  bool _botBusy = false;
  _BotPick? _botPick;
  final Random _botRandom = Random();

  bool get vsBot => _vsBot;

  // ---------------------------------------------------------------------------
  // Getters de conveniência para a UI
  // ---------------------------------------------------------------------------

  PlayerState? get me => (room != null && uid != null) ? room!.players[uid] : null;

  String? get opponentId => (room != null && uid != null) ? room!.opponentOf(uid!) : null;

  PlayerState? get opponent => opponentId == null ? null : room!.players[opponentId];

  bool get iCommitted => room?.commits.containsKey(uid) ?? false;

  bool get opponentCommitted =>
      opponentId != null && (room?.commits.containsKey(opponentId) ?? false);

  bool get canPlay =>
      room != null &&
      room!.isPlaying &&
      room!.phase == RoundPhase.choosing &&
      !iCommitted &&
      !busy;

  bool get iRequestedRematch => room?.rematch.contains(uid) ?? false;

  // ---------------------------------------------------------------------------
  // Inicialização
  // ---------------------------------------------------------------------------

  Future<void> init() async {
    try {
      uid = await _auth.ensureSignedIn();
      playerName = 'Jogador ${uid!.substring(0, 4).toUpperCase()}';
      await _crash.setUser(uid!);
      await _crash.clearGameContext();
      await _crash.log('App iniciado. uid=$uid');
    } catch (e, s) {
      errorMessage = 'Falha no login anônimo. Verifique a conexão e o Firebase.';
      await _crash.recordNonFatal(e, s, reason: 'anonymous_sign_in_failed');
    } finally {
      initializing = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Lobby
  // ---------------------------------------------------------------------------

  Future<bool> createRoom(String name) async {
    if (uid == null) return false;
    return _guard('create_room', () async {
      playerName = _cleanName(name);
      final code = await _rooms.createRoom(uid: uid!, name: playerName);
      await _crash.log('Sala criada: $code');
      _listen(code);
    });
  }

  Future<bool> joinRoom(String rawCode, String name) async {
    if (uid == null) return false;
    final code = rawCode.trim().toUpperCase();
    if (code.length < 4 || code.length > 6) {
      errorMessage = 'O código deve ter de 4 a 6 caracteres.';
      notifyListeners();
      return false;
    }
    return _guard('join_room', () async {
      playerName = _cleanName(name);
      await _rooms.joinRoom(code: code, uid: uid!, name: playerName);
      await _crash.log('Entrou na sala: $code');
      _listen(code);
    });
  }

  /// Cria uma sala e já coloca a máquina como segundo jogador.
  Future<bool> createBotRoom(String name) async {
    if (uid == null) return false;
    return _guard('create_bot_room', () async {
      playerName = _cleanName(name);
      final code = await _rooms.createRoom(uid: uid!, name: playerName);
      await _rooms.joinRoom(code: code, uid: RoomService.botUid, name: RoomService.botName);
      await _crash.log('Sala contra a máquina criada: $code');
      _vsBot = true;
      _botPick = null;
      _listen(code);
    });
  }

  void _listen(String code) {
    _sub?.cancel();
    if (!_vsBot) _botPick = null;
    roomCode = code;
    room = null;
    selectedIndex = null;
    _sub = _rooms.watchRoom(code).listen(
      _onRoom,
      onError: (Object e, StackTrace s) {
        errorMessage = 'Conexão com a sala perdida.';
        _crash.recordNonFatal(e, s, reason: 'room_stream_error', keys: {'room_id': code});
        notifyListeners();
      },
    );
  }

  /// Chamado a cada mudança no documento da sala.
  void _onRoom(Room? next) {
    if (next == null) {
      room = null;
      errorMessage = 'A sala foi encerrada.';
      notifyListeners();
      return;
    }
    final prev = room;
    room = next;

    _crash.setGameContext(
      roomId: next.code,
      status: next.status,
      phase: next.phase,
      round: next.round,
      myHp: me?.hp,
      opponentHp: opponent?.hp,
    );

    // Breadcrumbs das transições de estado.
    if (prev != null && prev.isWaiting && next.isPlaying) {
      _crash.log('Partida iniciada na sala ${next.code}');
    }
    final last = next.lastRound;
    if (last != null && last.round != prev?.lastRound?.round) {
      selectedIndex = null;
      _crash.log('Rodada ${last.round} resolvida: '
          '${last.cards.values.map((c) => c.name).join(' x ')}');
    }
    if (prev != null && !prev.isFinished && next.isFinished) {
      _crash.log('Partida finalizada: winner=${next.winnerId} reason=${next.endReason}');
    }
    if (prev != null && prev.isFinished && next.isPlaying) {
      selectedIndex = null;
      _secrets.clear();
      _crash.log('Revanche iniciada na sala ${next.code}');
    }

    _maybeReveal(next);
    _botAct(next);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Bot (oponente local, escolhe cartas aleatórias)
  // ---------------------------------------------------------------------------

  /// Faz a jogada do bot conforme o estado da sala: confirma uma carta
  /// aleatória da mão, revela quando chega a fase `revealing` e pede revanche
  /// depois que o jogador pediu.
  Future<void> _botAct(Room r) async {
    if (!_vsBot || _botBusy || uid == null) return;
    const bot = RoomService.botUid;
    if (!r.playerIds.contains(bot)) return;

    Future<void> Function()? action;

    if (r.isPlaying && r.phase == RoundPhase.choosing && !r.commits.containsKey(bot)) {
      action = () async {
        // Pequena pausa para parecer que a máquina "pensa".
        await Future<void>.delayed(Duration(milliseconds: 600 + _botRandom.nextInt(900)));
        final cur = room;
        if (!_vsBot ||
            cur == null ||
            cur.code != r.code ||
            !cur.isPlaying ||
            cur.phase != RoundPhase.choosing ||
            cur.commits.containsKey(bot)) {
          return;
        }
        final hand = cur.players[bot]!.hand;
        final card = hand[_botRandom.nextInt(hand.length)];
        final salt = _rooms.newSalt();
        _botPick = _BotPick(cur.code, cur.round, _Secret(card, salt));
        final hash = RoomService.commitHash(
            code: cur.code, round: cur.round, uid: bot, card: card, salt: salt);
        await _rooms.commitCard(code: cur.code, uid: bot, round: cur.round, hash: hash);
        await _crash.log('Bot confirmou carta na rodada ${cur.round}');
      };
    } else if (r.isPlaying &&
        r.phase == RoundPhase.revealing &&
        r.commits.containsKey(bot) &&
        !r.revealedIds.contains(bot)) {
      final pick = _botPick;
      if (pick == null || pick.code != r.code || pick.round != r.round) return;
      action = () async {
        await _rooms.revealCard(
          code: r.code,
          uid: bot,
          round: r.round,
          card: pick.secret.card,
          salt: pick.secret.salt,
        );
      };
    } else if (r.isFinished &&
        r.rematch.contains(uid) &&
        !r.rematch.contains(bot) &&
        r.leftIds.isEmpty) {
      action = () => _rooms.requestRematch(code: r.code, uid: bot);
    }

    if (action == null) return;

    _botBusy = true;
    var failed = false;
    try {
      await action();
    } catch (e, s) {
      failed = true;
      await _crash.recordNonFatal(e, s,
          reason: 'bot_action_failed', keys: {'room_id': r.code, 'round': r.round});
    } finally {
      _botBusy = false;
    }
    // O snapshot pode ter chegado enquanto o bot estava ocupado: reavalia.
    final cur = room;
    if (!failed && _vsBot && cur != null) _botAct(cur);
  }

  // ---------------------------------------------------------------------------
  // Rodada
  // ---------------------------------------------------------------------------

  void selectCard(int index) {
    if (!canPlay) return;
    selectedIndex = index;
    notifyListeners();
  }

  /// Confirma a carta: guarda o segredo localmente e envia SÓ o hash.
  Future<void> confirmCard() async {
    final r = room;
    final hand = me?.hand;
    final idx = selectedIndex;
    if (r == null || hand == null || idx == null || !canPlay) return;

    final card = hand[idx];
    final salt = _rooms.newSalt();
    final key = '${r.code}#${r.round}';
    _secrets[key] = _Secret(card, salt);

    final ok = await _guard('commit_card', () async {
      final hash = RoomService.commitHash(
          code: r.code, round: r.round, uid: uid!, card: card, salt: salt);
      await _rooms.commitCard(code: r.code, uid: uid!, round: r.round, hash: hash);
      await _crash.log('Carta confirmada (hash) na rodada ${r.round}');
    });
    if (!ok) _secrets.remove(key);
  }

  /// Quando a sala entra em `revealing`, revela automaticamente.
  Future<void> _maybeReveal(Room r) async {
    if (uid == null || _revealInFlight) return;
    if (!r.isPlaying || r.phase != RoundPhase.revealing) return;
    if (!r.commits.containsKey(uid) || r.revealedIds.contains(uid)) return;

    final secret = _secrets['${r.code}#${r.round}'];
    if (secret == null) {
      // Ex.: app reiniciado no meio da rodada -> o salt se perdeu.
      errorMessage = 'Sua escolha desta rodada foi perdida (app reiniciado). '
          'Saia da sala para encerrar a partida.';
      await _crash.recordNonFatal(
        StateError('Missing commit secret'),
        StackTrace.current,
        reason: 'reveal_secret_missing',
        keys: {'room_id': r.code, 'round': r.round},
      );
      notifyListeners();
      return;
    }

    _revealInFlight = true;
    try {
      final resolved = await _rooms.revealCard(
        code: r.code,
        uid: uid!,
        round: r.round,
        card: secret.card,
        salt: secret.salt,
      );
      await _crash.log(resolved
          ? 'Rodada ${r.round} resolvida por este dispositivo'
          : 'Carta revelada na rodada ${r.round}');
      _secrets.remove('${r.code}#${r.round - 1}'); // limpa segredos antigos
    } catch (e, s) {
      errorMessage = e is GameException ? e.message : 'Erro ao revelar a carta.';
      await _crash.recordNonFatal(e, s,
          reason: 'reveal_failed', keys: {'room_id': r.code, 'round': r.round});
      notifyListeners();
    } finally {
      _revealInFlight = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Pós-partida
  // ---------------------------------------------------------------------------

  Future<void> requestRematch() async {
    final r = room;
    if (r == null) return;
    await _guard('rematch', () async {
      await _rooms.requestRematch(code: r.code, uid: uid!);
      await _crash.log('Revanche solicitada');
    });
  }

  Future<void> leaveRoom() async {
    final code = roomCode;
    _vsBot = false;
    _botPick = null;
    await _sub?.cancel();
    _sub = null;
    room = null;
    roomCode = null;
    selectedIndex = null;
    _secrets.clear();
    notifyListeners();
    if (code == null || uid == null) return;
    try {
      await _rooms.leaveRoom(code: code, uid: uid!);
      await _crash.log('Saiu da sala $code');
    } catch (e, s) {
      await _crash.recordNonFatal(e, s, reason: 'leave_room_failed', keys: {'room_id': code});
    }
    await _crash.clearGameContext();
  }

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Utilitários
  // ---------------------------------------------------------------------------

  /// Executa uma ação de rede: controla `busy`, converte exceções em
  /// mensagens e registra erros inesperados como NÃO fatais no Crashlytics.
  Future<bool> _guard(String action, Future<void> Function() body) async {
    busy = true;
    errorMessage = null;
    notifyListeners();
    try {
      await body();
      return true;
    } on GameException catch (e) {
      // Erro de regra esperado (ex.: sala cheia): só log, sem relatório.
      errorMessage = e.message;
      await _crash.log('$action rejeitado: ${e.message}');
      return false;
    } catch (e, s) {
      errorMessage = 'Algo deu errado ($action). Tente novamente.';
      await _crash.recordNonFatal(e, s,
          reason: '${action}_failed', keys: {'room_id': roomCode ?? 'none'});
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  String _cleanName(String name) {
    final n = name.trim();
    if (n.isEmpty) return playerName;
    return n.length > 16 ? n.substring(0, 16) : n;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
