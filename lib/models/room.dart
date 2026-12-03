import 'package:cloud_firestore/cloud_firestore.dart';

import 'card_type.dart';

/// Status do ciclo de vida da sala.
class RoomStatus {
  static const waiting = 'waiting'; // só o host está na sala
  static const playing = 'playing'; // partida em andamento
  static const finished = 'finished'; // alguém venceu / empate / abandono
}

/// Fase dentro de uma rodada.
class RoundPhase {
  static const choosing = 'choosing'; // jogadores enviam o HASH da carta
  static const revealing = 'revealing'; // ambos confirmaram: revelam carta + salt
}

/// Estado público de um jogador dentro da sala.
class PlayerState {
  const PlayerState({required this.name, required this.hp, required this.hand});

  final String name;
  final int hp;
  final List<CardType> hand;

  factory PlayerState.fromMap(Map<String, dynamic> map) {
    return PlayerState(
      name: (map['name'] as String?) ?? 'Jogador',
      hp: (map['hp'] as num?)?.toInt() ?? 0,
      hand: ((map['hand'] as List?) ?? const [])
          .map((e) => CardType.fromName(e as String))
          .toList(),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'hp': hp,
        'hand': hand.map((c) => c.name).toList(),
      };

  PlayerState copyWith({int? hp, List<CardType>? hand}) =>
      PlayerState(name: name, hp: hp ?? this.hp, hand: hand ?? this.hand);
}

/// Resultado da última rodada resolvida (exibido como "histórico").
class RoundResult {
  const RoundResult({
    required this.round,
    required this.cards,
    required this.damage,
    required this.heal,
    required this.description,
  });

  final int round;
  final Map<String, CardType> cards; // uid -> carta jogada
  final Map<String, int> damage; // uid -> dano RECEBIDO
  final Map<String, int> heal; // uid -> HP regenerado
  final String description;

  factory RoundResult.fromMap(Map<String, dynamic> map) {
    Map<String, int> ints(Object? raw) => ((raw as Map?) ?? const {})
        .map((k, v) => MapEntry(k as String, (v as num).toInt()));
    return RoundResult(
      round: (map['round'] as num?)?.toInt() ?? 0,
      cards: ((map['cards'] as Map?) ?? const {}).map(
          (k, v) => MapEntry(k as String, CardType.fromName(v as String))),
      damage: ints(map['damage']),
      heal: ints(map['heal']),
      description: (map['description'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'round': round,
        'cards': cards.map((k, v) => MapEntry(k, v.name)),
        'damage': damage,
        'heal': heal,
        'description': description,
      };
}

/// Espelho tipado do documento `rooms/{code}` no Firestore.
class Room {
  const Room({
    required this.code,
    required this.status,
    required this.phase,
    required this.round,
    required this.hostId,
    required this.guestId,
    required this.playerIds,
    required this.players,
    required this.commits,
    required this.revealedIds,
    required this.lastRound,
    required this.log,
    required this.winnerId,
    required this.endReason,
    required this.rematch,
    required this.leftIds,
  });

  final String code;
  final String status;
  final String phase;
  final int round;
  final String hostId;
  final String? guestId;
  final List<String> playerIds;
  final Map<String, PlayerState> players;

  /// uid -> hash SHA-256 da carta escolhida (a carta em si fica oculta).
  final Map<String, String> commits;

  /// uids que já revelaram a carta na fase `revealing`.
  final Set<String> revealedIds;

  final RoundResult? lastRound;
  final List<String> log; // últimas linhas do histórico
  final String? winnerId; // uid do vencedor ou 'draw'
  final String? endReason; // 'hp' | 'maxRounds' | 'abandon'
  final Set<String> rematch; // uids que pediram revanche
  final Set<String> leftIds; // uids que saíram da sala

  bool get isWaiting => status == RoomStatus.waiting;
  bool get isPlaying => status == RoomStatus.playing;
  bool get isFinished => status == RoomStatus.finished;

  String? opponentOf(String uid) {
    for (final id in playerIds) {
      if (id != uid) return id;
    }
    return null;
  }

  factory Room.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) {
    final d = snap.data() ?? <String, dynamic>{};
    final playersRaw = (d['players'] as Map?) ?? const {};
    final revealsRaw = (d['reveals'] as Map?) ?? const {};
    final lastRaw = d['lastRound'];
    return Room(
      code: snap.id,
      status: (d['status'] as String?) ?? RoomStatus.waiting,
      phase: (d['phase'] as String?) ?? RoundPhase.choosing,
      round: (d['round'] as num?)?.toInt() ?? 1,
      hostId: (d['hostId'] as String?) ?? '',
      guestId: d['guestId'] as String?,
      playerIds: List<String>.from((d['playerIds'] as List?) ?? const []),
      players: playersRaw.map((k, v) => MapEntry(
          k as String, PlayerState.fromMap(Map<String, dynamic>.from(v as Map)))),
      commits: ((d['commits'] as Map?) ?? const {})
          .map((k, v) => MapEntry(k as String, v as String)),
      revealedIds: revealsRaw.keys.map((k) => k as String).toSet(),
      lastRound: lastRaw is Map
          ? RoundResult.fromMap(Map<String, dynamic>.from(lastRaw))
          : null,
      log: List<String>.from((d['log'] as List?) ?? const []),
      winnerId: d['winnerId'] as String?,
      endReason: d['endReason'] as String?,
      rematch: ((d['rematch'] as Map?) ?? const {})
          .entries
          .where((e) => e.value == true)
          .map((e) => e.key as String)
          .toSet(),
      leftIds: Set<String>.from((d['leftIds'] as List?) ?? const []),
    );
  }
}
