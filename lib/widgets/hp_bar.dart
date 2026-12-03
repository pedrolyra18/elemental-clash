import 'package:flutter/material.dart';

import '../game/game_rules.dart';

/// Barra de HP animada: interpola suavemente do valor antigo ao novo.
class HpBar extends StatelessWidget {
  const HpBar({super.key, required this.name, required this.hp, this.subtitle, this.isMe = false});

  final String name;
  final int hp;
  final String? subtitle;
  final bool isMe;

  Color _colorFor(double ratio) {
    if (ratio > 0.5) return Colors.greenAccent.shade400;
    if (ratio > 0.25) return Colors.amber;
    return Colors.redAccent;
  }

  @override
  Widget build(BuildContext context) {
    final double target = (hp / GameRules.maxHp).clamp(0.0, 1.0).toDouble();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isMe ? Colors.amberAccent.withValues(alpha: 0.5) : Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(isMe ? Icons.person : Icons.person_outline, size: 18, color: Colors.white70),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isMe ? '$name (você)' : name,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text('$hp / ${GameRules.maxHp} HP',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: target),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 14,
                backgroundColor: Colors.white10,
                valueColor: AlwaysStoppedAnimation(_colorFor(value)),
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!, style: const TextStyle(color: Colors.white60, fontSize: 13)),
          ],
        ],
      ),
    );
  }
}
