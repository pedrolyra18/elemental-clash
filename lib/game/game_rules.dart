import 'dart:math';

import '../models/card_type.dart';

/// Regras puras do jogo (sem Flutter, sem Firebase) -> fáceis de testar.
///
/// Tabela de vantagens:  Fogo > Planta,  Água > Fogo,  Planta > Água.
/// Escudo não causa dano: reduz o ataque recebido e regenera HP.
class GameRules {
  GameRules._();

  static const int startHp = 100;
  static const int maxHp = 100;
  static const int handSize = 4;
  static const int maxRounds = 20;

  static const int baseDamage = 15; // mesmo elemento (neutro)
  static const int critDamage = 30; // ataque com vantagem (crítico x2)
  static const int weakDamage = 8; // ataque em desvantagem (x0,5)
  static const int blockedDamage = 5; // ataque contra Escudo
  static const int shieldHeal = 5; // Escudo contra ataque
  static const int doubleShieldHeal = 10; // Escudo contra Escudo

  static final Random _random = Random();

  /// `true` se [a] tem vantagem elemental sobre [b].
  static bool beats(CardType a, CardType b) {
    return (a == CardType.fire && b == CardType.plant) ||
        (a == CardType.water && b == CardType.fire) ||
        (a == CardType.plant && b == CardType.water);
  }

  /// Dano que a carta [mine] causa no oponente que jogou [theirs].
  static int damageDealt(CardType mine, CardType theirs) {
    if (mine == CardType.shield) return 0;
    if (theirs == CardType.shield) return blockedDamage;
    if (beats(mine, theirs)) return critDamage;
    if (beats(theirs, mine)) return weakDamage;
    return baseDamage; // mesmo elemento
  }

  /// HP regenerado por quem jogou [mine] contra [theirs].
  static int healFor(CardType mine, CardType theirs) {
    if (mine != CardType.shield) return 0;
    return theirs == CardType.shield ? doubleShieldHeal : shieldHeal;
  }

  /// Gera uma carta aleatória (usada para montar e renovar a mão).
  static CardType randomCard() =>
      CardType.values[_random.nextInt(CardType.values.length)];

  static List<CardType> newHand() =>
      List<CardType>.generate(handSize, (_) => randomCard());

  /// Resolve uma rodada entre o jogador A e o jogador B.
  static RoundOutcome resolve({
    required int hpA,
    required int hpB,
    required CardType cardA,
    required CardType cardB,
  }) {
    final dmgToB = damageDealt(cardA, cardB);
    final dmgToA = damageDealt(cardB, cardA);
    final healA = healFor(cardA, cardB);
    final healB = healFor(cardB, cardA);

    final int newA = (hpA - dmgToA + healA).clamp(0, maxHp).toInt();
    final int newB = (hpB - dmgToB + healB).clamp(0, maxHp).toInt();

    return RoundOutcome(
      newHpA: newA,
      newHpB: newB,
      damageToA: dmgToA,
      damageToB: dmgToB,
      healA: healA,
      healB: healB,
      description: describe(cardA, cardB),
    );
  }

  /// Texto curto para o histórico ("Água apaga Fogo! Dano crítico.").
  static String describe(CardType a, CardType b) {
    if (a == CardType.shield && b == CardType.shield) {
      return 'Escudo x Escudo: ambos regeneram $doubleShieldHeal HP.';
    }
    if (a == CardType.shield || b == CardType.shield) {
      final attack = a == CardType.shield ? b : a;
      return '${attack.label} contra Escudo: ataque bloqueado '
          '(só $blockedDamage de dano) e o Escudo regenera $shieldHeal HP.';
    }
    if (a == b) return '${a.label} x ${b.label}: choque neutro, $baseDamage de dano para cada.';
    final winner = beats(a, b) ? a : b;
    final loser = winner == a ? b : a;
    return '${winner.label} vence ${loser.label}! Crítico de $critDamage '
        '(o contra-ataque causa só $weakDamage).';
  }

  /// Decide o vencedor depois de uma rodada.
  /// Retorna `null` se a partida continua, `'draw'` para empate,
  /// ou o uid do vencedor.
  static String? decideWinner({
    required String uidA,
    required String uidB,
    required int hpA,
    required int hpB,
    required int round,
  }) {
    if (hpA <= 0 && hpB <= 0) return 'draw';
    if (hpA <= 0) return uidB;
    if (hpB <= 0) return uidA;
    if (round >= maxRounds) {
      if (hpA == hpB) return 'draw';
      return hpA > hpB ? uidA : uidB;
    }
    return null;
  }
}

class RoundOutcome {
  const RoundOutcome({
    required this.newHpA,
    required this.newHpB,
    required this.damageToA,
    required this.damageToB,
    required this.healA,
    required this.healB,
    required this.description,
  });

  final int newHpA;
  final int newHpB;
  final int damageToA;
  final int damageToB;
  final int healA;
  final int healB;
  final String description;
}
