import 'dart:async';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/game_state.dart';
import 'native_bridge.dart';

/// Единый интерфейс хранения/изменения партии.
abstract class GameRepository {
  Future<GameState?> load();
  Future<GameState?> newGame(int deckSize, int trump);
  Future<GameState?> toggle(int id);
  Future<GameState?> undo();
  Future<GameState?> reset();
}

GameRepository createRepository() =>
    Platform.isAndroid ? AndroidGameRepository() : LocalGameRepository();

/// Android: единственный источник истины — Kotlin GameStore (общий с оверлеем).
class AndroidGameRepository implements GameRepository {
  GameState? _p(String? raw) => GameState.tryParse(raw);

  @override
  Future<GameState?> load() async => _p(await NativeBridge.getState());
  @override
  Future<GameState?> newGame(int d, int t) async =>
      _p(await NativeBridge.newGame(d, t));
  @override
  Future<GameState?> toggle(int id) async => _p(await NativeBridge.toggle(id));
  @override
  Future<GameState?> undo() async => _p(await NativeBridge.undo());
  @override
  Future<GameState?> reset() async => _p(await NativeBridge.reset());
}

/// iOS (и любые другие платформы): локальное хранение через shared_preferences.
class LocalGameRepository implements GameRepository {
  static const _key = 'durak_game_state';
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() f) {
    final c = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        c.complete(await f());
      } catch (e, st) {
        c.completeError(e, st);
      }
    });
    return c.future;
  }

  Future<GameState?> _read() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(_key);
    final s = GameState.tryParse(raw);
    if (s == null && raw != null) await prefs.remove(_key); // повреждено
    return s;
  }

  Future<GameState?> _mutate(GameState? Function(GameState? old) f) =>
      _serial(() async {
        final old = await _read();
        final next = f(old);
        if (!identical(next, old)) {
          final prefs = await SharedPreferences.getInstance();
          if (next == null) {
            await prefs.remove(_key);
          } else {
            await prefs.setString(_key, next.encode());
          }
        }
        return next;
      });

  @override
  Future<GameState?> load() => _serial(_read);

  @override
  Future<GameState?> newGame(int d, int t) => _mutate((old) {
        if ((d != 24 && d != 36 && d != 52) || t < 0 || t > 3) return old;
        return GameState(
            deckSize: d, trump: t, version: (old?.version ?? 0) + 1);
      });

  @override
  Future<GameState?> toggle(int id) => _mutate((s) => s?.toggle(id));
  @override
  Future<GameState?> undo() => _mutate((s) => s?.undo());
  @override
  Future<GameState?> reset() => _mutate((s) => s?.reset());
}
