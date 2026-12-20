import 'dart:async';
import 'package:flutter/material.dart';

class ScanTipsDialog {
  ScanTipsDialog._();

  static const Duration displayTime = Duration(milliseconds: 3000);

  static Future<void> show(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (_) => const _ScanTipsPopup(),
    );
  }
}

class _ScanTipsPopup extends StatefulWidget {
  const _ScanTipsPopup();

  @override
  State<_ScanTipsPopup> createState() => _ScanTipsPopupState();
}

class _ScanTipsPopupState extends State<_ScanTipsPopup> {
  static const Color green = Color(0xFF07875B);
  static const Color dark = Color(0xFF20352B);

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(ScanTipsDialog.displayTime, () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _timer?.cancel(); 
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Color(0xFFE8F6EF),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.center_focus_strong, color: green, size: 40),
            ),
            const SizedBox(height: 16),
            const Text(
              'Snap One Item Clearly',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: dark),
            ),
            const SizedBox(height: 8),
            Text(
              'Capture only ONE item at a time, up close, in good lighting, '
              'so the AI can identify it accurately.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 20),
            // Bar countdown sebelum kamera dibuka
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: ScanTipsDialog.displayTime,
                builder: (_, value, __) => LinearProgressIndicator(
                  value: value,
                  minHeight: 5,
                  backgroundColor: const Color(0xFFE8F6EF),
                  valueColor: const AlwaysStoppedAnimation<Color>(green),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Opening camera...',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}
