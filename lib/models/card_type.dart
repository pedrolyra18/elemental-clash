import 'package:flutter/material.dart';

/// Os quatro tipos de carta do Elemental Clash.
///
/// O `name` do enum (fire, water, plant, shield) é o valor gravado no
/// Firestore, então NÃO renomeie os valores sem migrar os dados.
enum CardType {
  fire('Fogo', '🔥', Color(0xFFE5533D), Color(0xFFFF9A3C)),
  water('Água', '💧', Color(0xFF2D7DD2), Color(0xFF6EC3F4)),
  plant('Planta', '🌿', Color(0xFF2E9E5B), Color(0xFF9BD770)),
  shield('Escudo', '🛡️', Color(0xFF6B6F80), Color(0xFFB8BCCB));

  const CardType(this.label, this.emoji, this.colorDark, this.colorLight);

  final String label;
  final String emoji;
  final Color colorDark;
  final Color colorLight;

  bool get isAttack => this != CardType.shield;

  /// Converte o texto salvo no Firestore de volta para o enum.
  static CardType fromName(String value) => CardType.values.byName(value);
}
