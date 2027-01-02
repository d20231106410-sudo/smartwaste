import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/report.dart';
import '../widgets/app_back_button.dart';

class AdminReviewScreen extends StatelessWidget {
  const AdminReviewScreen({super.key});

  static const Color green = Color(0xFF07875B);

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7FAF8),
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Review Reports'),
          backgroundColor: green,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Pending'),
              Tab(text: 'Reviewed'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _ReportList(stream: ReportService.pendingReports(), oldestFirst: true),
            _ReportList(stream: ReportService.reviewedReports(), oldestFirst: false),
          ],
        ),
      ),
    );
  }
}

class _ReportList extends StatelessWidget {
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  final bool oldestFirst;

  const _ReportList({required this.stream, required this.oldestFirst});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('Unable to load reports. Are you an admin?'));
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());

        final docs = snap.data!.docs.toList();
        if (docs.isEmpty) {
          return const Center(
            child: Text('No reports here.', style: TextStyle(color: Colors.grey)),
          );
        }

        DateTime timeOf(QueryDocumentSnapshot<Map<String, dynamic>> d) {
          final t = d.data()['createdAt'];
          return t is Timestamp ? t.toDate() : DateTime.now();
        }

        docs.sort((a, b) =>
            oldestFirst ? timeOf(a).compareTo(timeOf(b)) : timeOf(b).compareTo(timeOf(a)));

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          itemBuilder: (context, i) {
            final d = docs[i];
            final r = d.data();
            final issue = ReportService.issueById(r['issueType'] as String?);
            final status = ReportService.statusInfo(r['status'] as String?);

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 0,
              color: Colors.white,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: Icon(issue.icon, color: AdminReviewScreen.green),
                title: Text(issue.label, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '${r['reporterName'] ?? '-'} • ${_formatDate(timeOf(d))}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: Text(status.label,
                    style: TextStyle(color: status.color, fontSize: 11, fontWeight: FontWeight.w600)),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AdminReportDetailScreen(reportId: d.id),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

String _formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

class AdminReportDetailScreen extends StatefulWidget {
  final String reportId;
  const AdminReportDetailScreen({super.key, required this.reportId});

  @override
  State<AdminReportDetailScreen> createState() => _AdminReportDetailScreenState();
}

class _AdminReportDetailScreenState extends State<AdminReportDetailScreen> {
  static const Color green = Color(0xFF07875B);
  static const Color dark = Color(0xFF20352B);

  final _noteController = TextEditingController();
  bool _busy = false;
  Uint8List? _photo;
  bool _photoLoaded = false;
  Future<int>? _nearbyFuture;
  Future<DocumentSnapshot<Map<String, dynamic>>>? _reporterFuture;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _decide(Map<String, dynamic> r, String decision) async {
    final labels = {
      'verified': 'Approve & send email to authority?',
      'rejected': 'Reject this report? (no penalty to user)',
      'fake': 'Mark as FAKE? The user will get a warning '
          '(${ReportService.fakeLimit} fakes = blocked).',
    };

    if ((decision == 'rejected' || decision == 'fake') &&
        _noteController.text.trim().isEmpty) {
      _snack('Please write a reason for the user.');
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm'),
        content: Text(labels[decision]!),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes')),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      final msg = await ReportService.reviewReport(
        reportId: widget.reportId,
        reporterId: r['userId'] as String,
        decision: decision,
        note: _noteController.text,
      );
      _snack(msg);
    } on ReportException catch (e) {
      _snack(e.message);
    } catch (e) {
      debugPrint('Review error: $e');
      _snack('Failed to save decision. This report may already be reviewed.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('Report #${widget.reportId.substring(0, 8).toUpperCase()}'),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('reports').doc(widget.reportId).snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final r = snap.data!.data();
          if (r == null) return const Center(child: Text('Report not found.'));

          if (!_photoLoaded) {
            _photo = ReportService.photoBytes(r);
            _photoLoaded = true;
          }
          _nearbyFuture ??= ReportService.nearbySimilarCount(widget.reportId, r);
          _reporterFuture ??= FirebaseFirestore.instance
              .collection('users')
              .doc(r['userId'] as String)
              .get();

          final issue = ReportService.issueById(r['issueType'] as String?);
          final status = ReportService.statusInfo(r['status'] as String?);
          final lat = (r['lat'] as num).toDouble();
          final lng = (r['lng'] as num).toDouble();
          final ts = r['createdAt'];
          final created = ts is Timestamp ? _formatDate(ts.toDate()) : '-';
          final aiCat = (r['aiCategory'] as String?) ?? '';
          final aiConf = (r['aiConfidence'] as num?)?.toDouble() ?? 0;
          final isPending = r['status'] == 'pending_review';

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Photo
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: _photo == null
                    ? Container(
                        height: 220,
                        color: Colors.grey.shade200,
                        child: const Center(child: Text('Photo not available')),
                      )
                    : GestureDetector(
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => Dialog(
                            child: InteractiveViewer(child: Image.memory(_photo!)),
                          ),
                        ),
                        child: Image.memory(_photo!, height: 260, fit: BoxFit.cover),
                      ),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Icon(issue.icon, color: green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(issue.label,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold, color: dark)),
                  ),
                  Text(status.label,
                      style: TextStyle(color: status.color, fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 10),
              Text((r['description'] as String?) ?? '', style: const TextStyle(height: 1.4)),
              const SizedBox(height: 14),

              _info(Icons.person_outline, 'Reporter', '${r['reporterName']} (${r['reporterEmail']})'),
              FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                future: _reporterFuture,
                builder: (context, u) {
                  final d = u.data?.data() ?? {};
                  final v = (d['verifiedReports'] as num?)?.toInt() ?? 0;
                  final f = (d['fakeCount'] as num?)?.toInt() ?? 0;
                  return _info(Icons.history, 'Reporter history',
                      u.hasData ? '$v verified • $f fake' : 'Loading...');
                },
              ),
              _info(Icons.schedule, 'Submitted', created),
              _info(Icons.place_outlined, 'Landmark',
                  ((r['locationNote'] as String?)?.isNotEmpty == true) ? r['locationNote'] : '-'),
              _info(Icons.gps_fixed, 'GPS',
                  '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)} (±${(r['accuracy'] as num).round()}m)'),
              _info(Icons.smart_toy_outlined, 'AI check',
                  aiCat.isEmpty ? 'Not available' : '$aiCat (${(aiConf * 100).toStringAsFixed(0)}%)'),
              FutureBuilder<int>(
                future: _nearbyFuture,
                builder: (context, n) {
                  final c = n.data ?? 0;
                  return _info(
                    Icons.groups_outlined,
                    'Similar reports',
                    !n.hasData
                        ? 'Checking...'
                        : c == 0
                            ? 'No other reports nearby (100 m, 48 h)'
                            : '$c similar report(s) nearby, possible duplicate',
                  );
                },
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: green),
                icon: const Icon(Icons.map_outlined),
                label: const Text('Open in Google Maps'),
                onPressed: () => launchUrl(
                  Uri.parse('https://www.google.com/maps?q=$lat,$lng'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              const SizedBox(height: 18),

              if (isPending) ...[
                const Text('Admin note (required for Reject / Fake)',
                    style: TextStyle(fontWeight: FontWeight.bold, color: dark)),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteController,
                  maxLength: 300,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'E.g. Photo is not clear / Location does not match',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 8),
                _actionButton('Approve & Send Email', Icons.verified, green,
                    () => _decide(r, 'verified')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _actionButton('Reject', Icons.block, const Color(0xFF6B7280),
                          () => _decide(r, 'rejected')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _actionButton('Mark Fake', Icons.gpp_bad_outlined,
                          const Color(0xFFDC2626), () => _decide(r, 'fake')),
                    ),
                  ],
                ),
              ] else ...[
                _info(Icons.rate_review_outlined, 'Admin note',
                    ((r['reviewNote'] as String?)?.isNotEmpty == true) ? r['reviewNote'] : '-'),
                if (r['status'] == 'verified')
                  _info(
                    Icons.mark_email_read_outlined,
                    'Email',
                    r['emailStatus'] == 'sent'
                        ? 'Sent to ${r['sentTo']}'
                        : r['emailStatus'] == 'failed'
                            ? 'Failed: ${r['emailError'] ?? ''}'
                            : 'Sending...',
                  ),
                if (r['status'] == 'verified' && r['emailStatus'] == 'failed')
                  _actionButton('Resend Email', Icons.refresh, green, () async {
                    try {
                      setState(() => _busy = true);
                      final ok = await ReportService.sendReportEmail(widget.reportId);
                      _snack(ok ? 'Email sent.' : 'Email failed again. Check the Apps Script setup.');
                    } catch (_) {
                      _snack('Unable to resend. Please try again.');
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  }),
              ],
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Widget _info(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          SizedBox(
            width: 120,
            child: Text(label,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13, color: dark))),
        ],
      ),
    );
  }

  Widget _actionButton(String text, IconData icon, Color color, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: _busy ? null : onTap,
        icon: Icon(icon),
        label: Text(text),
      ),
    );
  }
}