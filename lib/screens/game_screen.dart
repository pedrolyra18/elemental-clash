import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../game/game_rules.dart';
import '../models/room.dart';
import '../providers/game_controller.dart';
import '../widgets/element_card.dart';
import '../widgets/how_to_play_dialog.dart';
import '../widgets/hp_bar.dart';

/// Tela da partida: sala de espera, mesa de jogo e resultado final.
class GameScreen extends StatelessWidget {
  const GameScreen({super.key});

  Future<void> _confirmExit(BuildContext context, GameController game) async {
    final room = game.room;
    final inMatch = room != null && room.isPlaying;
    final leave = !inMatch ||
        (await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Abandonar partida?'),
                content: const Text('Sair agora conta como derrota por desistência.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ficar')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sair')),
                ],
              ),
            ) ??
            false);
    if (!leave) return;
    await game.leaveRoom();
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final room = game.room;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit(context, game);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(room == null ? 'Sala' : 'Sala ${room.code}'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _confirmExit(context, game),
          ),
          actions: [
            IconButton(
              tooltip: 'Como Jogar',
              icon: const Icon(Icons.help_outline),
              onPressed: () => showHowToPlay(context),
            ),
          ],
        ),
        body: SafeArea(child: _body(context, game, room)),
      ),
    );
  }

  Widget _body(BuildContext context, GameController game, Room? room) {
    if (room == null) {
      if (game.errorMessage != null) {
        return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(game.errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _confirmExit(context, game),
              child: const Text('Voltar ao menu'),
            ),
          ]),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }
    if (room.isWaiting) return _WaitingView(code: room.code);
    return Stack(
      fit: StackFit.expand,
      children: [
        const _MatchView(),
        if (room.isFinished) _ResultOverlay(onMenu: () => _confirmExit(context, game)),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Sala de espera
// -----------------------------------------------------------------------------

class _WaitingView extends StatelessWidget {
  const _WaitingView({required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Compartilhe o código com seu oponente:',
              style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 16),
          SelectableText(
            code,
            style: const TextStyle(fontSize: 56, fontWeight: FontWeight.bold, letterSpacing: 10),
          ),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Código copiado!')));
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copiar código'),
          ),
          const SizedBox(height: 32),
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          const Text('Aguardando o segundo jogador entrar...'),
        ]),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Mesa de jogo
// -----------------------------------------------------------------------------

class _MatchView extends StatelessWidget {
  const _MatchView();

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final room = game.room!;
    final me = game.me;
    final opp = game.opponent;
    if (me == null || opp == null) return const Center(child: CircularProgressIndicator());

    final revealing = room.phase == RoundPhase.revealing;
    final oppStatus = room.isFinished
        ? 'Partida encerrada'
        : (game.opponentCommitted ? 'Carta confirmada ✓' : 'Escolhendo uma carta...');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Progresso da partida
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Chip(
              avatar: const Icon(Icons.flag_outlined, size: 18),
              label: Text('Rodada ${room.round} / ${GameRules.maxRounds}'),
            ),
            if (revealing && room.isPlaying)
              const Chip(
                avatar: Icon(Icons.visibility, size: 18),
                label: Text('Revelando...'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        HpBar(name: opp.name, hp: opp.hp, subtitle: oppStatus),
        const SizedBox(height: 16),
        _LastRoundPanel(myId: game.uid!, oppId: game.opponentId!),
        const SizedBox(height: 16),
        HpBar(name: me.name, hp: me.hp, isMe: true, subtitle: _myStatus(game)),
        const SizedBox(height: 20),
        const Text('Sua mão', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (var i = 0; i < me.hand.length; i++)
              ElementCard(
                type: me.hand[i],
                selected: game.selectedIndex == i,
                enabled: game.canPlay,
                onTap: () => game.selectCard(i),
              ),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: game.canPlay && game.selectedIndex != null ? game.confirmCard : null,
          icon: game.busy
              ? const SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.check_circle_outline),
          label: Text(game.iCommitted ? 'Carta confirmada' : 'Confirmar carta'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
        const SizedBox(height: 8),
        // Equivalente ao "Test Crash" do Firebase: derruba o app de verdade
        // (crash fatal nativo). O relatório é enviado na próxima abertura.
        OutlinedButton.icon(
          onPressed: () async {
            await game.crash.log('Test Crash acionado na rodada ${room.round} da sala ${room.code}');
            game.crash.forceCrash();
          },
          icon: const Icon(Icons.bug_report_outlined),
          label: const Text('Test Crash'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
            foregroundColor: Colors.redAccent,
            side: const BorderSide(color: Colors.redAccent),
          ),
        ),
        if (game.errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(game.errorMessage!, style: const TextStyle(color: Colors.redAccent)),
        ],
        const SizedBox(height: 20),
        _HistoryPanel(lines: room.log),
      ],
    );
  }

  String _myStatus(GameController game) {
    final room = game.room!;
    if (room.isFinished) return 'Partida encerrada';
    if (room.phase == RoundPhase.revealing) return 'Cartas travadas. Revelando...';
    if (game.iCommitted) return 'Aguardando o oponente confirmar...';
    if (game.selectedIndex == null) return 'Toque em uma carta para escolher';
    return 'Toque em CONFIRMAR para travar a escolha';
  }
}

/// Mostra as duas cartas da última rodada, reveladas lado a lado.
class _LastRoundPanel extends StatelessWidget {
  const _LastRoundPanel({required this.myId, required this.oppId});
  final String myId;
  final String oppId;

  @override
  Widget build(BuildContext context) {
    final last = context.select<GameController, RoundResult?>((g) => g.room?.lastRound);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(14),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        transitionBuilder: (child, anim) =>
            ScaleTransition(scale: anim, child: FadeTransition(opacity: anim, child: child)),
        child: last == null
            ? const SizedBox(
                key: ValueKey('empty'),
                height: 150,
                child: Center(
                  child: Text('As cartas aparecerão aqui quando\nos dois jogadores confirmarem.',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
                ),
              )
            : Column(
                key: ValueKey(last.round),
                children: [
                  Text('Resultado da rodada ${last.round}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _revealed('Oponente', last, oppId),
                      const Text('VS', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                      _revealed('Você', last, myId),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(last.description, textAlign: TextAlign.center),
                ],
              ),
      ),
    );
  }

  Widget _revealed(String label, RoundResult last, String uid) {
    final dmg = last.damage[uid] ?? 0;
    final heal = last.heal[uid] ?? 0;
    return Column(children: [
      Text(label, style: const TextStyle(color: Colors.white60)),
      const SizedBox(height: 4),
      ElementCard(type: last.cards[uid], width: 64),
      const SizedBox(height: 4),
      if (dmg > 0) Text('-$dmg HP', style: const TextStyle(color: Colors.redAccent)),
      if (heal > 0) Text('+$heal HP', style: const TextStyle(color: Colors.greenAccent)),
      if (dmg == 0 && heal == 0) const Text('0', style: TextStyle(color: Colors.white38)),
    ]);
  }
}

class _HistoryPanel extends StatelessWidget {
  const _HistoryPanel({required this.lines});
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      title: const Text('Histórico'),
      initiallyExpanded: false,
      children: [
        for (final line in lines.reversed)
          ListTile(dense: true, leading: const Icon(Icons.chevron_right, size: 16), title: Text(line)),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Resultado final
// -----------------------------------------------------------------------------

class _ResultOverlay extends StatelessWidget {
  const _ResultOverlay({required this.onMenu});
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final room = game.room!;
    final draw = room.winnerId == 'draw';
    final won = room.winnerId == game.uid;

    final (String title, String emoji, Color color) = draw
        ? ('EMPATE', '🤝', Colors.amber)
        : won
            ? ('VITÓRIA!', '🏆', Colors.greenAccent)
            : ('DERROTA', '💀', Colors.redAccent);

    final reason = switch (room.endReason) {
      'abandon' => won ? 'O oponente abandonou a partida.' : 'Você abandonou a partida.',
      'maxRounds' => 'Limite de ${GameRules.maxRounds} rodadas atingido: decidido pelo HP.',
      _ => 'O HP chegou a zero.',
    };

    final opponentLeft = room.leftIds.isNotEmpty;
    final oppWantsRematch = game.opponentId != null && room.rematch.contains(game.opponentId);

    return Container(
      color: Colors.black.withValues(alpha: 0.75),
      alignment: Alignment.center,
      child: Card(
        margin: const EdgeInsets.all(32),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(emoji, style: const TextStyle(fontSize: 64)),
            Text(title,
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: color)),
            const SizedBox(height: 8),
            Text(reason, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text('${game.me?.hp ?? 0} HP  x  ${game.opponent?.hp ?? 0} HP',
                style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 20),
            if (!opponentLeft)
              FilledButton.icon(
                onPressed: game.iRequestedRematch || game.busy ? null : game.requestRematch,
                icon: const Icon(Icons.replay),
                label: Text(game.iRequestedRematch
                    ? 'Aguardando o oponente...'
                    : (oppWantsRematch ? 'Aceitar revanche' : 'Revanche')),
              )
            else
              const Text('O oponente saiu da sala.', style: TextStyle(color: Colors.white54)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onMenu,
              icon: const Icon(Icons.home_outlined),
              label: const Text('Voltar ao menu'),
            ),
          ]),
        ),
      ),
    );
  }
}
