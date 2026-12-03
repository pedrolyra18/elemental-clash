import 'package:flutter/material.dart';

import '../models/card_type.dart';

/// Carta visual. Quando [faceDown] é true mostra o verso (carta oculta).
class ElementCard extends StatelessWidget {
  const ElementCard({
    super.key,
    required this.type,
    this.selected = false,
    this.enabled = true,
    this.faceDown = false,
    this.onTap,
    this.width = 78,
  });

  final CardType? type;
  final bool selected;
  final bool enabled;
  final bool faceDown;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final height = width * 1.4;
    final showBack = faceDown || type == null;

    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        width: width,
        height: height,
        transform: Matrix4.translationValues(0, selected ? -14 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? Colors.amberAccent : Colors.white24,
            width: selected ? 3 : 1.5,
          ),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: showBack
                ? const [Color(0xFF2B2D42), Color(0xFF4A4E69)]
                : [type!.colorDark, type!.colorLight],
          ),
          boxShadow: [
            BoxShadow(
              color: selected ? Colors.amberAccent.withValues(alpha: 0.5) : Colors.black38,
              blurRadius: selected ? 16 : 6,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Opacity(
          opacity: enabled || showBack ? 1 : 0.45,
          child: showBack
              ? Center(
                  child: Text('?',
                      style: TextStyle(
                          fontSize: width * 0.45,
                          color: Colors.white70,
                          fontWeight: FontWeight.bold)),
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(type!.emoji, style: TextStyle(fontSize: width * 0.42)),
                    const SizedBox(height: 6),
                    Text(
                      type!.label,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: width * 0.16,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
