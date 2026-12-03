import 'package:flutter/material.dart';

import '../game/game_rules.dart';
import '../models/card_type.dart';

/// Modal "Como Jogar" com regras e tabela de vantagens elementais.
Future<void> showHowToPlay(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Como Jogar'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '• Cada jogador começa com ${GameRules.startHp} HP e 4 cartas.\n'
              '• A cada rodada, escolha uma carta e toque em CONFIRMAR. '
              'O oponente não vê sua escolha.\n'
              '• Quando os dois confirmam, as cartas são reveladas ao mesmo tempo.\n'
              '• A carta jogada é substituída por uma nova carta aleatória.\n'
              '• Vence quem zerar o HP do oponente. Se os dois zerarem juntos, é empate.\n'
              '• Após ${GameRules.maxRounds} rodadas, vence quem tiver mais HP.',
            ),
            const SizedBox(height: 16),
            const Text('Vantagens elementais',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            _advantageRow(CardType.fire, CardType.plant),
            _advantageRow(CardType.water, CardType.fire),
            _advantageRow(CardType.plant, CardType.water),
            const SizedBox(height: 12),
            Table(
              border: TableBorder.all(color: Colors.white24),
              columnWidths: const {0: FlexColumnWidth(1.6), 1: FlexColumnWidth(1)},
              children: const [
                TableRow(children: [
                  _Cell('Situação', bold: true),
                  _Cell('Dano', bold: true),
                ]),
                TableRow(children: [
                  _Cell('Ataque com vantagem (crítico)'),
                  _Cell('${GameRules.critDamage}'),
                ]),
                TableRow(children: [
                  _Cell('Ataque em desvantagem'),
                  _Cell('${GameRules.weakDamage}'),
                ]),
                TableRow(children: [
                  _Cell('Mesmo elemento'),
                  _Cell('${GameRules.baseDamage} cada'),
                ]),
                TableRow(children: [
                  _Cell('Ataque contra Escudo'),
                  _Cell('${GameRules.blockedDamage}'),
                ]),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              '🛡️ Escudo não causa dano. Contra um ataque, regenera '
              '${GameRules.shieldHeal} HP. Escudo x Escudo: ambos regeneram '
              '${GameRules.doubleShieldHeal} HP.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Entendi')),
      ],
    ),
  );
}

Widget _advantageRow(CardType winner, CardType loser) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text('${winner.emoji} ${winner.label}  vence  ${loser.emoji} ${loser.label}'),
  );
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.bold = false});
  final String text;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(6),
        child: Text(text,
            style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      );
}
