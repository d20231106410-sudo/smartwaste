import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

class ReportException implements Exception {
  final String message;
  ReportException(this.message);
  @override
  String toString() => message;
}

class IssueType {
  final String id;
  final String label;
  final IconData icon;
  const IssueType(this.id, this.label, this.icon);
}

/// Status report + paparan
class ReportStatusInfo {
  final String label;
  final Color color;
  final IconData icon;
  const ReportStatusInfo(this.label, this.color, this.icon);
}

/// Badge ikut jumlah points
class ReporterBadge {
  final String name;
  final Color color;
  final int minPoints;
  const ReporterBadge(this.name, this.color, this.minPoints);
}

class ReportService {
  ReportService._();

  // Mesti SAMA dengan Cloud Functions & firestore.rules
  static const int maxReportsPerDay = 3;
  static const double maxGpsAccuracyM = 50;
  static const int minDescription = 20;
  static const int rewardPoints = 50;
  static const int fakeLimit = 3;

  static const List<IssueType> issueTypes = [
    IssueType('illegal_dumping', 'Illegal Dumping', Icons.delete_forever_outlined),
    IssueType('overflowing_bin', 'Overflowing Bin', Icons.delete_sweep_outlined),
    IssueType('missed_collection', 'Missed Collection', Icons.local_shipping_outlined),
    IssueType('open_burning', 'Open Burning', Icons.local_fire_department_outlined),
    IssueType('clogged_drain', 'Drain Clogged by Waste', Icons.water_damage_outlined),
    IssueType('other', 'Other Waste Issue', Icons.report_outlined),
  ];

  static IssueType issueById(String? id) =>
      issueTypes.firstWhere((t) => t.id == id, orElse: () => issueTypes.last);

  static ReportStatusInfo statusInfo(String? status) {
    switch (status) {
      case 'pending_check':
        return const ReportStatusInfo('Checking', Color(0xFF6B7280), Icons.hourglass_top);
      case 'pending_review':
        return const ReportStatusInfo('Waiting Review', Color(0xFF0369A1), Icons.manage_search);
      case 'verified':
        return const ReportStatusInfo('Verified', Color(0xFF059669), Icons.verified);
      case 'fake':
        return const ReportStatusInfo('Marked Fake', Color(0xFFDC2626), Icons.gpp_bad_outlined);
      case 'duplicate':
        return const ReportStatusInfo('Already Reported', Color(0xFFD97706), Icons.copy_all_outlined);
      case 'rejected':
        return const ReportStatusInfo('Rejected', Color(0xFFDC2626), Icons.block);
      default:
        return const ReportStatusInfo('Error', Color(0xFFDC2626), Icons.error_outline);
    }
  }

  static const List<ReporterBadge> badges = [
    ReporterBadge('Gold Eco Reporter', Color(0xFFD4A017), 600),
    ReporterBadge('Silver Eco Reporter', Color(0xFF8A9BA8), 300),
    ReporterBadge('Bronze Eco Reporter', Color(0xFFB87333), 100),
    ReporterBadge('New Reporter', Color(0xFF07875B), 0),
  ];

  static ReporterBadge badgeFor(int points) =>
      badges.firstWhere((b) => points >= b.minPoints);

  static ReporterBadge? nextBadge(int points) {
    final higher = badges.where((b) => b.minPoints > points).toList();
    if (higher.isEmpty) return null;
    return higher.last; // yang paling dekat
  }

