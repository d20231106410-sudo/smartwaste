import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../widgets/app_back_button.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const Color green = Color(0xFF07875B);

  String _selectedFilter = 'All';
  final List<String> _filters = ['All', 'Domestic', 'Recyclable', 'Bulky', 'E-Waste'];

  Map<String, dynamic> _categoryInfo(String category) {
    switch (category) {
      case 'Recyclable':
        return {
          'icon': Icons.recycling,
          'color': const Color(0xFF059669),
          'bg': const Color(0xFFDCF5E8),
        };
      case 'Bulky':
        return {
          'icon': Icons.weekend_outlined,
          'color': const Color(0xFFD97706),
          'bg': const Color(0xFFFFF0DB),
        };
      case 'E-Waste':
        return {
          'icon': Icons.devices_outlined,
          'color': const Color(0xFF7C3AED),
          'bg': const Color(0xFFECE8FA),
        };
      default: // Domestic
        return {
          'icon': Icons.delete_outline,
          'color': const Color(0xFF374151),
          'bg': const Color(0xFFE5E7EB),
        };
    }
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return 'Today, ${_timeStr(dt)}';
    if (diff.inDays == 1) return 'Yesterday, ${_timeStr(dt)}';
    return '${dt.day}/${dt.month}/${dt.year}, ${_timeStr(dt)}';
  }

  String _timeStr(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour < 12 ? 'AM' : 'PM';
    return '$hour:$min $period';
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(child: Text('Please login first.')),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('History'),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('scan_history')
            .where('userId', isEqualTo: user.uid)
            .snapshots(), // susun dalam app (takyah composite index)
        builder: (context, snapshot) {
          // Loading
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // Error
          if (snapshot.hasError) {
            debugPrint('History error: ${snapshot.error}');
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline, size: 60, color: Colors.grey.shade300),
                  const SizedBox(height: 12),
                  Text(
                    'Error loading history.\nPlease try again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade500),
                  ),
                ],
              ),
            );
          }

          // Susun terbaru dulu
          final docs = (snapshot.data?.docs ?? []).toList()
            ..sort((a, b) {
              final ta = (a.data() as Map<String, dynamic>)['timestamp'];
              final tb = (b.data() as Map<String, dynamic>)['timestamp'];
              final da = ta is Timestamp ? ta.toDate() : DateTime.now();
              final db = tb is Timestamp ? tb.toDate() : DateTime.now();
              return db.compareTo(da);
            });

          // Scans in the last 7 days
          final weekAgo = DateTime.now().subtract(const Duration(days: 7));
          int weekCount = 0;
          for (final doc in docs) {
            final data = doc.data() as Map<String, dynamic>;
            final ts = data['timestamp'];
            if (ts is Timestamp && ts.toDate().isAfter(weekAgo)) {
              weekCount++;
            }
          }

          // Filter docs
          final filtered = _selectedFilter == 'All'
              ? docs
              : docs
                  .where((d) =>
                      (d.data() as Map<String, dynamic>)['category'] == _selectedFilter)
                  .toList();

          return Column(
            children: [
              // Summary bar
              Container(
                color: green,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: Row(
                  children: [
                    _summaryCard(
                      Icons.qr_code_scanner,
                      '${docs.length}',
                      'Total Scans',
                    ),
                    const SizedBox(width: 12),
                    _summaryCard(
                      Icons.calendar_today_outlined,
                      '$weekCount',
                      'This Week',
                    ),
                  ],
                ),
              ),

              // Filter chips
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _filters.map((f) {
                      final selected = _selectedFilter == f;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(f),
                          selected: selected,
                          onSelected: (_) => setState(() => _selectedFilter = f),
                          selectedColor: green,
                          checkmarkColor: Colors.white,
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.w500,
                          ),
                          backgroundColor: Colors.grey.shade100,
                          side: BorderSide.none,
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),

              // History list
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.history, size: 60, color: Colors.grey.shade300),
                            const SizedBox(height: 12),
                            Text(
                              docs.isEmpty
                                  ? 'No scans yet.\nScan your first waste item!'
                                  : 'No $_selectedFilter scans yet.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey.shade500),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final data = filtered[i].data() as Map<String, dynamic>;
                          final category = (data['category'] as String?) ?? 'Domestic';
                          final timestamp = data['timestamp'] as Timestamp?;
                          final info = _categoryInfo(category);
                          Uint8List? thumb;
                          final t = data['thumb'];
                          if (t is String && t.isNotEmpty) {
                            try {
                              thumb = base64Decode(t);
                            } catch (_) {}
                          }
                          final item = (data['item'] as String?) ?? '';
                          final itemLabel = item.isEmpty
                              ? ''
                              : '${item[0].toUpperCase()}${item.substring(1)}';
                          final dateStr = timestamp != null
                              ? _formatDate(timestamp.toDate())
                              : 'Just now';

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.grey.shade100),
                            ),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: thumb == null
                                      ? null
                                      : () => _showImage(context, thumb!, category),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 56,
                                      height: 56,
                                      child: thumb != null
                                          ? Image.memory(thumb, fit: BoxFit.cover, gaplessPlayback: true)
                                          : _iconBox(info),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        itemLabel.isEmpty ? category : '$category • $itemLabel',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        dateStr,
                                        style: TextStyle(
                                          color: Colors.grey.shade500,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _iconBox(Map<String, dynamic> info) {
    return Container(
      color: info['bg'] as Color,
      child: Icon(info['icon'] as IconData, color: info['color'] as Color, size: 24),
    );
  }

  void _showImage(BuildContext context, Uint8List bytes, String category) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InteractiveViewer(child: Image.memory(bytes, fit: BoxFit.contain)),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(category,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(IconData icon, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF044A34), // hijau gelap
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 28),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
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