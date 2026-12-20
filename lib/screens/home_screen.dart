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
  int _currentIndex = 0;
  static const Color green = Color(0xFF07875B);

  static const String bulkyVideo = 'https://youtube.com/shorts/7gW8JrWKHwo?feature=share';
  static const String ewasteVideo = 'https://youtube.com/shorts/W7vCUV0mEoY?feature=share';
  static const String domesticVideo = 'https://youtube.com/shorts/6cXYZOD8pSw?feature=share';
  static const String recyclableVideo = 'https://youtube.com/shorts/oJ6qseOWEW8?feature=share';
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

  void _onTabTapped(int index) {
    if (index == 0) {
      setState(() => _currentIndex = 0);
    } else if (index == 1) {
      _openScanner();
    } else if (index == 2) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CommunityAlertScreen()),
      );
    } else if (index == 3) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const HistoryScreen()),
      );
    }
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
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: green,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.recycling, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 10),
            RichText(
              text: const TextSpan(
                children: [
                  TextSpan(
                    text: 'Smart',
                    style: TextStyle(
                      color: Color(0xFF20352B),
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                  TextSpan(
                    text: 'Waste',
                    style: TextStyle(
                      color: Color(0xFF07875B),
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Personal Insight icon button
          IconButton(
            tooltip: 'Personal Insight',
            icon: const Icon(Icons.insights_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PersonalInsightScreen(),
                ),
              );
            },
          ),
          // Logout
          IconButton(
            tooltip: 'Logout',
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
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Welcome banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF07875B), Color(0xFF36A878)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hi, $_userName.',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Thank you for contributing\nto a cleaner Earth!',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: _openScanner,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.5),
                          ),
                        ),
                        child: const Column(
                          children: [
                            Icon(
                              Icons.document_scanner_outlined,
                              color: Colors.white,
                              size: 36,
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Scan your\nwaste now',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Waste Scans count
              Row(
                children: [
                  Expanded(
                    child: StreamBuilder<QuerySnapshot>(
                      stream: user == null
                          ? null
                          : FirebaseFirestore.instance
                              .collection('scan_history')
                              .where('userId', isEqualTo: user.uid)
                              .snapshots(),
                      builder: (context, snapshot) {
                        final count = snapshot.hasData ? snapshot.data!.docs.length : 0;

                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE3EBE5)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.bar_chart_rounded, color: green, size: 28),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$count',
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF20352B),
                                    ),
                                  ),
                                  const Text(
                                    'Waste Scans',
                                    style: TextStyle(color: Colors.grey, fontSize: 12),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Insight
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PersonalInsightScreen(),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F6EF),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFBCDDCC)),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.insights, color: green, size: 28),
                          SizedBox(height: 4),
                          Text(
                            'My\nInsight',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: green,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Disposal Finder
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DisposalFinderScreen(),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F0FA),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFBCCDDD)),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.location_on_outlined, color: Color(0xFF0369A1), size: 28),
                          SizedBox(height: 4),
                          Text(
                            'Find\nDisposal',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF0369A1),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Report Waste Issue banner
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ReportScreen()),
                ),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFED7AA)),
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
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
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

              const Text(
                'Explore More',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF20352B),
                ),
              ),

              const SizedBox(height: 14),

              // Waste category grid
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 1.0,
                children: [
                  _categoryTile(
                    icon: Icons.weekend_outlined,
                    iconBg: const Color(0xFFFFF0DB),
                    iconColor: const Color(0xFFD97706),
                    label: 'Bulky Waste',
                    onTap: () => _showCategoryInfo(
                      context,
                      'Bulky Waste',
                      'Large, oversized household or commercial items that are too big or heavy to fit into standard garbage bins or collection systems. Example: old furniture, sofas, mattresses, wardrobes, refrigerators, washing machines, and large wooden cabinets.',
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
                      'Discarded electronic devices, components, or accessories that owners no longer want, need, or use. Example: mobile phones, laptops, computers, televisions, printers, keyboards, chargers, batteries, and other electronic equipment.',
                      Icons.devices_outlined,
                      ewasteVideo,
                      const Color(0xFF7C3AED),
                    ),
                  ),
                  _categoryTile(
                    icon: Icons.delete_outline,
                    iconBg: const Color(0xFFE8F4EC),
                    iconColor: green,
                    label: 'Domestic Waste',
                    onTap: () => _showCategoryInfo(
                      context,
                      'Domestic Waste',
                      'Everyday household waste discarded from residential properties as a result of daily human and household activities. Example: food scraps, fruit and vegetable peels, leftover food, used tissues, plastic packaging, disposable diapers, and other non-recyclable household waste.',
                      Icons.delete_outline,
                      domesticVideo,
                      green,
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
                      'Materials that can be processed into new products or raw materials instead of being thrown into a landfill. Example: plastic bottles, glass containers, aluminium cans, paper, cardboard boxes, and metal items.',
                      Icons.recycling,
                      recyclableVideo,
                      const Color(0xFF059669),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 28),
            ],
          ),
        ),
      ),

      // Bottom navigation bar
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: green,
        unselectedItemColor: Colors.grey,
        onTap: _onTabTapped,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.document_scanner_outlined),
            activeIcon: Icon(Icons.document_scanner),
            label: 'Scan',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.campaign_outlined),
            activeIcon: Icon(Icons.campaign),
            label: 'Alert',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_outlined),
            activeIcon: Icon(Icons.history),
            label: 'History',
          ),
        ],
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
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE3EBE5)),
        ),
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