import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/calendar/v3.dart' as gcal;

/// Tambah / buang event dalam Google Calendar user.
/// Guna Google Sign-In (scope calendar.events sahaja).
class CalendarService {
  CalendarService._();
  static final CalendarService instance = CalendarService._();

  static const List<String> _scopes = [gcal.CalendarApi.calendarEventsScope];
  static const String _timeZone = 'Asia/Kuala_Lumpur';

  static const String _serverClientId =
      '333521048899-atko5gidtuksa4naqhod7pcthjctug9k.apps.googleusercontent.com.apps.googleusercontent.com';

  bool _initialized = false;
  GoogleSignInAccount? _account;

  Future<void> _init() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: _serverClientId);
    _initialized = true;
  }

  /// permission, popup Google akan keluar (kali pertama sahaja).
  Future<gcal.CalendarApi> _api() async {
    await _init();

    // Cuba login dulu (kalau dah pernah login)
    _account ??= await GoogleSignIn.instance.attemptLightweightAuthentication();
    // Kalau belum, minta user pilih akaun Google
    _account ??= await GoogleSignIn.instance.authenticate();

    final authClient = _account!.authorizationClient;
    final authorization = await authClient.authorizationForScopes(_scopes) ??
        await authClient.authorizeScopes(_scopes);

    return gcal.CalendarApi(authorization.authClient(scopes: _scopes));
  }

  /// Minta permission Google Calendar (popup Google).
  /// Return true kalau user ALLOW, false kalau cancel / deny.
  Future<bool> requestAccess() async {
    try {
      await _api();
      return true;
    } catch (e) {
      debugPrint('Calendar permission denied: $e');
      return false;
    }
  }

  /// Tambah event ke calendar "primary". Return eventId Google Calendar.
  Future<String?> addEvent({
    required String title,
    required String description,
    required String location,
    required DateTime start,
    DateTime? end,
  }) async {
    final api = await _api();
    final endDate = end ?? start;

    // Kalau masa 00:00 → anggap all-day event
    final isAllDay = start.hour == 0 && start.minute == 0 &&
        endDate.hour == 0 && endDate.minute == 0;

    final event = gcal.Event()
      ..summary = title
      ..description = '$description\n\nAdded from SmartWaste app ♻️'
      ..location = location
      ..reminders = gcal.EventReminders(
        useDefault: false,
        overrides: [
          gcal.EventReminder(method: 'popup', minutes: 24 * 60), // 1 hari sebelum
          gcal.EventReminder(method: 'popup', minutes: 60), // 1 jam sebelum
        ],
      );

    if (isAllDay) {
      // Untuk all-day, end date Google adalah EXCLUSIVE → +1 hari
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

  /// Buang event dari Google Calendar (bila user un-favourite).
  Future<void> deleteEvent(String eventId) async {
    try {
      final api = await _api();
      await api.events.delete('primary', eventId);
    } catch (e) {
      // Event mungkin dah dipadam manual oleh user — abaikan
      debugPrint('Calendar delete skipped: $e');
    }
  }
}