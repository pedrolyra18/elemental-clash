import 'package:elemental_clash/game/game_rules.dart';
import 'package:elemental_clash/models/card_type.dart';
import 'package:elemental_clash/services/room_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Vantagens elementais', () {
    test('Fogo > Planta, Água > Fogo, Planta > Água', () {
      expect(GameRules.beats(CardType.fire, CardType.plant), isTrue);
      expect(GameRules.beats(CardType.water, CardType.fire), isTrue);
      expect(GameRules.beats(CardType.plant, CardType.water), isTrue);
      expect(GameRules.beats(CardType.plant, CardType.fire), isFalse);
    });

    test('Crítico e contra-ataque fraco', () {
      final r = GameRules.resolve(hpA: 100, hpB: 100, cardA: CardType.water, cardB: CardType.fire);
      expect(r.newHpB, 100 - GameRules.critDamage);
      expect(r.newHpA, 100 - GameRules.weakDamage);
    });

    test('Escudo bloqueia e regenera', () {
      final r = GameRules.resolve(hpA: 50, hpB: 50, cardA: CardType.shield, cardB: CardType.fire);
      expect(r.damageToA, GameRules.blockedDamage);
      expect(r.healA, GameRules.shieldHeal);
      expect(r.damageToB, 0);
    });

    test('HP nunca passa de 100 nem fica negativo', () {
      final heal = GameRules.resolve(hpA: 100, hpB: 100, cardA: CardType.shield, cardB: CardType.shield);
      expect(heal.newHpA, 100);
      final kill = GameRules.resolve(hpA: 10, hpB: 100, cardA: CardType.plant, cardB: CardType.fire);
      expect(kill.newHpA, 0);
    });
  });

  group('Fim de jogo', () {
    test('Vitória, empate e limite de rodadas', () {
      expect(GameRules.decideWinner(uidA: 'a', uidB: 'b', hpA: 0, hpB: 5, round: 3), 'b');
      expect(GameRules.decideWinner(uidA: 'a', uidB: 'b', hpA: 0, hpB: 0, round: 3), 'draw');
      expect(GameRules.decideWinner(uidA: 'a', uidB: 'b', hpA: 40, hpB: 30, round: 3), isNull);
      expect(GameRules.decideWinner(uidA: 'a', uidB: 'b', hpA: 40, hpB: 30, round: GameRules.maxRounds), 'a');
    });
  });

  test('Commit hash é determinístico e depende do salt', () {
    String h(String salt) => RoomService.commitHash(
        code: 'K9P2', round: 1, uid: 'u1', card: CardType.fire, salt: salt);
    expect(h('abc'), h('abc'));
    expect(h('abc'), isNot(h('abd')));
  });
}
