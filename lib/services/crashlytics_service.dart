import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// Fachada fina sobre o Firebase Crashlytics.
///
/// Três níveis de sinal, do mais leve ao mais grave:
///  1. [log]            -> breadcrumb (texto). NÃO gera relatório sozinho;
///                         aparece na aba "Logs" do próximo erro/crash enviado.
///  2. [recordNonFatal] -> erro tratado. Gera um evento "Non-fatal" no console,
///                         com stack trace, chaves customizadas e logs.
///  3. [forceCrash]     -> crash nativo que encerra o app. Gera um evento
///                         "Crash" (fatal), enviado na próxima abertura do app.
class CrashlyticsService {
  CrashlyticsService({FirebaseCrashlytics? instance})
      : _c = instance ?? FirebaseCrashlytics.instance;

  final FirebaseCrashlytics _c;

  /// Breadcrumb: registra um passo importante da partida.
  Future<void> log(String message) {
    debugPrint('[Crashlytics log] $message');
    return _c.log(message);
  }

  /// Associa os relatórios ao UID anônimo do Firebase Auth.
  Future<void> setUser(String uid) async {
    await _c.setUserIdentifier(uid);
    await _c.setCustomKey('player_uid', uid);
  }

  /// Chaves customizadas: aparecem na aba "Keys" de cada evento.
  /// Mantemos o contexto da partida sempre atualizado.
  Future<void> setGameContext({
    required String roomId,
    required String status,
    required String phase,
    required int round,
    int? myHp,
    int? opponentHp,
  }) async {
    await _c.setCustomKey('room_id', roomId);
    await _c.setCustomKey('room_status', status);
    await _c.setCustomKey('round_phase', phase);
    await _c.setCustomKey('round', round);
    if (myHp != null) await _c.setCustomKey('my_hp', myHp);
    if (opponentHp != null) await _c.setCustomKey('opponent_hp', opponentHp);
  }

  /// Limpa o contexto quando o jogador volta ao menu.
  Future<void> clearGameContext() async {
    await _c.setCustomKey('room_id', 'none');
    await _c.setCustomKey('room_status', 'menu');
    await _c.setCustomKey('round_phase', 'none');
    await _c.setCustomKey('round', 0);
  }

  /// Erro NÃO fatal: o app continua rodando, mas o evento é enviado.
  Future<void> recordNonFatal(
    Object error,
    StackTrace stack, {
    String? reason,
    Map<String, Object> keys = const {},
  }) async {
    for (final entry in keys.entries) {
      await _c.setCustomKey(entry.key, entry.value);
    }
    debugPrint('[Crashlytics non-fatal] $reason: $error');
    await _c.recordError(error, stack, reason: reason, fatal: false);
  }

  /// Crash FATAL nativo (teste). O app fecha imediatamente.
  void forceCrash() => _c.crash();

  Future<bool> get isCollectionEnabled async =>
      _c.isCrashlyticsCollectionEnabled;
}
