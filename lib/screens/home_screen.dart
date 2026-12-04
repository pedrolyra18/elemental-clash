import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/game_controller.dart';
import '../widgets/how_to_play_dialog.dart';
import 'debug_screen.dart';
import 'game_screen.dart';

/// Lobby: nome do jogador, Criar Sala, Entrar na Sala, Como Jogar, Debug.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _nameCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  bool _nameFilled = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _create(GameController game) async {
    final ok = await game.createRoom(_nameCtrl.text);
    if (ok && mounted) _openGame();
  }

  Future<void> _join(GameController game) async {
    final ok = await game.joinRoom(_codeCtrl.text, _nameCtrl.text);
    if (ok && mounted) _openGame();
  }

  Future<void> _playBot(GameController game) async {
    final ok = await game.createBotRoom(_nameCtrl.text);
    if (ok && mounted) _openGame();
  }

  void _openGame() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GameScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();

    // Preenche o nome sugerido uma única vez, após o login anônimo.
    if (!_nameFilled && !game.initializing) {
      _nameCtrl.text = game.playerName;
      _nameFilled = true;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Elemental Clash'),
        actions: [
          IconButton(
            tooltip: 'Como Jogar',
            icon: const Icon(Icons.help_outline),
            onPressed: () => showHowToPlay(context),
          ),
          IconButton(
            tooltip: 'Diagnóstico (Crashlytics)',
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const DebugScreen())),
          ),
        ],
      ),
      body: game.initializing
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 8),
                  const Text('🔥 💧 🌿 🛡️',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 40)),
                  const SizedBox(height: 8),
                  const Text(
                    'Duelo tático de cartas elementais para 2 jogadores',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _nameCtrl,
                    maxLength: 16,
                    decoration: const InputDecoration(
                      labelText: 'Seu nome',
                      prefixIcon: Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: game.busy || game.uid == null ? null : () => _create(game),
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text('Criar Sala'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: game.busy || game.uid == null ? null : () => _playBot(game),
                    icon: const Icon(Icons.smart_toy_outlined),
                    label: const Text('Jogar contra a Máquina'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Row(children: [
                      Expanded(child: Divider()),
                      Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('ou')),
                      Expanded(child: Divider()),
                    ]),
                  ),
                  TextField(
                    controller: _codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 6,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Código da sala (ex.: K9P2)',
                      prefixIcon: Icon(Icons.vpn_key_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: game.busy || game.uid == null ? null : () => _join(game),
                    icon: const Icon(Icons.login),
                    label: const Text('Entrar na Sala'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  ),
                  if (game.busy) ...[
                    const SizedBox(height: 20),
                    const Center(child: CircularProgressIndicator()),
                  ],
                  if (game.errorMessage != null) ...[
                    const SizedBox(height: 20),
                    _ErrorBanner(message: game.errorMessage!, onClose: game.clearError),
                  ],
                  const SizedBox(height: 32),
                  Text(
                    'ID anônimo: ${game.uid ?? '-'}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onClose});
  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.6)),
      ),
      child: Row(children: [
        const Icon(Icons.error_outline, color: Colors.redAccent),
        const SizedBox(width: 8),
        Expanded(child: Text(message)),
        IconButton(onPressed: onClose, icon: const Icon(Icons.close, size: 18)),
      ]),
    );
  }
}
