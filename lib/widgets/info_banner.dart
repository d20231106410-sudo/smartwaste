import 'package:flutter/material.dart';

// Kotak info biru, penuh sampai hujung screen.
// Icon (i) duduk sebelah perkataan pertama dan sama besar dengan tulisan.
class InfoBanner extends StatelessWidget {
  const InfoBanner(this.text, {super.key, this.horizontalPadding = 16});

  final String text;
  final double horizontalPadding;

  static const Color _blue = Color(0xFF1558A6);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFE3F0FD),
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 14),
      child: Text.rich(
        TextSpan(
          children: [
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsets.only(right: 5),
                child: Icon(Icons.info_outline, color: _blue, size: 16),
              ),
            ),
            TextSpan(text: text),
          ],
        ),
        style: const TextStyle(color: _blue, fontSize: 14, height: 1.45),
      ),
    );
  }
}
