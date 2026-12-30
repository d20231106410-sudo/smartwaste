import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'disposal_finder.dart';
import 'xai.dart';
import '../config/waste_categories.dart';
import '../services/xai.dart';
import '../widgets/scan_tips.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ClassificationScreen extends StatefulWidget {

  final String? initialImagePath;

  const ClassificationScreen({super.key, this.initialImagePath});

  @override
  State<ClassificationScreen> createState() => _ClassificationScreenState();
}

class _ClassificationScreenState extends State<ClassificationScreen> {
  final ImagePicker _picker = ImagePicker();

  XFile? _selectedImage;
  bool _isPicking = false;
  bool _isClassifying = false;

  Interpreter? _interpreter;
  List<String> _labels = [];
  XaiService? _xai; // Explainable AI
  ClassificationResult? _lastResult; // hasil scan terakhir
  late final Future<void> _modelReady;

  static const Color green = Color(0xFF07875B);

  @override
  void initState() {
    super.initState();
    _modelReady = _loadModel();

    if (widget.initialImagePath != null) {
      _selectedImage = XFile(widget.initialImagePath!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _classifyImage(widget.initialImagePath!);
      });
    }
  }

  // Load TFLite model and labels
  Future<void> _loadModel() async {
    try {
      _interpreter = await Interpreter.fromAsset(
        'assets/smartwaste_model.tflite',
      );

      final labelData = await rootBundle.loadString('assets/labels.txt');
      _labels = labelData
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      _xai = XaiService(interpreter: _interpreter!, labels: _labels);
      debugPrint('Model loaded. Labels: $_labels');
    } catch (e) {
      debugPrint('Error loading model: $e');
    }
  }

  // Open camera
  Future<void> _openCamera() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);

    try {
      // Popup reminder
      await ScanTipsDialog.show(context);
      if (!mounted) return;

      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
      );

      if (!mounted) return;

      if (image != null) {
        setState(() => _selectedImage = XFile(image.path));
        await _classifyImage(image.path);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to open camera. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  Future<void> _classifyImage(String imagePath) async {
    setState(() => _isClassifying = true);

    await _modelReady;

    if (_interpreter == null || _labels.isEmpty || _xai == null) {
      if (mounted) setState(() => _isClassifying = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('AI model failed to load. Please restart the app.')),
        );
      }
      return;
    }

    try {
      // Klasifikasi guna XaiService 
      final result = await _xai!.classify(imagePath);
      _lastResult = result;

      final displayLabel = result.topCategory.category.name; // contoh: Recyclable
      final itemName = result.top.item.name; // contoh: Plastic
      final maxScore = result.topCategory.score;

      debugPrint(
        'Result: $itemName -> $displayLabel (${(maxScore * 100).toStringAsFixed(1)}%)',
      );

      final bestItemScore = result.ranked.first.score;
      if (bestItemScore < _minConfidence) {
        debugPrint('Not detected: best item score ${(bestItemScore * 100).toStringAsFixed(1)}%');
        if (mounted) setState(() => _isClassifying = false);
        if (mounted) await _showNotDetected();
        return; // tak simpan dalam history
      }

      await _saveScanToHistory(displayLabel, result.top.modelLabel, imagePath);
      if (mounted) setState(() => _isClassifying = false);
      if (mounted) await _showResult(displayLabel, maxScore);
    } catch (e) {
      debugPrint('Classification error: $e');
      if (mounted) {
        setState(() => _isClassifying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to classify image. Please try again.')),
        );
      }
    } finally {
      if (mounted && _isClassifying) setState(() => _isClassifying = false);
    }
  }

  static const double _minConfidence = 0.70;

  Future<void> _showNotDetected() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(Icons.image_not_supported_outlined,
            color: Color(0xFFDC2626), size: 48),
        title: const Text('Item Not Detected', textAlign: TextAlign.center),
        content: const Text(
          'Sorry, the AI could not recognise this item. It may not belong to any '
          'SmartWaste category, or the photo is not clear.\n\n'
          'Try again with:\n'
          '• Only ONE item in the photo\n'
          '• The item filling most of the screen\n'
          '• Good lighting and a plain background',
          style: TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF07875B),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _openCamera();
            },
            icon: const Icon(Icons.photo_camera),
            label: const Text('Retake'),
          ),
        ],
      ),
    );
  }

  Future<void> _showResult(String category, double confidence) async {
    Map<String, dynamic>? facilityData;

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('disposal_points')
          .where('categories', arrayContains: category)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        facilityData = snapshot.docs.first.data();
      }
    } catch (e) {
      debugPrint('Error fetching facility: $e');
    }

    final style = WasteCategories.byName(category).toStyle();
    final item = _lastResult?.top.item;
    final itemTip = item?.binTip ?? style['tip'] as String;
    final confidenceText = confidence > 0
        ? '${(confidence * 100).toStringAsFixed(1)}% confidence'
        : '';

    final facilityName = facilityData?['name'] as String? ?? 'No facility found';
    final facilityAddress = facilityData?['address'] as String? ?? '';

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      builder: (_) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Category result card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: style['bg'] as Color,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      style['icon'] as IconData,
                      color: style['color'] as Color,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Waste Detected',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                        Text(
                          item != null ? item.name : category,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: style['color'] as Color,
                          ),
                        ),
                        if (item != null)
                          Container(
                            margin: const EdgeInsets.only(top: 2, bottom: 2),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Category: $category',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: style['color'] as Color,
                              ),
                            ),
                          ),
                        if (confidenceText.isNotEmpty)
                          Text(
                            confidenceText,
                            style: TextStyle(
                              fontSize: 11,
                              color: (style['color'] as Color).withOpacity(0.7),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          itemTip,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Explainable AI button
            if (_lastResult != null && _xai != null)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => XaiScreen(
                          result: _lastResult!,
                          xai: _xai!,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.psychology_alt_outlined),
                  label: Text('Why ${item?.name ?? category}? (Explainable AI)'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: style['color'] as Color,
                    side: BorderSide(color: style['color'] as Color),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            if (_lastResult != null && _xai != null)
              const SizedBox(height: 20),

            // Nearest disposal point
            const Text(
              'Nearest Disposal Point',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF20352B),
              ),
            ),
            const SizedBox(height: 12),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF7FAF8),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE3EBE5)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF07875B).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.location_on,
                      color: Color(0xFF07875B),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          facilityName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: Color(0xFF20352B),
                          ),
                        ),
                        if (facilityAddress.isNotEmpty) const SizedBox(height: 4),
                        if (facilityAddress.isNotEmpty)
                          Text(
                            facilityAddress,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                              height: 1.4,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Get Directions button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DisposalFinderScreen(
                        wasteCategory: category,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.directions),
                label: const Text('Get Directions'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF07875B),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Scan Again button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  setState(() => _selectedImage = null);
                  Future.delayed(const Duration(milliseconds: 200), () {
                    if (mounted) _openCamera();
                  });
                },
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Scan Again'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF07875B),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _saveScanToHistory(String category, String item, String imagePath) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      // 1. Simpan rekod dulu (laju, History & counter terus update)
      final docRef = await FirebaseFirestore.instance.collection('scan_history').add({
        'userId': user.uid,
        'category': category, // Recyclable / Domestic / E-Waste / Bulky
        'item': item, // plastic / paper / glass / metal / organic / ...
        'timestamp': FieldValue.serverTimestamp(),
      });
      debugPrint('Scan saved: $item -> $category');

      // 2. Upload gambar di belakang (tak tunggu, user terus nampak result)
      _uploadScanImage(user.uid, docRef, imagePath);
    } catch (e) {
      debugPrint('Error saving scan: $e');
    }
  }

  /// Kecilkan gambar jadi thumbnail (max 400px) & simpan terus dalam rekod (tanpa Storage)
  Future<void> _uploadScanImage(String uid, DocumentReference docRef, String imagePath) async {
    try {
      final bytes = await File(imagePath).readAsBytes();
      final thumb = await Isolate.run(() => _makeThumbnail(bytes));
      if (thumb == null) return;
      await docRef.update({'thumb': thumb});
      debugPrint('Scan thumbnail saved (${(thumb.length / 1024).toStringAsFixed(0)} KB)');
    } catch (e) {
      debugPrint('Error saving scan thumbnail: $e'); // rekod tetap ada tanpa gambar
    }
  }

  static String? _makeThumbnail(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final upright = img.bakeOrientation(decoded);
    final resized = upright.width >= upright.height
        ? img.copyResize(upright, width: upright.width > 400 ? 400 : upright.width)
        : img.copyResize(upright, height: upright.height > 400 ? 400 : upright.height);
    return base64Encode(img.encodeJpg(resized, quality: 65));
  }

  @override
  void dispose() {
    _interpreter?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        title: const Text('AI Waste Classification'),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Identify Your Waste',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF18352B),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Take a photo of your waste item and our AI will identify its category.',
                style: TextStyle(
                  color: Colors.grey.shade700,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),

              // Image preview box
              Container(
                height: 250,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDF1EF),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                clipBehavior: Clip.antiAlias,
                child: _isClassifying
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(
                              color: Color(0xFF07875B),
                            ),
                            SizedBox(height: 12),
                            Text('Classifying waste...'),
                          ],
                        ),
                      )
                    : _selectedImage == null
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.camera_alt_outlined,
                                size: 65,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Tap "Open Camera" to scan',
                                style: TextStyle(color: Colors.grey.shade500),
                              ),
                            ],
                          )
                        : FutureBuilder<Uint8List>(
                            future: _selectedImage!.readAsBytes(),
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const Center(
                                  child: CircularProgressIndicator(),
                                );
                              }
                              if (snapshot.hasError || !snapshot.hasData) {
                                return const Center(
                                  child: Text('Unable to display image'),
                                );
                              }
                              return Image.memory(
                                snapshot.data!,
                                fit: BoxFit.contain,
                                width: double.infinity,
                              );
                            },
                          ),
              ),

              const SizedBox(height: 16),

              ElevatedButton.icon(
                onPressed: (_isPicking || _isClassifying) ? null : _openCamera,
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(_selectedImage == null ? 'Open Camera' : 'Scan Again'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),

              const SizedBox(height: 25),

              const Text(
                'Waste Categories',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  _categoryCard(Icons.delete_outline, 'Domestic'),
                  const SizedBox(width: 8),
                  _categoryCard(Icons.recycling, 'Recyclable'),
                  const SizedBox(width: 8),
                  _categoryCard(Icons.chair_outlined, 'Bulky'),
                  const SizedBox(width: 8),
                  _categoryCard(Icons.devices_outlined, 'E-waste'),
                ],
              ),
              const SizedBox(height: 22),

              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F6EF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Point your camera clearly at the waste item for '
                  'better classification results.',
                  style: TextStyle(
                    color: Color(0xFF285B45),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _categoryCard(IconData icon, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          children: [
            Icon(icon, color: green, size: 25),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}