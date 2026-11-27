import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class PersonalInsightScreen extends StatelessWidget {
  const PersonalInsightScreen({super.key});

  static const Color green = Color(0xFF07875B);

  // Smart tips per category
  static const Map<String, List<String>> _categoryTips = {
    'Recyclable': [
      'Rinse containers before recycling — dirty items are often rejected at facilities.',
      'Flatten cardboard boxes to save space in recycling bins.',
      'Remove plastic caps from bottles before recycling glass.',
      'Avoid putting plastic bags in recycling bins — bring them to supermarket drop-off points instead.',
      'Check the recycling symbol (♻) number on plastic — only 1 and 2 are widely accepted.',
    ],
    'Domestic': [
      'Separate food waste from general waste — it can be composted!',
      'Use reusable bags and containers to reduce domestic waste.',
      'Food scraps like vegetable peels can go into a compost bin.',
      'Buy in bulk to reduce packaging waste from domestic items.',
      'Consider a home compost bin — it reduces waste and creates free fertiliser.',
    ],
    'Bulky': [
      'Before disposal, check if bulky items can be donated to charity.',
      'Some furniture can be repaired and resold — check local upcycling groups.',
      'Contact your local council for scheduled bulky waste collection days.',
      'Disassemble large items to make transportation to disposal sites easier.',
      'Old mattresses can be recycled — look for mattress recycling programmes near you.',
    ],
    'E-Waste': [
      'Never throw e-waste in regular bins — it contains toxic materials like lead and mercury.',
      'Many electronics stores accept old devices for safe recycling.',
      'Remove personal data and factory reset devices before disposal.',
      'Old phones can be donated to schools or NGOs — they don\'t need to be brand new.',
      'Batteries from e-waste should be removed and disposed of separately.',
    ],
  };

  // Build smart tips based on top category
  static List<String> _buildTips(String? topCategory, int totalScans) {
    final tips = <String>[];

    // Category-specific tips (pick 2 from top category)
    if (topCategory != null && _categoryTips.containsKey(topCategory)) {
      final catTips = _categoryTips[topCategory]!;
      tips.add(catTips[0]);
      if (catTips.length > 1) tips.add(catTips[1]);
    }

    // General tip based on scan count
    if (totalScans < 5) {
      tips.add('Scan more waste items to unlock better insights about your waste habits!');
    } else if (totalScans >= 20) {
      tips.add('You\'re a power user! Try scanning all 4 waste categories to get a complete picture of your habits.');
    } else {
      tips.add('E-Waste needs special handling — use the Disposal Finder to locate the nearest drop-off point.');
    }

    return tips;
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        title: const Text('Personal Insight'),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      body: user == null
          ? const Center(child: Text('Please log in to view your insights.'))
          : StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('scan_history')
                  .where('userId', isEqualTo: user.uid)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bar_chart_rounded, size: 64, color: Colors.grey),
                          SizedBox(height: 16),
                          Text(
                            'No scans yet!\nStart scanning waste to see your insights.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey, fontSize: 15),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                // Process Firestore docs
                final docs = snapshot.data!.docs;
                final int totalScans = docs.length;

                // Count per category
                final Map<String, int> categoryCounts = {
                  'Recyclable': 0,
                  'Domestic': 0,
                  'Bulky': 0,
                  'E-Waste': 0,
                };
                final List<DateTime> scanDates = [];

                for (final doc in docs) {
                  final data = doc.data() as Map<String, dynamic>;
                  final cat = data['category'] as String? ?? '';
                  if (categoryCounts.containsKey(cat)) {
                    categoryCounts[cat] = categoryCounts[cat]! + 1;
                  }
                  final ts = data['timestamp'];
                  if (ts != null && ts is Timestamp) {
                    scanDates.add(ts.toDate());
                  }
                }

                // Top category
                String? topCategory;
                int topCount = 0;
                categoryCounts.forEach((cat, count) {
                  if (count > topCount) {
                    topCount = count;
                    topCategory = cat;
                  }
                });

                // Weekly scans (last 7 calendar days)
                final now = DateTime.now();
                final today = DateTime(now.year, now.month, now.day);
                final List<int> weeklyScans = List.filled(7, 0);
                for (final d in scanDates) {
                  final day = DateTime(d.year, d.month, d.day);
                  final diff = today.difference(day).inDays;
                  if (diff >= 0 && diff < 7) {
                    // index 6 = today, 0 = 6 days ago
                    weeklyScans[6 - diff]++;
                  }
                }
                final maxWeekly = weeklyScans.reduce((a, b) => a > b ? a : b);
                final thisWeek = weeklyScans.fold<int>(0, (a, b) => a + b);

                // Week day labels starting from 6 days ago
                final weekDayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
                final List<String> weekLabels = List.generate(7, (i) {
                  final d = today.subtract(Duration(days: 6 - i));
                  return weekDayLetters[d.weekday - 1];
                });

                // Smart tips
                final tips = _buildTips(topCategory, totalScans);

                // Category display config
                final categoryData = [
                  {
                    'label': 'Recyclable',
                    'count': categoryCounts['Recyclable']!,
                    'color': const Color(0xFF059669),
                    'icon': Icons.recycling
                  },
                  {
                    'label': 'Domestic',
                    'count': categoryCounts['Domestic']!,
                    'color': const Color(0xFF07875B),
                    'icon': Icons.delete_outline
                  },
                  {
                    'label': 'E-Waste',
                    'count': categoryCounts['E-Waste']!,
                    'color': const Color(0xFF7C3AED),
                    'icon': Icons.devices_outlined
                  },
                  {
                    'label': 'Bulky',
                    'count': categoryCounts['Bulky']!,
                    'color': const Color(0xFFD97706),
                    'icon': Icons.chair_outlined
                  },
                ];

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top stats row
                      Row(
                        children: [
                          _statCard(Icons.qr_code_scanner, '$totalScans', 'Total Scans',
                              const Color(0xFF07875B)),
                          const SizedBox(width: 10),
                          _statCard(Icons.calendar_today_outlined, '$thisWeek', 'This Week',
                              const Color(0xFFD97706)),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Weekly bar chart
                      const Text(
                        'Weekly Activity',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF20352B),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey.shade100),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: List.generate(7, (i) {
                            final val = weeklyScans[i];
                            final height = maxWeekly == 0 ? 0.0 : (val / maxWeekly) * 80.0;
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$val',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: val > 0 ? green : Colors.transparent,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 600),
                                  width: 28,
                                  height: height > 0 ? height : 4,
                                  decoration: BoxDecoration(
                                    color: val > 0 ? green : Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  weekLabels[i],
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade500,
                                  ),
                                ),
                              ],
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Category breakdown
                      const Text(
                        'Category Breakdown',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF20352B),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey.shade100),
                        ),
                        child: Column(
                          children: categoryData.map((cat) {
                            final count = cat['count'] as int;
                            final pct = totalScans == 0 ? 0.0 : count / totalScans;
                            final isTop = cat['label'] == topCategory;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(cat['icon'] as IconData,
                                          color: cat['color'] as Color, size: 16),
                                      const SizedBox(width: 8),
                                      Text(
                                        cat['label'] as String,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w500,
                                          fontSize: 13,
                                        ),
                                      ),
                                      if (isTop && count > 0) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFDCF5E8),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Text(
                                            'TOP',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF059669),
                                            ),
                                          ),
                                        ),
                                      ],
                                      const Spacer(),
                                      Text(
                                        '$count scans  (${(pct * 100).toStringAsFixed(0)}%)',
                                        style: TextStyle(
                                          color: Colors.grey.shade500,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: pct,
                                      backgroundColor: Colors.grey.shade100,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                          cat['color'] as Color),
                                      minHeight: 8,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Smart tips
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          const Text(
                            'Smart Tips For You',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF20352B),
                            ),
                          ),
                          if (topCategory != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDCF5E8),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Based on your $topCategory scans',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF059669),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...tips.map((tip) => Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F6EF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.lightbulb_outline,
                                    color: Color(0xFF07875B), size: 20),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    tip,
                                    style: const TextStyle(
                                      color: Color(0xFF285B45),
                                      fontSize: 13,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )),
                      const SizedBox(height: 20),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _statCard(IconData icon, String value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                color: Colors.grey.shade500,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}