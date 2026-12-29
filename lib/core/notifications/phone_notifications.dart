import 'package:flutter/services.dart';

/// Phone notification permission for the H07 Home banner.
class PhoneNotifications {
  static const _channel = MethodChannel('pocket/notifications');

  static Future<bool> areEnabled() async {
    try {
      final value = await _channel.invokeMethod<bool>('areEnabled');
      return value ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> request() async {
    try {
      final value = await _channel.invokeMethod<bool>('request');
      return value ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<void>('openSettings');
    } catch (_) {}
  }
}
