import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../data/game_repository.dart';
import '../models/game_state.dart';

class GameController extends ChangeNotifier with WidgetsBindingObserver {
  GameController(this.repo);

  final GameRepository repo;
  GameState? state;
  bool ready = false;

  int _pending = 0;
  String? _lastJson;
  Timer? _poll;

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    try {
      _apply(await repo.load());
    } catch (_) {
      _apply(null);
    }
    ready = true;
    notifyListeners();
    _startPoll();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
      _startPoll();
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  /// На Android оверлей может менять состояние — опрашиваем (дёшево, 300 мс).
  void _startPoll() {
    if (!Platform.isAndroid) return;
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 300), (_) => refresh());
  }

  void _apply(GameState? s) {
    final j = s?.encode();
    if (j == _lastJson) return;
    _lastJson = j;
    state = s;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (_pending > 0) return;
    try {
      final s = await repo.load();
      if (_pending == 0) _apply(s);
    } catch (_) {}
  }

  Future<void> _optimistic(GameState Function(GameState) local,
      Future<GameState?> Function() remote) async {
    final cur = state;
    if (cur == null) return;
    _pending++;
    _apply(local(cur));
    GameState? res;
    var ok = true;
    try {
      res = await remote();
    } catch (_) {
      ok = false;
    }
    _pending--;
    if (_pending == 0) {
      if (ok) {
        _apply(res);
      } else {
        await refresh();
      }
    }
  }

  Future<void> toggle(int id) =>
      _optimistic((s) => s.toggle(id), () => repo.toggle(id));
  Future<void> undo() => _optimistic((s) => s.undo(), () => repo.undo());
  Future<void> reset() => _optimistic((s) => s.reset(), () => repo.reset());

  Future<void> newGame(int deckSize, int trump) async {
    _pending++;
    try {
      final s = await repo.newGame(deckSize, trump);
      _pending--;
      _apply(s);
    } catch (_) {
      _pending--;
      rethrow;
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
