import 'dart:io';
import 'package:flutter/material.dart';
import '../config/xai_profiles.dart';
import '../services/xai.dart';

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

  HeatmapResult? _heat;
  double _progress = 0;
  bool _showHeatmap = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _runExplain();
  }

  Future<void> _runExplain() async {
    try {
      final heat = await widget.xai.explain(
        widget.result,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (mounted) setState(() => _heat = heat);
    } catch (e) {
      debugPrint('XAI error: $e');
      if (mounted) setState(() => _error = 'Unable to generate explanation.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final item = r.top.item;
    final cat = r.topCategory.category;
    final reasons = XaiService.buildReasons(r, _heat);

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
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

              //  Heatmap 
              _sectionTitle('Where did the AI look?'),
              const SizedBox(height: 4),
              Text(
                'Red areas influenced the AI\'s decision the most.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),
              _heatmapCard(),
              const SizedBox(height: 20),

              //  Reasons 
              _sectionTitle('Why this result?'),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: _cardDecoration(),
                child: Column(
                  children: reasons
                      .map(
                        (t) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icon(Icons.auto_awesome,
                                    size: 18, color: green),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  t,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: Color(0xFF285B45),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 20),

              //  Ciri khas category 
              _sectionTitle('Common signs of ${item.name}'),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: _cardDecoration(),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: item.xai.features
                      .map(
                        (f) => Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: cat.bg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle,
                                  size: 14, color: cat.color),
                              const SizedBox(width: 6),
                              Text(
                                f,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: cat.color,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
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

              _sectionTitle('Category Scores'),
              const SizedBox(height: 4),
              Text(
                'Each category score = total of all its items.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: _cardDecoration(),
                child: Column(
                  children: r.categories.map(_categoryBar).toList(),
                ),
              ),
              const SizedBox(height: 20),

              _sectionTitle('Top Items Detected'),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: _cardDecoration(),
                child: Column(
                  children: r.ranked.take(3).map(_predictionBar).toList(),
                ),
              ),
              const SizedBox(height: 20),

              Container(
                decoration: _cardDecoration(),
                child: Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: const ExpansionTile(
                    leading: Icon(Icons.help_outline, color: green),
                    title: Text(
                      'How does this work?',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: dark,
                      ),
                    ),
                    childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: [
                      Text(
                        'SmartWaste uses a technique called Occlusion '
                        'Sensitivity. The app covers small parts of your photo '
                        'one by one and checks how much the AI\'s confidence '
                        'drops. If covering an area makes the confidence drop '
                        'a lot, that area is important for the decision and is '
                        'shown in red.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: Colors.black54,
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

  Widget _heatmapCard() {
    final heat = _heat;

    Widget image;
    if (_error != null) {
      image = Center(
        child: Text(_error!, style: const TextStyle(color: Colors.red)),
      );
    } else if (heat == null) {
      // Tengah kira heatmap
      image = Stack(
        fit: StackFit.expand,
        children: [
          Image.file(File(widget.result.imagePath), fit: BoxFit.cover),
          Container(color: Colors.black.withOpacity(0.45)),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: CircularProgressIndicator(
                    value: _progress == 0 ? null : _progress,
                    color: Colors.white,
                    strokeWidth: 5,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Analysing image... ${(_progress * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      image = Image.memory(
        _showHeatmap ? heat.overlayPng : heat.originalPng,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: image,
            ),
          ),
          if (heat != null) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('Heatmap'),
                  selected: _showHeatmap,
                  selectedColor: const Color(0xFFDCF5E8),
                  onSelected: (_) => setState(() => _showHeatmap = true),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Original'),
                  selected: !_showHeatmap,
                  selectedColor: const Color(0xFFDCF5E8),
                  onSelected: (_) => setState(() => _showHeatmap = false),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Legend
            Row(
              children: [
                Text('Low',
                    style:
                        TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFFEFEFEF),
                          Color(0xFFFFEB3B),
                          Color(0xFFE53935),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text('High influence',
                    style:
                        TextStyle(fontSize: 11, color: Colors.grey.shade600)),
              ],
            ),
          ],
        ],
      ),
    );
  }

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
