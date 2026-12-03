import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/game_controller.dart';

/// Exceção de exemplo para o teste de erro não fatal.
class DiagnosticTestException implements Exception {
  DiagnosticTestException(this.message);
  final String message;
  @override
  String toString() => 'DiagnosticTestException: $message';
}

/// Painel de diagnóstico do Crashlytics (acessado pelo ícone de inseto).
class DebugScreen extends StatefulWidget {
  const DebugScreen({super.key});

  @override
  State<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  final List<String> _events = [];

  void _note(String text) {
    if (!mounted) return;
    setState(() => _events.insert(0, '${TimeOfDay.now().format(context)}  $text'));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// 1) LOG / breadcrumb: não gera relatório; acompanha o próximo evento.
  Future<void> _breadcrumb(GameController game) async {
    await game.crash.log('Breadcrumb manual do painel de diagnóstico '
        '(sala=${game.roomCode ?? 'nenhuma'})');
    _note('Log (breadcrumb) registrado');
  }

  /// 2) ERRO NÃO FATAL: lança, captura e registra com stack trace + chaves.
  Future<void> _nonFatal(GameController game) async {
    final room = game.room;
    try {
      throw DiagnosticTestException(
          'Erro de teste: estado inconsistente simulado na rodada ${room?.round ?? 0}');
    } catch (e, stack) {
      await game.crash.recordNonFatal(
        e,
        stack,
        reason: 'diagnostic_non_fatal_test',
        keys: {
          'room_id': room?.code ?? 'none',
          'room_status': room?.status ?? 'menu',
          'round': room?.round ?? 0,
          'round_phase': room?.phase ?? 'none',
          'my_hp': game.me?.hp ?? -1,
          'test_trigger': 'debug_screen',
        },
      );
    }
    _note('Erro NÃO fatal enviado (veja "Non-fatals" no console)');
  }

  /// 3) Exceção assíncrona NÃO tratada: capturada pelo
  /// PlatformDispatcher.instance.onError do main.dart (registrada como fatal,
  /// mas o app continua aberto porque é um erro Dart, não nativo).
  void _uncaughtAsync() {
    unawaited(Future<void>.delayed(const Duration(milliseconds: 100), () {
      throw StateError('Exceção assíncrona não tratada (teste)');
    }));
    _note('Exceção assíncrona lançada (capturada pelo handler global)');
  }

  /// 4) CRASH FATAL nativo: o app fecha. O relatório é enviado
  /// na PRÓXIMA vez que o app for aberto.
  Future<void> _fatal(GameController game) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Forçar crash fatal?'),
        content: const Text(
            'O app será encerrado imediatamente. Abra-o de novo para que o '
            'Crashlytics envie o relatório.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Crashar'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await game.crash.log('Crash fatal forçado pelo painel de diagnóstico');
    game.crash.forceCrash();
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final room = game.room;

    return Scaffold(
      appBar: AppBar(title: const Text('Diagnóstico · Crashlytics')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Contexto atual (chaves customizadas)',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('player_uid: ${game.uid ?? '-'}'),
                Text('room_id: ${room?.code ?? 'none'}'),
                Text('room_status: ${room?.status ?? 'menu'}'),
                Text('round: ${room?.round ?? 0}  ·  phase: ${room?.phase ?? 'none'}'),
                FutureBuilder<bool>(
                  future: game.crash.isCollectionEnabled,
                  builder: (_, snap) => Text('Coleta habilitada: ${snap.data ?? '...'}'),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          _DiagButton(
            icon: Icons.notes,
            color: Colors.blueGrey,
            title: '1. Registrar log (breadcrumb)',
            subtitle: 'FirebaseCrashlytics.instance.log(...) – aparece na aba Logs do próximo relatório.',
            onTap: () => _breadcrumb(game),
          ),
          _DiagButton(
            icon: Icons.warning_amber,
            color: Colors.amber,
            title: '2. Registrar erro NÃO fatal',
            subtitle: 'recordError(e, stack, fatal: false) + setCustomKey(room_id, round...).',
            onTap: () => _nonFatal(game),
          ),
          _DiagButton(
            icon: Icons.bolt,
            color: Colors.orange,
            title: '3. Exceção assíncrona não tratada',
            subtitle: 'Cai no PlatformDispatcher.instance.onError configurado no main.dart.',
            onTap: _uncaughtAsync,
          ),
          _DiagButton(
            icon: Icons.dangerous,
            color: Colors.redAccent,
            title: '4. Forçar CRASH FATAL',
            subtitle: 'FirebaseCrashlytics.instance.crash() – encerra o app.',
            onTap: () => _fatal(game),
          ),
          const SizedBox(height: 12),
          const Text(
            'Dica: relatórios podem levar alguns minutos para aparecer em '
            'Firebase Console › Crashlytics. Crashes fatais só são enviados '
            'quando o app é reaberto.',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const Divider(height: 32),
          const Text('Eventos desta sessão', style: TextStyle(fontWeight: FontWeight.bold)),
          for (final e in _events)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(e)),
        ],
      ),
    );
  }
}

class _DiagButton extends StatelessWidget {
  const _DiagButton({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color, size: 32),
        title: Text(title),
        subtitle: Text(subtitle),
        onTap: onTap,
      ),
    );
  }
}
