import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/app_back_button.dart';

class AdminEventsScreen extends StatelessWidget {
  const AdminEventsScreen({super.key});

  static const Color green = Color(0xFF07875B);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Pending Events'),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('community_alerts')
            .where('status', isEqualTo: 'pending')
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            debugPrint('Admin events error: ${snap.error}');
            return const Center(child: Text('Unable to load events. Are you an admin?'));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(
              child: Text('No events waiting for approval.', style: TextStyle(color: Colors.grey)),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            itemBuilder: (_, i) => _EventCard(id: docs[i].id, data: docs[i].data()),
          );
        },
      ),
    );
  }
}

class _EventCard extends StatefulWidget {
  final String id;
  final Map<String, dynamic> data;
  const _EventCard({required this.id, required this.data});

  @override
  State<_EventCard> createState() => _EventCardState();
}

class _EventCardState extends State<_EventCard> {
  static const Color green = Color(0xFF07875B);
  bool _busy = false;

  String _fmt(dynamic v) {
    if (v is! Timestamp) return '-';
    final d = v.toDate();
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  Future<void> _decide(bool approve) async {
    String note = '';
    if (!approve) {
      final controller = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject event'),
          content: TextField(
            controller: controller,
            maxLength: 200,
            decoration: const InputDecoration(hintText: 'Reason (shown to the user)'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reject')),
          ],
        ),
      );
      if (ok != true) return;
      note = controller.text.trim();
      if (note.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please write a reason.')),
          );
        }
        return;
      }
    }

    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance.collection('community_alerts').doc(widget.id).update({
        'isActive': approve,
        'status': approve ? 'approved' : 'rejected',
        'rejectNote': note,
        'reviewedBy': FirebaseAuth.instance.currentUser?.uid,
        'reviewedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(approve ? 'Event approved and published.' : 'Event rejected.')),
        );
      }
    } catch (e) {
      debugPrint('Review event error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to save. Please try again.')),
        );
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final lat = (d['lat'] as num?)?.toDouble();
    final lng = (d['lng'] as num?)?.toDouble();

    Widget row(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: Colors.grey.shade600),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
            ],
          ),
        );

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text((d['title'] as String?) ?? '-',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text((d['description'] as String?) ?? '',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
            row(Icons.category_outlined, (d['category'] as String?) ?? '-'),
            row(Icons.groups_outlined, 'Organizer: ${d['organizer'] ?? '-'}'),
            row(Icons.calendar_today, '${_fmt(d['startDate'])}  –  ${_fmt(d['endDate'])}'),
            row(Icons.place_outlined, (d['location'] as String?) ?? '-'),
            row(Icons.person_outline,
                'Submitted by: ${d['submitterName'] ?? '-'} (${d['submitterEmail'] ?? '-'})'),
            if (lat != null && lng != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: green),
                  onPressed: () => launchUrl(
                    Uri.parse('https://www.google.com/maps?q=$lat,$lng'),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Check on Google Maps'),
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFDC2626)),
                    onPressed: _busy ? null : () => _decide(false),
                    icon: const Icon(Icons.close),
                    label: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: green,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _busy ? null : () => _decide(true),
                    icon: const Icon(Icons.check),
                    label: const Text('Approve'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
