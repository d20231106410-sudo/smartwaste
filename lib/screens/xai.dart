import 'dart:io';
import 'package:flutter/material.dart';
import '../config/xai_profiles.dart';
import '../services/xai.dart';
import '../widgets/app_back_button.dart';
import 'disposal_finder.dart';

/// Explainable AI. Pop dengan `true` kalau user nak scan semula.
class XaiScreen extends StatefulWidget {
  final ClassificationResult result;
  final XaiService xai;

  const XaiScreen({super.key, required this.result, required this.xai});

  @override
  State<XaiScreen> createState() => _XaiScreenState();
}

class _XaiScreenState extends State<XaiScreen> {
  static const Color green = Color(0xFF07875B);
  static const Color dark = Color(0xFF20352B);

  FocusResult? _focus;
  double _progress = 0;
  bool _focusFailed = false;
  final Set<String> _ticked = {};

  @override
  void initState() {
    super.initState();
    _findFocus();
  }

  Future<void> _findFocus() async {
    try {
      // Tunggu page siap dibuka dulu supaya animasi tak tersekat
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      final focus = await widget.xai.findFocus(
        widget.result,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        isCancelled: () => !mounted,
      );
      if (mounted && focus != null) setState(() => _focus = focus);
    } catch (e) {
      debugPrint('XAI error: $e');
      if (mounted) setState(() => _focusFailed = true);
    }
  }

