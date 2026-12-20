import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:googleapis/calendar/v3.dart' as gcal;
import 'google_auth.dart';

/// Tambah / buang event dalam Google Calendar user.
/// Guna Google Sign-In
class CalendarService {
  CalendarService._();
  static final CalendarService instance = CalendarService._();

  static const List<String> _scopes = [gcal.CalendarApi.calendarEventsScope];
  static const String _timeZone = 'Asia/Kuala_Lumpur';

  Future<gcal.CalendarApi> _api() async {
    final account = await GoogleAuthService.instance.currentAccount();

    final authClient = account.authorizationClient;
    final authorization = await authClient.authorizationForScopes(_scopes) ??
        await authClient.authorizeScopes(_scopes);

    return gcal.CalendarApi(authorization.authClient(scopes: _scopes));
  }

  Future<bool> requestAccess() async {
    try {
      await _api();
      return true;
    } catch (e) {
      debugPrint('Calendar permission denied: $e');
      return false;
    }
  }

  Future<String?> addEvent({
    required String title,
    required String description,
    required String location,
    required DateTime start,
    DateTime? end,
  }) async {
    final api = await _api();
    final endDate = end ?? start;

    final isAllDay = start.hour == 0 && start.minute == 0 &&
        endDate.hour == 0 && endDate.minute == 0;

    final event = gcal.Event()
      ..summary = title
      ..description = '$description\n\nAdded from SmartWaste app ♻️'
      ..location = location
      ..reminders = gcal.EventReminders(
        useDefault: false,
        overrides: [
          gcal.EventReminder(method: 'popup', minutes: 24 * 60), 
          gcal.EventReminder(method: 'popup', minutes: 60), 
        ],
      );

    if (isAllDay) {

      final s = DateTime.utc(start.year, start.month, start.day);
      final e = DateTime.utc(endDate.year, endDate.month, endDate.day)
          .add(const Duration(days: 1));
      event
        ..start = gcal.EventDateTime(date: s)
        ..end = gcal.EventDateTime(date: e);
    } else {
      final e = endDate.isAfter(start) ? endDate : start.add(const Duration(hours: 2));
      event
        ..start = gcal.EventDateTime(dateTime: start, timeZone: _timeZone)
        ..end = gcal.EventDateTime(dateTime: e, timeZone: _timeZone);
    }

    final created = await api.events.insert(event, 'primary');
    return created.id;
  }

  Future<void> deleteEvent(String eventId) async {
    try {
      final api = await _api();
      await api.events.delete('primary', eventId);
    } catch (e) {
      debugPrint('Calendar delete skipped: $e');
    }
  }
}