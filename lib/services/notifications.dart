import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_plan.dart';
import '../l10n/app_localizations.dart';

class NotificationText {
  const NotificationText(this.title, this.body);

  final String title;
  final String body;

  factory NotificationText.of(L10n l, DayReminder r) {
    String names(Iterable<String> all) {
      final list = all.toList();
      final shown = list.take(3).join(', ');
      return list.length > 3 ? l.andMore(shown, list.length - 3) : shown;
    }

    final lines = [
      if (r.expired.isNotEmpty)
        l.notifyExpired(names(r.expired.map((e) => e.title))),
      if (r.today.isNotEmpty) l.notifyToday(names(r.today.map((e) => e.title))),
      if (r.upcoming.isNotEmpty)
        l.notifySoon(names(r.upcoming.map((e) => e.title))),
      if (r.halfYearCheck) l.notifyCheck,
    ];
    return NotificationText(
      r.badge > 0
          ? l.notifyTitleDue(r.badge)
          : r.halfYearCheck
          ? l.checkTitle
          : l.notifyTitleSoon,
      lines.join('\n'),
    );
  }
}

/// Thin wrapper around the platform plugin; all decisions are made in
/// [planReminders].
class ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Future<void> _queue = Future.value();

  static const _badgeId = 0;

  static int get maxPending => Platform.isIOS ? 60 : 100;

  Future<void> init({void Function()? onOpen}) async {
    tzdata.initializeTimeZones();
    await _updateLocation();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (_) => onOpen?.call(),
    );
    _ready = true;
  }

  Future<void> _updateLocation() async {
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Europe/Berlin'));
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation();
  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation();

  Future<bool> requestPermission() async {
    if (Platform.isIOS) {
      return await _ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return await _android?.requestNotificationsPermission() ?? false;
  }

  Future<bool> isAllowed() async {
    if (Platform.isIOS) {
      return (await _ios?.checkPermissions())?.isEnabled ?? false;
    }
    return await _android?.areNotificationsEnabled() ?? false;
  }

  /// Replaces all pending notifications. Calls are run one after another.
  Future<void> apply(List<DayReminder> plan, L10n l, {required int badgeNow}) {
    return _queue = _queue.then((_) async {
      if (!_ready) return;
      try {
        await _updateLocation();
        await _plugin.cancelAllPendingNotifications();
        if (!await isAllowed()) return;
        for (final (i, r) in plan.indexed) {
          final text = NotificationText.of(l, r);
          final at = r.at;
          await _plugin.zonedSchedule(
            id: i + 1,
            scheduledDate: tz.TZDateTime(
              tz.local,
              at.year,
              at.month,
              at.day,
              at.hour,
              at.minute,
            ),
            title: text.title,
            body: text.body,
            // Inexact: a few minutes do not matter and need no permission.
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            notificationDetails: NotificationDetails(
              android: AndroidNotificationDetails(
                'due',
                l.notifyChannel,
                channelDescription: l.notifyChannelHint,
                number: r.badge,
                styleInformation: BigTextStyleInformation(text.body),
              ),
              iOS: DarwinNotificationDetails(badgeNumber: r.badge),
            ),
          );
        }
        if (Platform.isIOS) {
          await _plugin.show(
            id: _badgeId,
            notificationDetails: NotificationDetails(
              iOS: DarwinNotificationDetails(
                presentAlert: false,
                presentBanner: false,
                presentList: false,
                presentSound: false,
                badgeNumber: badgeNow,
              ),
            ),
          );
        }
      } catch (e) {
        debugPrint('Scheduling reminders failed: $e');
      }
    });
  }
}
