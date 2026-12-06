import 'package:flutter/material.dart';

import '../models/game_state.dart';
import '../state/game_controller.dart';
import 'deck_screen.dart';

/// Параметры НЕ запоминаются: при каждой новой партии выбор пустой.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.controller});
  final GameController controller;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  int? _deck;
  int? _trump;
  bool _busy = false;

  Future<void> _start() async {
    if (_deck == null || _trump == null || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.controller.newGame(_deck!, _trump!);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => DeckScreen(controller: widget.controller)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Не удалось начать партию: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _deck != null && _trump != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Новая партия')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Размер колоды',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56)),
              segments: const [
                ButtonSegment(value: 24, label: Text('24 карты')),
                ButtonSegment(value: 36, label: Text('36 карт')),
                ButtonSegment(value: 52, label: Text('52 карты')),
              ],
              selected: _deck == null ? <int>{} : {_deck!},
              onSelectionChanged: (s) =>
                  setState(() => _deck = s.isEmpty ? null : s.first),
            ),
            const SizedBox(height: 24),
            Text('Козырная масть',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final s in Suit.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _SuitTile(
                        suit: s,
                        selected: _trump == s.index,
                        onTap: () => setState(() => _trump = s.index),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_trump != null)
              Text(Suit.values[_trump!].title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 32),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56)),
              onPressed: ready && !_busy ? _start : null,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Начать игру'),
            ),
            if (!ready)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Выберите размер колоды и козырную масть',
                    textAlign: TextAlign.center),
              ),
          ],
        ),
      ),
    );
  }
}

class _SuitTile extends StatelessWidget {
  const _SuitTile(
      {required this.suit, required this.selected, required this.onTap});
  final Suit suit;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: suit.title,
      child: Material(
        color: selected ? const Color(0xFFFFE9A0) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
              color: selected ? const Color(0xFFC9A227) : cs.outlineVariant,
              width: selected ? 3 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            height: 72,
            child: Center(
              child: Text(suit.symbol,
                  style: TextStyle(
                      fontSize: 40,
                      color: suit.isRed
                          ? const Color(0xFFD32F2F)
                          : const Color(0xFF212121))),
            ),
          ),
        ),
      ),
    );
  }
}
