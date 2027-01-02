import 'package:flutter/material.dart';

// Button back.
// Biasa: bulatan hijau (sama macam header) dengan anak panah putih.
// light: bulatan putih dengan anak panah kelabu gelap (Login, Register, Forgot Password).
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.light = false});

  final bool light;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Back',
      padding: EdgeInsets.zero,
      onPressed: () => Navigator.maybePop(context),
      icon: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: light ? Colors.white : const Color(0xFF07875B),
          shape: BoxShape.circle,
          border: light ? Border.all(color: const Color(0xFFD1D5DB)) : null,
        ),
        child: Icon(
          Icons.chevron_left_rounded,
          color: light ? const Color(0xFF374151) : Colors.white,
          size: 28,
        ),
      ),
    );
  }
}
