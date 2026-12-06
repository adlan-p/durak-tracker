import 'package:flutter/material.dart';

import '../models/game_state.dart';
import '../state/game_controller.dart';
import 'setup_screen.dart';

const _redColor = Color(0xFFD32F2F);
const _blackColor = Color(0xFF212121);

class DeckScreen extends StatelessWidget {
  const DeckScreen({super.key, required this.controller});
  final GameController controller;

  Future<bool> _confirm(BuildContext context, String title, String text) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Да')),
        ],
      ),
    );
    return r ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final s = controller.state;
        return Scaffold(
          appBar: AppBar(title: const Text('Дурак — Трекер карт')),
          body: SafeArea(
            child: s == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Нет активной партии'),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: () => Navigator.of(context)
                                .pushReplacement(MaterialPageRoute(
                                    builder: (_) =>
                                        SetupScreen(controller: controller))),
                            child: const Text('Новая партия'),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [
                      _Counters(state: s),
                      Expanded(child: _Deck(state: s, controller: controller)),
                      _Actions(
                        canUndo: s.history.isNotEmpty,
                        onUndo: controller.undo,
                        onReset: () async {
                          final ok = await _confirm(context, 'Сбросить отметки?',
                              'Все карты снова станут активными. Колода и козырь сохранятся.');
                          if (ok) controller.reset();
                        },
                        onNew: () async {
                          final ok = await _confirm(context, 'Новая партия?',
                              'Текущие отметки и история отмены будут потеряны.');
                          if (ok && context.mounted) {
                            Navigator.of(context).pushReplacement(
                                MaterialPageRoute(
                                    builder: (_) =>
                                        SetupScreen(controller: controller)));
                          }
                        },
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _Counters extends StatelessWidget {
  const _Counters({required this.state});
  final GameState state;

  @override
  Widget build(BuildContext context) {
    final t = state.trumpSuit;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        children: [
          Row(
            children: [
              _tile(context, 'Вышло', '${state.outCount}', null),
              _tile(context, 'Осталось', '${state.remaining}', null),
              _tile(context, 'Козырей ${t.symbol}', '${state.trumpsRemaining}',
                  t.isRed ? _redColor : _blackColor),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                'Вышло козырей: ${state.outTrumps} из ${state.deckSize ~/ 4}',
                style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext c, String label, String value, Color? color) =>
      Expanded(
        child: Card(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                Text(label,
                    style: Theme.of(c).textTheme.labelMedium,
                    textAlign: TextAlign.center),
                Text(value,
                    style: Theme.of(c)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold, color: color)),
              ],
            ),
          ),
        ),
      );
}

class _Deck extends StatelessWidget {
  const _Deck({required this.state, required this.controller});
  final GameState state;
  final GameController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      const pad = 12.0;
      const gap = 6.0;
      final avail = c.maxWidth - pad * 2;
      final full = state.deckSize ~/ 4;
      final alt = full == 13 ? 7 : 5;
      final fullW = (avail - gap * (full - 1)) / full;
      final perRow = fullW >= 36 ? full : alt;
      final cardW = (avail - gap * (perRow - 1)) / perRow;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(pad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final suit in Suit.values) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 6),
                child: Text(
                  '${suit.symbol} ${suit.title}'
                  '${suit.index == state.trump ? '  · козырь' : ''}',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: suit.isRed ? _redColor : _blackColor),
                ),
              ),
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final card in state.cardsOf(suit))
                    _CardTile(
                      card: card,
                      width: cardW,
                      isOut: state.outSet.contains(card.id),
                      isTrump: suit.index == state.trump,
                      onTap: () => controller.toggle(card.id),
                    ),
                ],
              ),
            ],
          ],
        ),
      );
    });
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile(
      {required this.card,
      required this.width,
      required this.isOut,
      required this.isTrump,
      required this.onTap});
  final PlayingCard card;
  final double width;
  final bool isOut;
  final bool isTrump;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = isOut
        ? const Color(0xFFBDBDBD)
        : (isTrump ? const Color(0xFFFFE9A0) : Colors.white);
    final border = isOut
        ? const Color(0xFF9E9E9E)
        : (isTrump ? const Color(0xFFC9A227) : const Color(0xFFB0B0B0));
    final fg = isOut
        ? const Color(0xFF757575)
        : (card.suit.isRed ? _redColor : _blackColor);
    final deco = isOut ? TextDecoration.lineThrough : TextDecoration.none;
    final fs = (width * 0.42).clamp(14.0, 24.0);
    return Semantics(
      button: true,
      label: '${card.rankLabel} ${card.suit.title}'
          '${isOut ? ', вышла' : ''}',
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: border, width: 1.2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: SizedBox(
            width: width,
            height: width * 1.4,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(card.rankLabel,
                    style: TextStyle(
                        fontSize: fs,
                        fontWeight: FontWeight.bold,
                        color: fg,
                        decoration: deco,
                        decorationThickness: 2.5,
                        decorationColor: fg)),
                Text(card.suit.symbol,
                    style: TextStyle(
                        fontSize: fs * 0.9,
                        color: fg,
                        decoration: deco,
                        decorationThickness: 2.5,
                        decorationColor: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions(
      {required this.canUndo,
      required this.onUndo,
      required this.onReset,
      required this.onNew});
  final bool canUndo;
  final VoidCallback onUndo;
  final VoidCallback onReset;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, String l, VoidCallback? f, {bool primary = false}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: () {
              final style = FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(60),
                  padding: const EdgeInsets.symmetric(horizontal: 4));
              final content = Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(i),
                  Text(l, style: const TextStyle(fontSize: 12)),
                ],
              );
              return primary
                  ? FilledButton(
                      style: style, onPressed: f, child: content)
                  : FilledButton.tonal(
                      style: style, onPressed: f, child: content);
            }(),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 4, 9, 8),
      child: Row(
        children: [
          btn(Icons.undo, 'Отменить', canUndo ? onUndo : null, primary: true),
          btn(Icons.restart_alt, 'Сбросить отметки', onReset),
          btn(Icons.add_circle_outline, 'Новая партия', onNew),
        ],
      ),
    );
  }
}
