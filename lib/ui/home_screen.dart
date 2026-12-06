import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/native_bridge.dart';
import '../models/game_state.dart';
import '../state/game_controller.dart';
import 'deck_screen.dart';
import 'setup_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});
  final GameController controller;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool _perm = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshOverlay();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshOverlay();
  }

  Future<void> _refreshOverlay() async {
    if (!Platform.isAndroid) return;
    try {
      final p = await NativeBridge.hasOverlayPermission();
      final r = await NativeBridge.isOverlayRunning();
      if (mounted) {
        setState(() {
          _perm = p;
          _running = r;
        });
      }
    } catch (_) {}
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _toggleOverlay(bool on) async {
    try {
      if (on) {
        if (!_perm) {
          await NativeBridge.requestOverlayPermission();
          _snack('Разрешите «Поверх других приложений», вернитесь и включите снова');
          return;
        }
        await NativeBridge.startOverlay();
      } else {
        await NativeBridge.stopOverlay();
      }
    } on PlatformException catch (e) {
      _snack('Ошибка: ${e.message ?? e.code}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await _refreshOverlay();
  }

  void _call(Future<void> Function() f) async {
    try {
      await f();
    } on PlatformException catch (e) {
      _snack('Не удалось открыть настройки: ${e.message ?? e.code}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final s = c.state;
        return Scaffold(
          appBar: AppBar(title: const Text('Дурак — Трекер карт')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(60)),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => SetupScreen(controller: c))),
                  icon: const Icon(Icons.add),
                  label: const Text('Новая партия'),
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(60)),
                  onPressed: s == null
                      ? null
                      : () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => DeckScreen(controller: c))),
                  icon: const Icon(Icons.style),
                  label: const Text('Открыть текущую партию'),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    s == null
                        ? 'Активной партии нет'
                        : '${s.deckLabel}, козырь ${s.trumpSuit.symbol}, '
                            'вышло ${s.outCount}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 24),
                if (Platform.isAndroid) ..._androidSection(context),
                if (!Platform.isAndroid)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                          'На iOS системная плавающая кнопка поверх других приложений недоступна. '
                          'Используйте быстрое переключение между игрой и трекером (жест / панель задач) — '
                          'состояние партии сохраняется автоматически.'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _androidSection(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Плавающая кнопка',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(_perm ? Icons.check_circle : Icons.error,
                      color: _perm ? Colors.green : cs.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_perm
                        ? 'Разрешение «Поверх других приложений» выдано'
                        : 'Разрешение «Поверх других приложений» не выдано'),
                  ),
                ],
              ),
              if (!_perm) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => _call(NativeBridge.requestOverlayPermission),
                  child: const Text('Выдать разрешение'),
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Показывать плавающую кнопку'),
                subtitle: Text(_running ? 'Работает' : 'Выключена'),
                value: _running,
                onChanged: _toggleOverlay,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: ExpansionTile(
          title: const Text('Redmi / Xiaomi (MIUI, HyperOS): настройка'),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                '1. Настройки → Приложения → Дурак — Трекер карт → Другие разрешения: '
                'включите «Поверх других приложений» (и, если есть, «Отображать всплывающие окна в фоне»).\n'
                '2. Включите «Автозапуск» для приложения.\n'
                '3. Экономия энергии → «Нет ограничений».\n'
                '4. Закрепите приложение в списке недавних (замок), чтобы система реже его выгружала.\n\n'
                'Работа службы не гарантируется: если система или вы принудительно остановили приложение, '
                'откройте его и снова включите кнопку. Партия при этом сохраняется.'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                    onPressed: () => _call(NativeBridge.openAutostart),
                    child: const Text('Автозапуск')),
                OutlinedButton(
                    onPressed: () => _call(NativeBridge.openBatterySettings),
                    child: const Text('Экономия энергии')),
                OutlinedButton(
                    onPressed: () => _call(NativeBridge.openAppSettings),
                    child: const Text('Настройки приложения')),
              ],
            ),
          ],
        ),
      ),
    ];
  }
}