  // Email verified?
  static Future<bool> isEmailVerified() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    await user.reload();
    final fresh = FirebaseAuth.instance.currentUser;
    if (fresh != null && fresh.emailVerified) {
      // Refresh token supaya rules nampak email_verified = true
      await fresh.getIdToken(true);
      return true;
    }
    return false;
  }

  static Future<void> sendVerificationEmail() async {
    await FirebaseAuth.instance.currentUser?.sendEmailVerification();
  }

  // Data user (points, banned)
  static Future<Map<String, dynamic>> userData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return {};
    final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    return doc.data() ?? {};
  }

  // Berapa report dalam 24 jam
  static Future<int> reportsInLast24h() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 0;
    final snap = await FirebaseFirestore.instance
        .collection('reports')
        .where('userId', isEqualTo: user.uid)
        .get();
    final since = DateTime.now().subtract(const Duration(hours: 24));
    return snap.docs.where((d) {
      final data = d.data();
      final ts = data['createdAt'];
      return ts is Timestamp &&
          ts.toDate().isAfter(since) &&
          data['status'] != 'rejected';
    }).length;
  }

  // Real Location
  static Future<Position> captureLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw ReportException('Please turn on your location (GPS).');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw ReportException('Location permission is required to submit a report.');
    }

    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        timeLimit: Duration(seconds: 20),
      ),
    );

    if (pos.isMocked) {
      throw ReportException(
        'Fake GPS detected. Please turn off any mock location app to submit a report.',
      );
    }
    if (pos.accuracy > maxGpsAccuracyM) {
      throw ReportException(
        'GPS signal is weak (±${pos.accuracy.round()}m). Move to an open area and try again.',
      );
    }
    return pos;
  }

  // Hantar report
  static Future<String> submit({
    required String imagePath,
    required Position position,
    required String issueType,
    required String description,
    required String locationNote,
    required String aiCategory,
    required double aiConfidence,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw ReportException('Please log in again.');

    if (!await isEmailVerified()) {
      throw ReportException('Please verify your email before reporting.');
    }

    final data = await userData();
    if (data['reportBanned'] == true) {
      throw ReportException('Your account is blocked from reporting due to fake reports.');
    }
    if (await reportsInLast24h() >= maxReportsPerDay) {
      throw ReportException('You can only submit $maxReportsPerDay reports per day.');
    }
    if (description.trim().length < minDescription) {
      throw ReportException('Description must be at least $minDescription characters.');
    }

    final docRef = FirebaseFirestore.instance.collection('reports').doc();
    final storagePath = 'reports/${user.uid}/${docRef.id}.jpg';

    // Upload gambar dulu
    await FirebaseStorage.instance.ref(storagePath).putFile(
          File(imagePath),
          SettableMetadata(contentType: 'image/jpeg'),
        );

    final name = (data['name'] as String?)?.trim().isNotEmpty == true
        ? data['name'] as String
        : (user.displayName ?? user.email!.split('@').first);

    await docRef.set({
      'userId': user.uid,
      'reporterName': name.length > 100 ? name.substring(0, 100) : name,
      'reporterEmail': user.email,
      'issueType': issueType,
      'description': description.trim(),
      'locationNote': locationNote.trim(),
      'lat': position.latitude,
      'lng': position.longitude,
      'accuracy': position.accuracy,
      'isMocked': position.isMocked,
      'imagePath': storagePath,
      'aiCategory': aiCategory,
      'aiConfidence': aiConfidence,
      'status': 'pending_check',
      'createdAt': FieldValue.serverTimestamp(),
    });

    return docRef.id;
  }

  // ADMIN
  static Future<bool> isAdmin() async {
    final data = await userData();
    return data['role'] == 'admin';
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> pendingReports() {
    return FirebaseFirestore.instance
        .collection('reports')
        .where('status', isEqualTo: 'pending_review')
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> reviewedReports() {
    return FirebaseFirestore.instance
        .collection('reports')
        .where('status', whereIn: ['verified', 'fake', 'rejected'])
        .snapshots();
  }

  static Future<String> photoUrl(String imagePath) {
    return FirebaseStorage.instance.ref(imagePath).getDownloadURL();
  }

  /// decision: 'verified' , 'rejected' , 'fake'
  static Future<void> reviewReport({
    required String reportId,
    required String reporterId,
    required String decision,
    String note = '',
  }) async {
    final admin = FirebaseAuth.instance.currentUser;
    if (admin == null) throw ReportException('Please log in again.');
    if (admin.uid == reporterId) {
      throw ReportException('You cannot review your own report.');
    }
    if (!['verified', 'rejected', 'fake'].contains(decision)) {
      throw ReportException('Invalid decision.');
    }

    final trimmed = note.trim();
    await FirebaseFirestore.instance.collection('reports').doc(reportId).update({
      'status': decision,
      'reviewNote': trimmed.length > 300 ? trimmed.substring(0, 300) : trimmed,
      'reviewedBy': admin.uid,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> retryEmail(String reportId) async {
    await FirebaseFirestore.instance
        .collection('reports')
        .doc(reportId)
        .update({'emailStatus': 'retry'});
  }
}