import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'calendar.dart';

// bila user tekan butang favourite
enum FavResult { added, addedNoCalendar, removed, notLoggedIn, error }

class FavouriteService {
  FavouriteService._();
  static final FavouriteService instance = FavouriteService._();

  CollectionReference<Map<String, dynamic>>? _col() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('favourites');
  }

  // Setting Google Calendar 
  Future<bool?> getCalendarPref() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    final doc =
        await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    return doc.data()?['calendarSync'] as bool?;
  }

  Future<void> setCalendarPref(bool allow) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .set({'calendarSync': allow}, SetOptions(merge: true));
  }

  Future<bool> isFavourite(String alertId) async {
    final col = _col();
    if (col == null) return false;
    return (await col.doc(alertId).get()).exists;
  }

  Stream<Set<String>> favouriteIds() {
    final col = _col();
    if (col == null) return Stream.value(<String>{});
    return col.snapshots().map((s) => s.docs.map((d) => d.id).toSet());
  }

  Future<FavResult> toggle({
    required String alertId,
    required String title,
    required String description,
    required String location,
    required String organizer,
    required bool addToCalendar,
    DateTime? start,
    DateTime? end,
  }) async {
    final col = _col();
    if (col == null) return FavResult.notLoggedIn;

    try {
      final ref = col.doc(alertId);
      final existing = await ref.get();

      // BUANG 
      if (existing.exists) {
        final calId = existing.data()?['calendarEventId'] as String?;
        if (calId != null && calId.isNotEmpty) {
          await CalendarService.instance.deleteEvent(calId);
        }
        await ref.delete();
        return FavResult.removed;
      }

      // TAMBAH 
      String? calendarEventId;
      if (addToCalendar && start != null) {
        try {
          calendarEventId = await CalendarService.instance.addEvent(
            title: title,
            description: 'Organizer: $organizer\n\n$description',
            location: location,
            start: start,
            end: end,
          );
        } catch (e) {
          // User cancel login Google / takde internet → favourite tetap disimpan
          debugPrint('Calendar add failed: $e');
        }
      }

      await ref.set({
        'alertId': alertId,
        'title': title,
        'location': location,
        'startDate': start != null ? Timestamp.fromDate(start) : null,
        'endDate': end != null ? Timestamp.fromDate(end) : null,
        'calendarEventId': calendarEventId,
        'addedAt': FieldValue.serverTimestamp(),
      });

      return calendarEventId != null ? FavResult.added : FavResult.addedNoCalendar;
    } catch (e) {
      debugPrint('Favourite toggle error: $e');
      return FavResult.error;
    }
  }
}