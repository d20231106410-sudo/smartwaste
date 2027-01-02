import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import '../services/report.dart';
import '../services/xai.dart';
import 'my_reports_screen.dart';
import '../widgets/app_back_button.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const Color green = Color(0xFF07875B);
  static const Color dark = Color(0xFF20352B);

  final _descController = TextEditingController();
  final _noteController = TextEditingController();
  final _picker = ImagePicker();

  // Status semakan awal
  bool _loading = true;
  bool _verified = false;
  bool _banned = false;
  int _todayCount = 0;
  int _fakeCount = 0;

  // Data report
  String? _imagePath;
  Position? _position;
  String? _locationError;
  bool _locating = false;
  String _issueType = ReportService.issueTypes.first.id;
  bool _agree = false;
  bool _submitting = false;

  // Bukti AI
  Interpreter? _interpreter;
  List<String> _labels = [];
  String _aiCategory = '';
  double _aiConfidence = 0;
  bool _aiRunning = false;

  @override
  void initState() {
    super.initState();
    _checkEligibility();
  }

  @override
  void dispose() {
    _descController.dispose();
    _noteController.dispose();
    _interpreter?.close();
    super.dispose();
  }

  Future<void> _checkEligibility() async {
    setState(() => _loading = true);
    try {
      final verified = await ReportService.isEmailVerified();
      final data = await ReportService.userData();
      final today = verified ? await ReportService.reportsInLast24h() : 0;
      if (!mounted) return;
      setState(() {
        _verified = verified;
        _banned = data['reportBanned'] == true;
        _fakeCount = (data['fakeCount'] as num?)?.toInt() ?? 0;
        _todayCount = today;
      });
    } catch (e) {
      _snack('Unable to check your account. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _takePhoto() async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera, 
        imageQuality: 70,
        maxWidth: 1600,
      );
      if (photo == null) return;

      setState(() {
        _imagePath = photo.path;
        _position = null;
        _locationError = null;
        _aiCategory = '';
        _aiConfidence = 0;
      });

      _captureLocation();
      _runAiCheck(photo.path);
    } catch (_) {
      _snack('Unable to open camera. Please try again.');
    }
  }

  Future<void> _captureLocation() async {
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final pos = await ReportService.captureLocation();
      if (mounted) setState(() => _position = pos);
    } on ReportException catch (e) {
      if (mounted) setState(() => _locationError = e.message);
    } catch (_) {
      if (mounted) setState(() => _locationError = 'Unable to get your location. Please try again.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _runAiCheck(String path) async {
    setState(() => _aiRunning = true);
    try {
      _interpreter ??= await Interpreter.fromAsset('assets/smartwaste_model.tflite');
      if (_labels.isEmpty) {
        final raw = await rootBundle.loadString('assets/labels.txt');
        _labels = raw.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      }
      final xai = XaiService(interpreter: _interpreter!, labels: _labels);
      final result = await xai.classify(path);
      final top = result.categories.first;
      if (mounted) {
        setState(() {
          _aiCategory = top.category.name;
          _aiConfidence = top.score;
        });
      }
    } catch (e) {
      debugPrint('AI check failed: $e'); 
    } finally {
      if (mounted) setState(() => _aiRunning = false);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (_imagePath == null) {
      _snack('Please take a photo of the issue.');
      return;
    }
    if (_position == null) {
      _snack('Location not captured yet.');
      return;
    }
    if (_descController.text.trim().length < ReportService.minDescription) {
      _snack('Description must be at least ${ReportService.minDescription} characters.');
      return;
    }
    if (!_agree) {
      _snack('Please confirm that your report is true.');
      return;
    }

    setState(() => _submitting = true);
    try {
      await ReportService.submit(
        imagePath: _imagePath!,
        position: _position!,
        issueType: _issueType,
        description: _descController.text,
        locationNote: _noteController.text,
        aiCategory: _aiCategory,
        aiConfidence: _aiConfidence,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          icon: const Icon(Icons.mark_email_read_outlined, color: green, size: 48),
          title: const Text('Report Submitted'),
          content: const Text(
            'Your report will be reviewed by the SmartWaste admin.\n\n'
            'Once verified, it will be emailed to the relevant authority and you '
            'will get ${ReportService.rewardPoints} points.',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const MyReportsScreen()),
      );
    } on ReportException catch (e) {
      _snack(e.message);
    } catch (e) {
      debugPrint('Submit report error: $e');
      _snack('Failed to submit report. Please check your internet and try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Report Waste Issue'),
        backgroundColor: green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'My Reports',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MyReportsScreen()),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : !_verified
              ? _verifyEmailView()
              : _banned
                  ? _blockedView(
                      Icons.block,
                      'Reporting Blocked',
                      'Your account has $_fakeCount reports marked as fake by the admin, '
                          'so you can no longer submit reports.',
                    )
                  : _todayCount >= ReportService.maxReportsPerDay
                      ? _blockedView(
                          Icons.timer_outlined,
                          'Daily Limit Reached',
                          'You can submit up to ${ReportService.maxReportsPerDay} reports per day. '
                              'Please come back tomorrow.',
                        )
                      : _formView(),
    );
  }

  Widget _verifyEmailView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.mark_email_unread_outlined, size: 72, color: green),
            const SizedBox(height: 16),
            const Text(
              'Verify Your Email First',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: dark),
            ),
            const SizedBox(height: 10),
            const Text(
              'To prevent fake reports, only users with a verified email can submit reports. '
              'The authority may contact you through this email.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.send),
                label: const Text('Send Verification Email'),
                onPressed: () async {
                  try {
                    await ReportService.sendVerificationEmail();
                    _snack('Verification email sent. Check your inbox (and spam folder).');
                  } catch (_) {
                    _snack('Please wait a moment before requesting another email.');
                  }
                },
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: green,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.refresh),
                label: const Text("I've Verified My Email"),
                onPressed: _checkEligibility,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blockedView(IconData icon, String title, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 72, color: const Color(0xFFDC2626)),
            const SizedBox(height: 16),
            Text(title,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: dark)),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _formView() {
    final canSubmit = _imagePath != null && _position != null && _agree && !_submitting;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // How it works
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F6EF),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('How it works',
                          style: TextStyle(fontWeight: FontWeight.bold, color: dark)),
                      SizedBox(height: 6),
                      Text(
                        '1. Snap a live photo of the issue\n'
                        '2. System checks your photo, location and account\n'
                        '3. SmartWaste admin reviews your report\n'
                        '4. Verified → emailed to the relevant authority and you earn ${ReportService.rewardPoints} points',
                        style: TextStyle(color: Color(0xFF285B45), fontSize: 13, height: 1.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Reports left today: ${ReportService.maxReportsPerDay - _todayCount}/${ReportService.maxReportsPerDay}',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                ),
                const SizedBox(height: 16),

                // 1. Photo
                _sectionTitle('1. Photo of the issue'),
                GestureDetector(
                  onTap: _submitting ? null : _takePhoto,
                  child: Container(
                    height: 210,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFBCDDCC), width: 1.5),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _imagePath == null
                        ? const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.photo_camera_outlined, size: 48, color: Colors.black),
                              SizedBox(height: 8),
                              Text('Tap to take a photo',
                                  style: TextStyle(color: Colors.black, fontWeight: FontWeight.w600)),
                              SizedBox(height: 4),
                              Text('Camera only — gallery photos are not allowed',
                                  style: TextStyle(color: Colors.black, fontSize: 12)),
                            ],
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.file(File(_imagePath!), fit: BoxFit.cover),
                              Positioned(
                                right: 10,
                                bottom: 10,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(Icons.refresh, color: Colors.white, size: 16),
                                      SizedBox(width: 4),
                                      Text('Retake', style: TextStyle(color: Colors.white, fontSize: 12)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                if (_imagePath != null) ...[
                  const SizedBox(height: 10),
                  _locationChip(),
                  const SizedBox(height: 6),
                  _aiChip(),
                ],
                const SizedBox(height: 20),

                // 2. Issue type
                _sectionTitle('2. Type of issue'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ReportService.issueTypes.map((t) {
                    final selected = _issueType == t.id;
                    return ChoiceChip(
                      avatar: Icon(t.icon, size: 18, color: selected ? Colors.white : green),
                      label: Text(t.label),
                      selected: selected,
                      selectedColor: green,
                      labelStyle: TextStyle(color: selected ? Colors.white : dark, fontSize: 12),
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFBCDDCC)),
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _issueType = t.id),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),

                // 3. Description
                _sectionTitle('3. Description'),
                TextField(
                  controller: _descController,
                  maxLines: 4,
                  maxLength: 1000,
                  onChanged: (_) => setState(() {}),
                  decoration: _inputDecoration(
                    'Describe the issue (min ${ReportService.minDescription} characters). '
                    'E.g. Pile of old furniture dumped beside the road for 3 days.',
                  ),
                ),
                const SizedBox(height: 8),

                // 4. Landmark
                _sectionTitle('4. Landmark (optional)'),
                TextField(
                  controller: _noteController,
                  maxLength: 150,
                  decoration: _inputDecoration('E.g. Behind Block D, near the bus stop'),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),

          // Agreement: penuh sampai hujung screen
          Container(
            decoration: const BoxDecoration(
              color: Color(0xFFFFF7ED),
              border: Border.symmetric(
                horizontal: BorderSide(color: Color(0xFFFED7AA)),
              ),
            ),
            child: CheckboxListTile(
              value: _agree,
              activeColor: const Color(0xFF2563EB),
              checkColor: Colors.white,
              side: const BorderSide(color: Color(0xFF2563EB), width: 2),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (v) => setState(() => _agree = v ?? false),
              title: const Text(
                'I confirm this report is true. I understand that fake reports will be '
                'flagged by the admin and ${ReportService.fakeLimit} fake reports will '
                'block my account from reporting.',
                style: TextStyle(fontSize: 12, color: Color(0xFF7C2D12)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: green,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade300,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: canSubmit ? _submit : null,
                    icon: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send),
                    label: Text(_submitting ? 'Submitting...' : 'Submit Report'),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationChip() {
    if (_locating) {
      return _infoRow(Icons.my_location, 'Getting your exact location...', Colors.grey, loading: true);
    }
    if (_locationError != null) {
      return Row(
        children: [
          Expanded(child: _infoRow(Icons.location_off_outlined, _locationError!, const Color(0xFFDC2626))),
          TextButton(onPressed: _captureLocation, child: const Text('Retry')),
        ],
      );
    }
    if (_position != null) {
      return _infoRow(
        Icons.verified_outlined,
        'Location verified (±${_position!.accuracy.round()}m) • '
        '${_position!.latitude.toStringAsFixed(5)}, ${_position!.longitude.toStringAsFixed(5)}',
        green,
      );
    }
    return const SizedBox.shrink();
  }

  Widget _aiChip() {
    if (_aiRunning) {
      return _infoRow(Icons.smart_toy_outlined, 'AI is checking the photo...', Colors.grey, loading: true);
    }
    if (_aiCategory.isNotEmpty) {
      return _infoRow(
        Icons.smart_toy_outlined,
        'AI detected: $_aiCategory (${(_aiConfidence * 100).toStringAsFixed(0)}%) — attached as evidence',
        const Color(0xFF7C3AED),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _infoRow(IconData icon, String text, Color color, {bool loading = false}) {
    return Row(
      children: [
        loading
            ? SizedBox(
                width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: color))
            : Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 12))),
      ],
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: dark)),
      );

  InputDecoration _inputDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFBCDDCC)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFBCDDCC)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: green, width: 1.5),
        ),
      );
}