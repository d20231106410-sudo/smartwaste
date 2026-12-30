import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import '../config/email.dart';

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

    // Kecilkan gambar & simpan terus dalam Firestore (tanpa Storage / Blaze)
    final rawBytes = await File(imagePath).readAsBytes();
    final photo = await Isolate.run(() => _compressToBase64(rawBytes));
    if (photo == null) throw ReportException('Unable to read the photo. Please retake.');

    final docRef = FirebaseFirestore.instance.collection('reports').doc();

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
      'photo': photo,
      'aiCategory': aiCategory,
      'aiConfidence': aiConfidence,
      'status': 'pending_review',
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

  /// Gambar report (base64 -> bytes) untuk dipapar
  static Uint8List? photoBytes(Map<String, dynamic> r) {
    final p = r['photo'];
    if (p is! String || p.isEmpty) return null;
    try {
      return base64Decode(p);
    } catch (_) {
      return null;
    }
  }

  /// Gambar <= ~600 KB base64 (Firestore had 1 MB setiap dokumen)
  static String? _compressToBase64(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    var image = img.bakeOrientation(decoded);
    if (image.width > 1000 || image.height > 1000) {
      image = image.width >= image.height
          ? img.copyResize(image, width: 1000)
          : img.copyResize(image, height: 1000);
    }
    for (final q in [70, 60, 50, 40]) {
      final jpg = img.encodeJpg(image, quality: q);
      if (jpg.length <= 450 * 1024) return base64Encode(jpg);
    }
    final small = img.copyResize(image, width: 700);
    return base64Encode(img.encodeJpg(small, quality: 45));
  }

  /// Report lain (isu sama) dalam 100 m / 48 jam: bantu admin kesan duplicate
  static Future<int> nearbySimilarCount(String reportId, Map<String, dynamic> r) async {
    final lat = (r['lat'] as num?)?.toDouble();
    final lng = (r['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return 0;
    final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(hours: 48)));
    final snap = await FirebaseFirestore.instance
        .collection('reports')
        .where('createdAt', isGreaterThanOrEqualTo: since)
        .get();
    return snap.docs.where((d) {
      if (d.id == reportId) return false;
      final o = d.data();
      if (o['issueType'] != r['issueType']) return false;
      final olat = (o['lat'] as num?)?.toDouble();
      final olng = (o['lng'] as num?)?.toDouble();
      if (olat == null || olng == null) return false;
      return _distanceM(lat, lng, olat, olng) <= 100;
    }).length;
  }

  static double _distanceM(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.sqrt(a));
  }

  /// decision: 'verified' | 'rejected' | 'fake'
  /// verified -> +50 points + email pihak berkenaan
  /// fake     -> fakeCount +1 (3 kali = disekat)
  /// Return mesej untuk dipaparkan kepada admin.
  static Future<String> reviewReport({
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

    final db = FirebaseFirestore.instance;
    final reportRef = db.collection('reports').doc(reportId);
    final userRef = db.collection('users').doc(reporterId);
    final rewardRef = userRef.collection('rewards').doc(reportId);
    final trimmed = note.trim();

    await db.runTransaction((tx) async {
      final report = await tx.get(reportRef);
      final user = await tx.get(userRef);
      if (report.data()?['status'] != 'pending_review') {
        throw ReportException('This report has already been reviewed.');
      }
      final issue = issueById(report.data()?['issueType'] as String?);

      final update = <String, dynamic>{
        'status': decision,
        'reviewNote': trimmed.length > 300 ? trimmed.substring(0, 300) : trimmed,
        'reviewedBy': admin.uid,
        'reviewedAt': FieldValue.serverTimestamp(),
      };

      if (decision == 'verified') {
        update['rewardPoints'] = rewardPoints;
        tx.set(rewardRef, {
          'points': rewardPoints,
          'reason': 'Verified report: ${issue.label}',
          'reportId': reportId,
          'createdAt': FieldValue.serverTimestamp(),
        });
        tx.update(userRef, {
          'points': FieldValue.increment(rewardPoints),
          'verifiedReports': FieldValue.increment(1),
        });
      } else if (decision == 'fake') {
        final fakeCount = ((user.data()?['fakeCount'] as num?)?.toInt() ?? 0) + 1;
        tx.update(userRef, {
          'fakeCount': fakeCount,
          'reportBanned': fakeCount >= fakeLimit,
        });
      }

      tx.update(reportRef, update);
    });

    if (decision != 'verified') return 'Decision saved.';

    final sent = await sendReportEmail(reportId);
    return sent
        ? 'Approved. +$rewardPoints points given and email sent to the authority.'
        : 'Approved and points given, but the email failed. Tap "Resend Email".';
  }

  /// Hantar email (Google Apps Script) kepada pihak berkenaan + resit kepada user
  static Future<bool> sendReportEmail(String reportId) async {
    final db = FirebaseFirestore.instance;
    final reportRef = db.collection('reports').doc(reportId);

    Future<void> fail(String why) => reportRef.update({
          'emailStatus': 'failed',
          'emailError': why,
        });

    try {
      if (EmailConfig.appsScriptUrl.startsWith('PASTE')) {
        await fail('Apps Script URL not set in email_config.dart');
        return false;
      }

      final r = (await reportRef.get()).data();
      if (r == null) return false;

      // Pilih pihak berkenaan ikut jenis isu
      final auth = await db.collection('authorities').where('active', isEqualTo: true).get();
      final list = auth.docs.map((d) => d.data()).toList();
      Map<String, dynamic>? authority;
      for (final a in list) {
        final types = (a['issueTypes'] as List?)?.cast<String>() ?? const [];
        if (types.contains(r['issueType'])) {
          authority = a;
          break;
        }
      }
      if (authority == null) {
        for (final a in list) {
          if (a['isDefault'] == true) {
            authority = a;
            break;
          }
        }
      }
      if (authority == null || (authority['email'] as String?)?.isNotEmpty != true) {
        await fail('No authority email set up.');
        return false;
      }

      final created = r['createdAt'];
      final res = await http.post(
        Uri.parse(EmailConfig.appsScriptUrl),
        headers: {'Content-Type': 'text/plain;charset=utf-8'},
        body: jsonEncode({
          'secret': EmailConfig.secret,
          'reportId': reportId,
          'authorityName': authority['name'] ?? 'Pihak Berkenaan',
          'authorityEmail': authority['email'],
          'issueLabel': issueById(r['issueType'] as String?).label,
          'description': r['description'] ?? '',
          'locationNote': r['locationNote'] ?? '',
          'lat': r['lat'],
          'lng': r['lng'],
          'accuracy': r['accuracy'],
          'reporterName': r['reporterName'] ?? '',
          'reporterEmail': r['reporterEmail'] ?? '',
          'aiCategory': r['aiCategory'] ?? '',
          'aiConfidence': r['aiConfidence'] ?? 0,
          'createdAt': created is Timestamp ? created.toDate().toIso8601String() : '',
          'rewardPoints': rewardPoints,
          'photo': r['photo'] ?? '',
        }),
      );

      // Apps Script balas 200 (atau 302 redirect) bila berjaya
      final ok = res.statusCode == 200 || res.statusCode == 302;
      if (ok && res.statusCode == 200 && res.body.contains('"ok":false')) {
        await fail('Apps Script error: ${res.body}');
        return false;
      }
      if (!ok) {
        await fail('HTTP ${res.statusCode}');
        return false;
      }

      await reportRef.update({
        'emailStatus': 'sent',
        'sentTo': authority['name'] ?? authority['email'],
        'sentAt': FieldValue.serverTimestamp(),
        'emailError': FieldValue.delete(),
      });
      return true;
    } catch (e) {
      debugPrint('sendReportEmail error: $e');
      try {
        await fail('Email could not be sent.');
      } catch (_) {}
      return false;
    }
  }
}