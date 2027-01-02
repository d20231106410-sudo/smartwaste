import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'classification_screen.dart';
import 'community_alert.dart';
import 'history_screen.dart';
import 'personal_insight.dart';
import 'disposal_finder.dart';
import 'report.dart';
import 'admin_review.dart';
import 'my_reports_screen.dart';
import 'add_event.dart';
import '../services/report.dart';
import '../services/google_auth.dart';
import '../main.dart';
import '../widgets/category_video.dart';
import '../widgets/scan_tips.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color green = Color(0xFF07875B);

  static const String bulkyVideo = 'assets/videos/bulky.mp4';
  static const String ewasteVideo = 'assets/videos/ewaste.mp4';
  static const String domesticVideo = 'assets/videos/domestic.mp4';
  static const String recyclableVideo = 'assets/videos/recyclable.mp4';
  final ImagePicker _picker = ImagePicker();
  bool _openingCamera = false;
  final Future<bool> _isAdminFuture = ReportService.isAdmin();

  String get _userName {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'User';
    if (user.displayName != null && user.displayName!.isNotEmpty) {
      return user.displayName!.split(' ').first;
    }
    return user.email?.split('@').first ?? 'User';
  }

  Future<void> _logout() async {
    await GoogleAuthService.instance.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (route) => false,
    );
  }

  // Buka kamera terus dari Home. Lepas ambil gambar baru masuk ClassificationScreen.
  Future<void> _openScanner() async {
    if (_openingCamera) return;
    _openingCamera = true;
    try {
      // Popup peringatan (hilang sendiri), lepas tu buka kamera
      await ScanTipsDialog.show(context);
      if (!mounted) return;

      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
      );
      if (image == null || !mounted) return; // user cancel → kekal kat Home
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ClassificationScreen(initialImagePath: image.path),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open camera. Please try again.')),
      );
    } finally {
      _openingCamera = false;
    }
  }

  void _open(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  // Profile: nama, email dan link ke report & event user
  void _showProfile() {
    final user = FirebaseAuth.instance.currentUser;
    final fullName = user?.displayName;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 34,
                backgroundColor: Color(0xFFE8F6EF),
                child: Icon(Icons.person_rounded, color: green, size: 40),
              ),
              const SizedBox(height: 12),
              Text(
                (fullName != null && fullName.isNotEmpty) ? fullName : _userName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF20352B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                user?.email ?? '',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.emoji_events_outlined, color: green),
                title: const Text('My Reports & Rewards'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(ctx);
                  _open(const MyReportsScreen());
                },
              ),
              ListTile(
                leading: const Icon(Icons.event_outlined, color: green),
                title: const Text('My Events'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(ctx);
                  _open(const MyEventsScreen());
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),

      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF20352B),
        elevation: 0.5,
        automaticallyImplyLeading: false,
        title: Image.asset(
          'assets/images/logo_header.png',
          height: 42,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          semanticLabel: 'SmartWaste',
        ),
        actions: [
          // Profile
          IconButton(
            tooltip: 'Profile',
            padding: EdgeInsets.zero,
            style: _compactIcon,
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: _showProfile,
          ),
          // Logout
          IconButton(
            tooltip: 'Logout',
            padding: EdgeInsets.zero,
            style: _compactIcon,
            icon: const Icon(Icons.logout_outlined),
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Logout'),
                  content: const Text('Are you sure you want to logout?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text(
                        'Logout',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              );
              if (confirm == true) await _logout();
            },
          ),
          const SizedBox(width: 6),
        ],
      ),

      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Welcome banner: gambar + lapisan hijau yang makin lutsinar ke kanan
              ClipRect(
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 172),
                  decoration: const BoxDecoration(
                    color: green,
                    image: DecorationImage(
                      image: AssetImage('assets/images/home_banner.jpg'),
                      fit: BoxFit.cover,
                      alignment: Alignment.centerRight,
                    ),
                  ),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 172),
                    padding: const EdgeInsets.all(20),
                    alignment: Alignment.centerLeft,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Color(0xFF07875B),
                          Color(0xF007875B),
                          Color(0x8007875B),
                          Color(0x0007875B),
                        ],
                        stops: [0.0, 0.4, 0.65, 1.0],
                      ),
                    ),
                    child: FractionallySizedBox(
                      widthFactor: 0.58,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hi, $_userName.',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Sort smarter, join in.\nKeep your community clean!',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Satu blok: Waste Scans (lebih besar) | Scan | Find Disposal
              Material(
                color: const Color(0xFFDDF3E7),
                shape: const Border(bottom: BorderSide(color: _greenLine)),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 3,
                        child: StreamBuilder<QuerySnapshot>(
                          stream: user == null
                              ? null
                              : FirebaseFirestore.instance
                                  .collection('scan_history')
                                  .where('userId', isEqualTo: user.uid)
                                  .snapshots(),
                          builder: (context, snapshot) {
                            final docs = snapshot.data?.docs ?? const [];
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.bottomLeft,
                                          child: Text(
                                            '${docs.length}',
                                            style: const TextStyle(
                                              fontSize: 36,
                                              height: 1.0,
                                              fontWeight: FontWeight.bold,
                                              color: _ink,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _weekChart(docs),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Waste Scans',
                                    style: TextStyle(
                                      color: Color(0xFF285B45),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      _blockDivider,
                      Expanded(
                        flex: 2,
                        child: _blockButton(
                          icon: const _ScanIcon(
                            size: 30,
                            color: _ink,
                            center: Icons.auto_awesome_rounded,
                            centerColor: _ink,
                          ),
                          label: 'Scan your\nwaste now',
                          onTap: _openScanner,
                        ),
                      ),
                      _blockDivider,
                      Expanded(
                        flex: 2,
                        child: _blockButton(
                          icon: const Icon(Icons.location_on_outlined,
                              color: _ink, size: 30),
                          label: 'Find\nDisposal',
                          onTap: () => _open(const DisposalFinderScreen()),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Report Waste Issue banner
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ReportScreen()),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFF7ED),
                    border: Border.symmetric(
                      horizontal: BorderSide(color: Color(0xFFFED7AA)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEDD5),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.campaign_outlined,
                            color: Color(0xFFEA580C), size: 28),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Report Waste Issue',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: Color(0xFF20352B),
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Spot illegal dumping or overflowing bins? Report it to the authority and earn points.',
                              style: TextStyle(color: Color(0xFF9A3412), fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: Color(0xFFEA580C)),
                    ],
                  ),
                ),
              ),

              // Admin only: Review Reports
              FutureBuilder<bool>(
                future: _isAdminFuture,
                builder: (context, snap) {
                  if (snap.data != true) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AdminReviewScreen()),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                        decoration: const BoxDecoration(
                          color: Color(0xFFEFF6FF),
                          border: Border.symmetric(
                            horizontal: BorderSide(color: Color(0xFFBFDBFE)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDBEAFE),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.admin_panel_settings_outlined,
                                  color: Color(0xFF1D4ED8), size: 28),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                                stream: ReportService.pendingReports(),
                                builder: (context, s) {
                                  final n = s.data?.docs.length ?? 0;
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Admin: Review Reports',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: Color(0xFF20352B),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        n == 0
                                            ? 'No reports waiting for review'
                                            : '$n report${n == 1 ? '' : 's'} waiting for review',
                                        style: const TextStyle(
                                            color: Color(0xFF1E40AF), fontSize: 12),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                            const Icon(Icons.chevron_right, color: Color(0xFF1D4ED8)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 28),

              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Explore More',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF20352B),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Waste category grid
              Container(
                // Warna ni jadi garisan pemisah antara kotak
                color: _line,
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 1,
                  mainAxisSpacing: 1,
                  childAspectRatio: 1.25,
                  children: [
                    _categoryTile(
                      icon: Icons.weekend_outlined,
                      iconBg: const Color(0xFFFFF0DB),
                      iconColor: const Color(0xFFD97706),
                      label: 'Bulky Waste',
                      onTap: () => _showCategoryInfo(
                        context,
                        'Bulky Waste',
                        'Large, oversized household or commercial items that are too big or heavy to fit into standard garbage bins or collection systems.\n'
                        'Example: old furniture, sofas, mattresses, wardrobes, refrigerators, washing machines, and large wooden cabinets.',
                        Icons.weekend_outlined,
                        bulkyVideo,
                        const Color(0xFFD97706),
                      ),
                    ),
                    _categoryTile(
                      icon: Icons.devices_outlined,
                      iconBg: const Color(0xFFECE8FA),
                      iconColor: const Color(0xFF7C3AED),
                      label: 'E-Waste',
                      onTap: () => _showCategoryInfo(
                        context,
                        'E-Waste',
                        'Discarded electronic devices, components, or accessories that owners no longer want, need, or use.\n'
                        'Example: mobile phones, laptops, computers, televisions, printers, keyboards, chargers, batteries, and other electronic equipment.',
                        Icons.devices_outlined,
                        ewasteVideo,
                        const Color(0xFF7C3AED),
                      ),
                    ),
                    _categoryTile(
                      icon: Icons.delete_outline,
                      iconBg: const Color(0xFFE5E7EB),
                      iconColor: const Color(0xFF374151),
                      label: 'Domestic Waste',
                      onTap: () => _showCategoryInfo(
                        context,
                        'Domestic Waste',
                        'Everyday household waste discarded from residential properties as a result of daily human and household activities.\n'
                        'Example: food scraps, fruit and vegetable peels, leftover food, used tissues, plastic packaging, disposable diapers, and other non-recyclable household waste.',
                        Icons.delete_outline,
                        domesticVideo,
                        const Color(0xFF374151),
                      ),
                    ),
                    _categoryTile(
                      icon: Icons.recycling,
                      iconBg: const Color(0xFFDCF5E8),
                      iconColor: const Color(0xFF059669),
                      label: 'Recyclable Waste',
                      onTap: () => _showCategoryInfo(
                        context,
                        'Recyclable Waste',
                        'Materials that can be processed into new products or raw materials instead of being thrown into a landfill.\n'
                        'Example: plastic bottles, glass containers, aluminium cans, paper, cardboard boxes, and metal items.',
                        Icons.recycling,
                        recyclableVideo,
                        const Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 48),
            ],
          ),
        ),
      ),

      // Butang Scan di tengah (icon sahaja)
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: Tooltip(
        message: 'Scan waste',
        child: ClipOval(
          child: SizedBox(
            width: 66,
            height: 66,
            child: DecoratedBox(
              // Gaya 2D: dua warna hijau (cerah | gelap) tanpa shadow
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF12A06E),
                    Color(0xFF12A06E),
                    Color(0xFF056043),
                    Color(0xFF056043),
                  ],
                  stops: [0.0, 0.5, 0.5, 1.0],
                ),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _openScanner,
                  child: const Center(
                    child: _ScanIcon(
                      size: 36,
                      color: Colors.white,
                      center: Icons.eco_rounded,
                      centerColor: Color(0xFFB9F27C),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),

      // Bottom navigation: Home, Insight, (Scan), Alert, History
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        height: 68,
        padding: EdgeInsets.zero,
        notchMargin: 7,
        shape: const CircularNotchedRectangle(),
        child: Row(
          children: [
            _navItem(Icons.home_rounded, 'Home', () {}, selected: true),
            _navItem(Icons.insights_rounded, 'Insight',
                () => _open(const PersonalInsightScreen())),
            const Expanded(child: SizedBox()),
            _navItem(Icons.notifications_none_rounded, 'Alert',
                () => _open(const CommunityAlertScreen())),
            _navItem(Icons.history_rounded, 'History',
                () => _open(const HistoryScreen())),
          ],
        ),
      ),
    );
  }

  static const Color _ink = Color(0xFF1A1F1C);
  static const Color _line = Color(0xFFDCE5DF);
  static const Color _greenLine = Color(0xFFB5DCC8);

  static final ButtonStyle _compactIcon = IconButton.styleFrom(
    minimumSize: const Size(40, 44),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  // Garisan penuh dari atas ke bawah blok (hujung tak nampak)
  static const Widget _blockDivider =
      VerticalDivider(width: 1, thickness: 1, color: _greenLine);

  // Carta bar kecil: bilangan scan setiap hari, 7 hari terakhir (kanan = hari ini)
  static Widget _weekChart(List<QueryDocumentSnapshot> docs) {
    final now = DateTime.now();
    final counts = List<int>.filled(7, 0);
    for (final d in docs) {
      final ts = (d.data() as Map<String, dynamic>)['timestamp'];
      final t = ts is Timestamp ? ts.toDate() : now;
      final daysAgo = DateTime.utc(now.year, now.month, now.day)
          .difference(DateTime.utc(t.year, t.month, t.day))
          .inDays;
      if (daysAgo >= 0 && daysAgo < 7) counts[6 - daysAgo]++;
    }
    final highest = counts.reduce((a, b) => a > b ? a : b);

    return Semantics(
      label: 'Scans in the last 7 days: ${counts.join(', ')}',
      child: SizedBox(
        height: 40,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (int i = 0; i < 7; i++)
              Container(
                width: 6,
                margin: EdgeInsets.only(left: i == 0 ? 0 : 3),
                height: counts[i] == 0 ? 6 : 6 + 34 * counts[i] / highest,
                decoration: BoxDecoration(
                  color: counts[i] == 0
                      ? const Color(0xFFB5DCC8)
                      : i == 6
                          ? const Color(0xFF056043)
                          : const Color(0xFF3FB083),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static Widget _blockButton({
    required Widget icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontSize: 12,
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _navItem(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool selected = false,
  }) {
    final color = selected ? green : const Color(0xFF6B7772);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _categoryTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: iconColor, size: 34),
            ),
            const SizedBox(height: 12),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF20352B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _showCategoryInfo(
    BuildContext context,
    String title,
    String description,
    IconData icon,
    String videoUrl,
    Color color,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true, 
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 28),
                  const SizedBox(width: 12),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.black87,
                  height: 1.5,
                ),
              ),

              if (videoUrl.isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text(
                  'Watch & Learn',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                CategoryVideo(videoUrl: videoUrl, color: color),
              ],

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// Icon scan: bingkai kamera dengan bucu bulat dan simbol di tengah
class _ScanIcon extends StatelessWidget {
  const _ScanIcon({
    required this.size,
    required this.color,
    required this.center,
    required this.centerColor,
  });

  final double size;
  final Color color;
  final IconData center;
  final Color centerColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ScanFramePainter(color),
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Icon(center, color: centerColor, size: size * 0.56),
        ),
      ),
    );
  }
}

class _ScanFramePainter extends CustomPainter {
  const _ScanFramePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.08
      ..strokeCap = StrokeCap.round;
    final a = w * 0.06; // tepi
    final b = w - a;
    final r = w * 0.2; // bucu bulat
    final l = w * 0.32; // panjang garisan
    final radius = Radius.circular(r);

    final path = Path()
      ..moveTo(a, l)
      ..lineTo(a, a + r)
      ..arcToPoint(Offset(a + r, a), radius: radius)
      ..lineTo(l, a)
      ..moveTo(w - l, a)
      ..lineTo(b - r, a)
      ..arcToPoint(Offset(b, a + r), radius: radius)
      ..lineTo(b, l)
      ..moveTo(b, w - l)
      ..lineTo(b, b - r)
      ..arcToPoint(Offset(b - r, b), radius: radius)
      ..lineTo(w - l, b)
      ..moveTo(l, b)
      ..lineTo(a + r, b)
      ..arcToPoint(Offset(a, b - r), radius: radius)
      ..lineTo(a, w - l);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ScanFramePainter old) => old.color != color;
}
