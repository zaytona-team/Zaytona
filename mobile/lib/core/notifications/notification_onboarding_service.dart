import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_notification_service.dart';

class NotificationOnboardingService {
  NotificationOnboardingService(this._localNotifications);

  final LocalNotificationService _localNotifications;

  static const _welcomeShownKey = 'welcome_notification_shown';

  Future<void> showWelcomeOnce({
    required String title,
    required String body,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (prefs.getBool(_welcomeShownKey) == true) {
        return;
      }

      await _localNotifications.show(
        title: title,
        body: body,
      );

      await prefs.setBool(_welcomeShownKey, true);
    } catch (e) {
      debugPrint('Failed to show welcome notification: $e');
    }
  }
}