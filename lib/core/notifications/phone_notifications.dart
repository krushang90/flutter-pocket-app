import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Phone notification permission, for workout reminders and the "Phone
/// notifications are off" notice. Android uses MainActivity, iPhone the plugin.
class PhoneNotifications {
  static const _channel = MethodChannel('pocket/notifications');

  static IOSFlutterLocalNotificationsPlugin? get _ios =>
      defaultTargetPlatform == TargetPlatform.iOS
          ? FlutterLocalNotificationsPlugin()
              .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin>()
          : null;

  static Future<bool> areEnabled() async {
    try {
      final ios = _ios;
      if (ios != null) return (await ios.checkPermissions())?.isEnabled ?? true;
      final value = await _channel.invokeMethod<bool>('areEnabled');
      return value ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> request() async {
    try {
      final ios = _ios;
      if (ios != null) {
        return await ios.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      }
      final value = await _channel.invokeMethod<bool>('request');
      return value ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openSettings() async {
    try {
      if (_ios != null) {
        await FlutterLocalNotificationsPlugin().openAppNotificationSettings();
        return;
      }
      await _channel.invokeMethod<void>('openSettings');
    } catch (_) {}
  }
}
