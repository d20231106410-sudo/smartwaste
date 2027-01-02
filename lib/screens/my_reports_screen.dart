import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/report.dart';
import '../widgets/app_back_button.dart';

class MyReportsScreen extends StatelessWidget {
  const MyReportsScreen({super.key});

  static const Color green = Color(0xFF07875B);
  static const Color dark = Color(0xFF20352B);

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('My Reports & Rewards'),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      body: user == null
          ? const Center(child: Text('Please log in to view your reports.'))
          : ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                _rewardCard(user.uid), // penuh sampai hujung screen
                const SizedBox(height: 20),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Report History',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: dark),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _reportList(user.uid),
                ),
              ],
            ),
    );
  }

  // badge 
  Widget _rewardCard(String uid) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
      builder: (context, snap) {
        final data = snap.data?.data() ?? {};
        final points = (data['points'] as num?)?.toInt() ?? 0;
        final verified = (data['verifiedReports'] as num?)?.toInt() ?? 0;
        final fake = (data['fakeCount'] as num?)?.toInt() ?? 0;
        final badge = ReportService.badgeFor(points);
        final next = ReportService.nextBadge(points);
        final progress = next == null
            ? 1.0
            : ((points - badge.minPoints) / (next.minPoints - badge.minPoints)).clamp(0.0, 1.0);

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          // Hijau gelap sikit supaya nampak beza dengan header
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF056043), Color(0xFF07875B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            // Corak icon report & reward, nipis je supaya tulisan jelas
            image: DecorationImage(
              image: AssetImage('assets/images/reward_pattern.png'),
              fit: BoxFit.cover,
              opacity: 0.16,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.military_tech, color: badge.color, size: 46),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          badge.name,
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          '$verified verified report${verified == 1 ? '' : 's'}',
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '$points',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold, fontSize: 26),
                      ),
                      const Text('points', style: TextStyle(color: Colors.white, fontSize: 12)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 12,
                  backgroundColor: const Color(0xFFBFE9D5),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFFD21F)),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                next == null
                    ? 'Highest badge reached. Thank you for keeping your community clean!'
                    : '${next.minPoints - points} more points to ${next.name}',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              if (fake > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Warning: $fake/${ReportService.fakeLimit} reports marked as fake',
                    style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  // List report 
  Widget _reportList(String uid) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('reports')
          .where('userId', isEqualTo: uid)
          .snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final docs = snap.data?.docs.toList() ?? [];
        if (docs.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              children: [
                Icon(Icons.receipt_long_outlined, size: 48, color: Colors.grey),
                SizedBox(height: 10),
                Text(
                  'No reports yet.\nSpot a waste issue? Report it and earn points!',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ],
            ),
          );
        }

        docs.sort((a, b) {
          final ta = a.data()['createdAt'];
          final tb = b.data()['createdAt'];
          final da = ta is Timestamp ? ta.toDate() : DateTime.now();
          final dbb = tb is Timestamp ? tb.toDate() : DateTime.now();
          return dbb.compareTo(da);
        });

        return Column(children: docs.map((d) => _reportTile(d.id, d.data())).toList());
      },
    );
  }

  Widget _reportTile(String id, Map<String, dynamic> r) {
    final issue = ReportService.issueById(r['issueType'] as String?);
    final status = ReportService.statusInfo(r['status'] as String?);
    final ts = r['createdAt'];
    final date = ts is Timestamp ? ts.toDate() : null;
    final dateText = date == null
        ? 'Just now'
        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} '
            '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    final reason = (r['status'] == 'rejected' || r['status'] == 'fake')
        ? ((r['reviewNote'] as String?)?.isNotEmpty == true
            ? r['reviewNote'] as String
            : r['rejectReason'] as String?)
        : r['rejectReason'] as String?;
    final sentTo = r['sentTo'] as String?;
    final reward = (r['rewardPoints'] as num?)?.toInt();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(issue.icon, color: green, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(issue.label,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: dark)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: status.color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(status.icon, size: 14, color: status.color),
                    const SizedBox(width: 4),
                    Text(status.label,
                        style: TextStyle(
                            color: status.color, fontSize: 11, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            (r['description'] as String?) ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('#${id.substring(0, 8).toUpperCase()} • $dateText',
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
              const Spacer(),
              if (reward != null)
                Text('+$reward pts',
                    style: const TextStyle(
                        color: Color(0xFF059669), fontWeight: FontWeight.bold, fontSize: 13)),
            ],
          ),
          if (r['status'] == 'pending_review') ...[
            const SizedBox(height: 6),
            const Text('Waiting for SmartWaste admin to review.',
                style: TextStyle(color: Color(0xFF0369A1), fontSize: 12)),
          ],
          if (r['status'] == 'verified' && sentTo != null) ...[
            const SizedBox(height: 6),
            Text('Verified and emailed to $sentTo.',
                style: const TextStyle(color: Color(0xFF059669), fontSize: 12)),
          ],
          if (reason != null && reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(reason, style: TextStyle(color: status.color, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}