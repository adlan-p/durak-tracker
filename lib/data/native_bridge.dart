import 'package:flutter/services.dart';

/// Обёртка над MethodChannel. На Android всё состояние партии живёт в Kotlin (GameStore).
class NativeBridge {
  static const MethodChannel _ch = MethodChannel('durak/native');

  static Future<String?> getState() => _ch.invokeMethod<String>('getState');
  static Future<String?> newGame(int deckSize, int trump) => _ch
      .invokeMethod<String>('newGame', {'deckSize': deckSize, 'trump': trump});
  static Future<String?> toggle(int id) =>
      _ch.invokeMethod<String>('toggle', {'id': id});
  static Future<String?> undo() => _ch.invokeMethod<String>('undo');
  static Future<String?> reset() => _ch.invokeMethod<String>('reset');

  static Future<bool> hasOverlayPermission() async =>
      (await _ch.invokeMethod<bool>('hasOverlayPermission')) ?? false;
  static Future<void> requestOverlayPermission() =>
      _ch.invokeMethod<void>('requestOverlayPermission');
  static Future<void> startOverlay() => _ch.invokeMethod<void>('startOverlay');
  static Future<void> stopOverlay() => _ch.invokeMethod<void>('stopOverlay');
  static Future<bool> isOverlayRunning() async =>
      (await _ch.invokeMethod<bool>('isOverlayRunning')) ?? false;
  static Future<void> openAutostart() =>
      _ch.invokeMethod<void>('openAutostart');
  static Future<void> openBatterySettings() =>
      _ch.invokeMethod<void>('openBatterySettings');
  static Future<void> openAppSettings() =>
      _ch.invokeMethod<void>('openAppSettings');
}
