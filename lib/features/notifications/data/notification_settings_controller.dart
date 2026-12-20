import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/data/notification_worker.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final notificationSettingsProvider =
    NotifierProvider<NotificationSettingsController, NotificationPreferences>(
      NotificationSettingsController.new,
    );

/// Edits the notification choices. Turning either alert on for the first time
/// asks for the system permission; a refusal leaves the switch off.
class NotificationSettingsController extends Notifier<NotificationPreferences> {
  @override
  NotificationPreferences build() =>
      NotificationPreferences.load(ref.read(sharedPreferencesProvider));

  Future<bool> setNewEpisodes(bool enabled) =>
      _apply(state.copyWith(newEpisodes: enabled), askPermission: enabled);

  Future<bool> setLibraryAlerts(bool enabled) =>
      _apply(state.copyWith(libraryAlerts: enabled), askPermission: enabled);

  Future<bool> setQuietHours(bool enabled) =>
      _apply(state.copyWith(quietHours: enabled), askPermission: false);

  Future<bool> setQuietFrom(int minutes) =>
      _apply(state.copyWith(quietFromMinutes: minutes), askPermission: false);

  Future<bool> setQuietTo(int minutes) =>
      _apply(state.copyWith(quietToMinutes: minutes), askPermission: false);

  Future<bool> _apply(
    NotificationPreferences next, {
    required bool askPermission,
  }) async {
    var granted = true;
    if (askPermission) {
      granted = await NotificationService.instance.requestPermission();
    }
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    state = next;
    await next.save(preferences);
    await NotificationScheduler.sync(next);
    // A refusal keeps the switch on so the centre still records everything.
    return granted;
  }
}
