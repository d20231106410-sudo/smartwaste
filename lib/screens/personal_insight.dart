import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../widgets/app_back_button.dart';

class PersonalInsightScreen extends StatelessWidget {
  const PersonalInsightScreen({super.key});

  static const Color green = Color(0xFF07875B);

  // Content shown on each insight card and its detail page
  static const Map<String, _CategoryInfo> _categoryInfo = {
    'Recyclable': _CategoryInfo(
      teaser: 'Want to turn them into something useful?',
      icon: Icons.recycling,
      color: Color(0xFF059669),
      ideas: [
        _Guide('Tin can pencil holder', [
          'Wash and dry the can.',
          'Check the rim. Do not use it if there are sharp edges.',
          'Wrap it with paper or string and glue it in place.',
        ]),
        _Guide('Self-watering bottle planter', [
          'Cut a plastic bottle in half. Ask an adult to help if needed.',
          'Thread a strip of cloth through the neck as a wick.',
          'Turn the top half upside down into the bottom half.',
          'Add water to the bottom and soil with a plant to the top.',
        ]),
        _Guide('Cardboard drawer divider', [
          'Measure your drawer.',
          'Cut cardboard strips to fit.',
          'Slot or glue the strips together.',
        ]),
      ],
      disposal: _Guide('How to recycle', [
        'Empty and rinse containers.',
        'Flatten boxes and keep paper dry.',
        'Send them to a recycling bin or centre.',
      ]),
    ),
    'Domestic': _CategoryInfo(
      teaser: 'Some food scraps can become compost.',
      icon: Icons.delete_outline,
      color: Color(0xFF374151),
      ideas: [
        _Guide('Simple compost bin', [
          'Make air holes in a lidded container.',
          'Add fruit and vegetable scraps with dry leaves or paper.',
          'Do not add meat, oil, dairy or diapers.',
          'Mix about once a week and keep it slightly damp.',
        ]),
      ],
      disposal: _Guide('How to dispose', [
        'Drain wet waste.',
        'Tie the bag tightly.',
        'Put it in a covered general waste bin.',
      ]),
    ),
    'Bulky': _CategoryInfo(
      teaser: 'Repair, reuse or donate before throwing away.',
      icon: Icons.chair_outlined,
      color: Color(0xFFD97706),
      ideas: [
        _Guide('Refresh an old chair', [
          'Check that it is stable and free from mould or pests.',
          'Tighten loose screws.',
          'Sand lightly and repaint in a ventilated area.',
        ]),
      ],
      disposal: _Guide('How to dispose', [
        'Donate it if it is still usable.',
        'Otherwise, contact your local council for bulky waste collection.',
        'Do not leave it by the roadside without arrangement.',
      ]),
    ),
    'E-Waste': _CategoryInfo(
      teaser: 'Handle with care. See how to dispose safely.',
      icon: Icons.devices_outlined,
      color: Color(0xFF7C3AED),
      hazardous: true,
      disposal: _Guide('Safe disposal', [
        'Do not throw it in a regular bin, burn it or take it apart.',
        'Back up and erase personal data.',
        'Keep swollen or damaged batteries away from heat and do not press them.',
        'Donate working devices. Send broken ones to an e-waste collection point.',
      ]),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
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
                final Map<String, DateTime> lastScans = {};

                for (final doc in docs) {
                  final data = doc.data() as Map<String, dynamic>;
                  final cat = data['category'] as String? ?? '';
                  if (categoryCounts.containsKey(cat)) {
                    categoryCounts[cat] = categoryCounts[cat]! + 1;
                  }
                  final ts = data['timestamp'];
                  if (ts is Timestamp) {
                    final date = ts.toDate();
                    scanDates.add(date);
                    final last = lastScans[cat];
                    if (last == null || date.isAfter(last)) lastScans[cat] = date;
                  }
                }

                // Sort by most scanned, then most recent
                final epoch = DateTime(1970);
                final sorted = categoryCounts.entries
                    .where((e) => e.value > 0)
                    .toList()
                  ..sort((a, b) {
                    final byCount = b.value.compareTo(a.value);
                    if (byCount != 0) return byCount;
                    return (lastScans[b.key] ?? epoch)
                        .compareTo(lastScans[a.key] ?? epoch);
                  });
                final String? topCategory =
                    sorted.isEmpty ? null : sorted.first.key;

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
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top stats: penuh sampai hujung screen
                      Container(
                        decoration: _fullBoxStyle(),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _statCard(Icons.qr_code_scanner, '$totalScans', 'Total Scans'),
                              VerticalDivider(
                                  width: 1, thickness: 1, color: Colors.grey.shade300),
                              _statCard(Icons.calendar_today_outlined, '$thisWeek', 'This Week'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Weekly bar chart: penuh sampai hujung screen
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _sectionTitle('Weekly Activity'),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: _fullBoxStyle(),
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

                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Category breakdown
                            _sectionTitle('Category Breakdown'),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: _boxStyle(),
                              child: Column(
                                children: _categoryInfo.entries.map((entry) {
                                  final info = entry.value;
                                  final count = categoryCounts[entry.key] ?? 0;
                                  final pct = totalScans == 0 ? 0.0 : count / totalScans;
                                  final isTop = entry.key == topCategory;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(info.icon, color: info.color, size: 16),
                                            const SizedBox(width: 8),
                                            Text(
                                              entry.key,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w500,
                                                fontSize: 13,
                                              ),
                                            ),
                                            if (isTop) ...[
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
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(info.color),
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

                            // Clickable insights, most scanned first
                            _sectionTitle('Your Insights'),
                            const SizedBox(height: 12),
                            ...sorted.map((entry) {
                              final info = _categoryInfo[entry.key]!;
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                color: const Color(0xFFE8F6EF),
                                child: ListTile(
                                  leading: Icon(info.icon, color: info.color),
                                  title: Text(
                                      '${info.hazardous ? '⚠️ ' : ''}${entry.key}'),
                                  subtitle:
                                      Text('${entry.value} scan(s) · ${info.teaser}'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => _detailPage(entry.key, info),
                                    ),
                                  ),
                                ),
                              );
                            }),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  // Page that opens when an insight card is tapped
  Widget _detailPage(String category, _CategoryInfo info) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(category),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (info.ideas.isNotEmpty) ...[
            _sectionTitle('Try making this'),
            const SizedBox(height: 8),
            ...info.ideas.map((g) => _guideCard(g)),
            const SizedBox(height: 16),
          ],
          // Hazardous categories show disposal steps already expanded
          _guideCard(info.disposal, expanded: info.hazardous),
        ],
      ),
    );
  }

  Widget _guideCard(_Guide guide, {bool expanded = false}) {
    return Card(
      child: ExpansionTile(
        initiallyExpanded: expanded,
        // Buang garisan divider atas & bawah bila kad dibuka
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(guide.title),
        children: [
          for (var i = 0; i < guide.steps.length; i++)
            ListTile(
              leading: _stepNumber(i + 1),
              title: Text(guide.steps[i]),
            ),
        ],
      ),
    );
  }

  // Nombor step: bulatan kuning gaya 2D (kuning cerah | kuning gelap)
  Widget _stepNumber(int number) {
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFD84D),
            Color(0xFFFFD84D),
            Color(0xFFF9B916),
            Color(0xFFF9B916),
          ],
          stops: [0.0, 0.5, 0.5, 1.0],
        ),
      ),
      child: Text(
        '$number',
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Colors.black,
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: Color(0xFF20352B),
      ),
    );
  }

  BoxDecoration _boxStyle() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.grey.shade100),
    );
  }

  // Kotak penuh: garisan atas dan bawah sahaja
  BoxDecoration _fullBoxStyle() {
    return BoxDecoration(
      color: Colors.white,
      border: Border.symmetric(
        horizontal: BorderSide(color: Colors.grey.shade300),
      ),
    );
  }

  Widget _statCard(IconData icon, String value, String label) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
        child: Column(
          children: [
            Icon(icon, color: Colors.black, size: 26),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 22,
                color: Colors.black,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                color: Colors.black,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Guide {
  final String title;
  final List<String> steps;
  const _Guide(this.title, this.steps);
}

class _CategoryInfo {
  final String teaser;
  final IconData icon;
  final Color color;
  final bool hazardous;
  final List<_Guide> ideas;
  final _Guide disposal;

  const _CategoryInfo({
    required this.teaser,
    required this.icon,
    required this.color,
    this.hazardous = false,
    this.ideas = const [],
    required this.disposal,
  });
}