  String _pct(double v) => '${(v * 100).toStringAsFixed(0)}%';

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final item = r.top.item;
    final cat = r.topCategory.category;

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('Why ${item.name}?'),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ---------- Result header ----------
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cat.bg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(item.icon, color: cat.color, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: cat.color,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${cat.title} • ${r.topCategory.percent} confidence',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _confidenceChip(r.confidenceLevel),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 1. Bahagian gambar yang paling penting
              _sectionTitle('What mattered most in your photo?'),
              const SizedBox(height: 12),
              _focusCard(),
              const SizedBox(height: 20),

              // 2. Banding dengan pilihan kedua
              if (r.second != null) ...[
                _sectionTitle('Why not ${r.second!.item.name}?'),
                const SizedBox(height: 12),
                _compareCard(r.second!),
                const SizedBox(height: 20),
              ],

              // 3. User semak sendiri
              if (item.xai.features.isNotEmpty) ...[
                _sectionTitle('Is the AI right? Check your item'),
                const SizedBox(height: 4),
                Text(
                  'Tick the signs you can see on your item.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 12),
                _checklistCard(),
                const SizedBox(height: 20),
              ],

              // 4. Langkah seterusnya
              _sectionTitle('What to do next'),
              const SizedBox(height: 12),
              _nextStepCard(),
              const SizedBox(height: 20),

              if (item.xai.safety != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDE8E8),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.warning_amber_rounded,
                          color: Color(0xFFDC2626), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item.xai.safety!,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: Color(0xFF991B1B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // Skor penuh, dibuka bila perlu
              Container(
                decoration: _cardDecoration(),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: ExpansionTile(
                    shape: const Border(),
                    collapsedShape: const Border(),
                    leading: const Icon(Icons.bar_chart_rounded, color: green),
                    title: const Text(
                      'See AI scores',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: dark,
                      ),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _smallTitle('By category'),
                      ...r.categories.map(_categoryBar),
                      const SizedBox(height: 8),
                      _smallTitle('Top 3 items'),
                      ...r.ranked.take(3).map(_predictionBar),
                      const SizedBox(height: 8),
                      _smallTitle('How does this work?'),
                      Text(
                        'The app covers your photo with a circle, one area at a '
                        'time, and checks how much the AI\'s score drops. The '
                        'area with the biggest drop is shown on your photo. '
                        'This method is called Occlusion Sensitivity. Each '
                        'category score is the total of all its items.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  // 1. Gambar user dengan bulatan pada bahagian paling penting
  Widget _focusCard() {
    final focus = _focus;
    final name = widget.result.top.item.name;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: AspectRatio(
                aspectRatio: widget.result.aspectRatio,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.file(File(widget.result.imagePath), fit: BoxFit.fill),
                      if (focus != null && focus.hasFocus)
                        CustomPaint(painter: _FocusPainter(focus)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_focusFailed)
            const Text(
              'Unable to check this photo. The result above is still valid.',
              style: TextStyle(fontSize: 13, color: dark),
            )
          else if (focus == null) ...[
            LinearProgressIndicator(
              value: _progress,
              minHeight: 6,
              color: green,
              backgroundColor: const Color(0xFFDDF3E7),
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: 8),
            Text(
              'Checking which part matters most... ${_pct(_progress)}',
              style: const TextStyle(fontSize: 13, color: dark),
            ),
          ] else if (!focus.hasFocus)
            const Text(
              'No single part decided this result. Covering any one area '
              'changed the score by less than 10%, so the AI used the whole item.',
              style: TextStyle(fontSize: 14, height: 1.45, color: dark),
            )
          else ...[
            Row(
              children: [
                _scoreBox('Full photo', _pct(focus.before), green),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(Icons.arrow_forward_rounded, color: dark),
                ),
                _scoreBox('Circle covered', _pct(focus.after),
                    const Color(0xFFDC2626)),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'The circled part mattered most. When it is covered, the AI\'s '
              'score for $name drops from ${_pct(focus.before)} to '
              '${_pct(focus.after)}.'
              '${focus.newGuess == null ? '' : ' It would guess ${focus.newGuess!.name} instead.'}',
              style: const TextStyle(fontSize: 14, height: 1.45, color: dark),
            ),
          ],
        ],
      ),
    );
  }

  Widget _scoreBox(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold, color: color),
            ),
            Text(label, style: const TextStyle(fontSize: 12, color: dark)),
          ],
        ),
      ),
    );
  }

  // 2. Kenapa bukan pilihan kedua
  Widget _compareCard(XaiPrediction second) {
    final top = widget.result.top;
    final clue = top.item.xai.notThis[second.modelLabel.toLowerCase()];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _predictionBar(top),
          _predictionBar(second),
          Text(
            clue ??
                '${second.item.name} was the closest other match, but its score '
                    'is lower (${second.percent} against ${top.percent}).',
            style: const TextStyle(fontSize: 14, height: 1.45, color: dark),
          ),
          if (clue != null) ...[
            const SizedBox(height: 6),
            Text(
              'General guide, not measured from your photo.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ],
      ),
    );
  }

  // 3. Checklist untuk user
  Widget _checklistCard() {
    final item = widget.result.top.item;
    final features = item.xai.features;
    final n = _ticked.length;
    final matched = n >= 2;

    final message = n == 0
        ? 'Tick at least 2 signs to confirm the result.'
        : matched
            ? '$n of ${features.length} signs match. This looks like ${item.name}.'
            : 'Only 1 sign matches so far. If you cannot see any others, scan again.';

    return Container(
      decoration: _cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            for (final f in features)
              CheckboxListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: const Color(0xFF2563EB),
                value: _ticked.contains(f),
                onChanged: (v) => setState(() {
                  if (v ?? false) {
                    _ticked.add(f);
                  } else {
                    _ticked.remove(f);
                  }
                }),
                title: Text(f, style: const TextStyle(fontSize: 14, color: dark)),
              ),
            Container(
              width: double.infinity,
              color: matched ? const Color(0xFFDDF3E7) : const Color(0xFFF3F4F6),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: matched ? const Color(0xFF056043) : dark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 4. Apa nak buat lepas ni, ikut tahap keyakinan
  Widget _nextStepCard() {
    final r = widget.result;
    final item = r.top.item;
    final sure = r.confidenceLevel == 'High' && !r.isConfused;

    final findDisposal = _actionButton(
      icon: Icons.location_on_outlined,
      label: 'Find Disposal',
      filled: sure,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              DisposalFinderScreen(wasteCategory: r.topCategory.category.name),
        ),
      ),
    );
    final scanAgain = _actionButton(
      icon: Icons.camera_alt_outlined,
      label: 'Scan Again',
      filled: !sure,
      onTap: () => Navigator.pop(context, true),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sure
                ? item.binTip
                : 'The AI is not fully sure. ${item.xai.photoTip}',
            style: const TextStyle(fontSize: 14, height: 1.45, color: dark),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: sure ? scanAgain : findDisposal),
              const SizedBox(width: 10),
              Expanded(child: sure ? findDisposal : scanAgain),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required bool filled,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        backgroundColor: filled ? green : Colors.white,
        foregroundColor: filled ? Colors.white : Colors.black,
        side: BorderSide(color: filled ? green : Colors.black),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _smallTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          t,
          style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.bold, color: dark),
        ),
      );

  Widget _predictionBar(XaiPrediction p) {
    final isTop = p.index == widget.result.top.index;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(p.item.icon, size: 16, color: p.category.color),
              const SizedBox(width: 8),
              Text(
                p.item.name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isTop ? FontWeight.bold : FontWeight.w500,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '(${p.category.name})',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
              const Spacer(),
              Text(
                p.percent,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: p.score.clamp(0.0, 1.0).toDouble(),
              minHeight: 8,
              backgroundColor: Colors.grey.shade100,
              valueColor: AlwaysStoppedAnimation<Color>(p.category.color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryBar(CategoryScore c) {
    final isTop = c.category == widget.result.topCategory.category;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(c.category.icon, size: 16, color: c.category.color),
              const SizedBox(width: 8),
              Text(
                c.category.name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isTop ? FontWeight.bold : FontWeight.w500,
                ),
              ),
              const Spacer(),
              Text(
                c.percent,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: c.score.clamp(0.0, 1.0).toDouble(),
              minHeight: 8,
              backgroundColor: Colors.grey.shade100,
              valueColor: AlwaysStoppedAnimation<Color>(c.category.color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _confidenceChip(String level) {
    final color = level == 'High'
        ? const Color(0xFF059669)
        : level == 'Medium'
            ? const Color(0xFFD97706)
            : const Color(0xFFDC2626);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        level,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _sectionTitle(String t) => Text(
        t,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: dark,
        ),
      );

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade100),
      );
}

// Gelapkan luar bulatan. Gambar dikecilkan jadi segi empat sama untuk model,
// jadi pada gambar asal bulatan tu dilukis ikut nisbah lebar dan tinggi.
class _FocusPainter extends CustomPainter {
  const _FocusPainter(this.focus);

  final FocusResult focus;

  @override
  void paint(Canvas canvas, Size size) {
    final circle = Rect.fromCenter(
      center: Offset(focus.cx * size.width, focus.cy * size.height),
      width: focus.radius * 2 * size.width,
      height: focus.radius * 2 * size.height,
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(circle),
      Paint()..color = const Color(0x73000000),
    );
    canvas.drawOval(
      circle,
      Paint()
        ..color = const Color(0xFFFFCF33)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }

  @override
  bool shouldRepaint(_FocusPainter old) => old.focus != focus;
}
