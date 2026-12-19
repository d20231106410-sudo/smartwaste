import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';
import '../config/waste_categories.dart';
import '../config/xai_profiles.dart';


class XaiPrediction {
  final int index;
  final String modelLabel;
  final WasteItem item;
  final double score;
  const XaiPrediction({
    required this.index,
    required this.modelLabel,
    required this.item,
    required this.score,
  });

  WasteCategory get category => item.category;
  String get percent => '${(score * 100).toStringAsFixed(1)}%';
}
class CategoryScore {
  final WasteCategory category;
  final double score;

  const CategoryScore(this.category, this.score);

  String get percent => '${(score * 100).toStringAsFixed(1)}%';
}

class ClassificationResult {
  final String imagePath;
  final img.Image resized; 
  final Float32List input; 
  final List<XaiPrediction> ranked; 
  final List<CategoryScore> categories; 

  ClassificationResult({
    required this.imagePath,
    required this.resized,
    required this.input,
    required this.ranked,
    required this.categories,
  });

  CategoryScore get topCategory => categories.first;

  XaiPrediction get top =>
      ranked.firstWhere((p) => p.category == topCategory.category);

  XaiPrediction? get second {
    for (final p in ranked) {
      if (p.index != top.index) return p;
    }
    return null;
  }

  CategoryScore? get secondCategory =>
      categories.length > 1 ? categories[1] : null;

  bool get isConfused =>
      secondCategory != null &&
      (topCategory.score - secondCategory!.score) < 0.15;

  bool get isItemConfused =>
      second != null &&
      second!.category == top.category &&
      (top.score - second!.score) < 0.15;

  String get confidenceLevel {
    if (topCategory.score >= 0.80) return 'High';
    if (topCategory.score >= 0.60) return 'Medium';
    return 'Low';
  }
}

class HeatmapResult {
  final List<List<double>> grid; 
  final Uint8List originalPng; 
  final Uint8List overlayPng;
  final String focusArea; 
  final double coverage; 

  HeatmapResult({
    required this.grid,
    required this.originalPng,
    required this.overlayPng,
    required this.focusArea,
    required this.coverage,
  });
}

class XaiService {
  final Interpreter interpreter;
  final List<String> labels;

  static const int size = 224;
  static const int patch = 56;
  static const int stride = 28; 
  static const int cells = size ~/ stride;
  static const double fillValue = 0.5; 

  XaiService({required this.interpreter, required this.labels}) {

    final outShape = interpreter.getOutputTensor(0).shape;
    if (outShape.last != labels.length) {
      throw Exception(
        'Model output has ${outShape.last} classes but labels.txt has '
        '${labels.length}. Update labels.txt to match the new model.',
      );
    }
  }

  Future<ClassificationResult> classify(String imagePath) async {
    final rawBytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) throw Exception('Cannot decode image');

    final upright = img.bakeOrientation(decoded);
    final resized = img.copyResize(upright, width: size, height: size);

    final input = _toInput(resized);
    final scores = _predict(input);

    final ranked = <XaiPrediction>[];
    final catSum = <WasteCategory, double>{};
    for (int i = 0; i < scores.length; i++) {
      final label = labels[i];
      final item = WasteItems.fromModelLabel(label) ?? WasteItems.fallback;
      ranked.add(XaiPrediction(
        index: i,
        modelLabel: label,
        item: item,
        score: scores[i],
      ));
      catSum[item.category] = (catSum[item.category] ?? 0) + scores[i];
    }
    ranked.sort((a, b) => b.score.compareTo(a.score));

    final categories = catSum.entries
        .map((e) => CategoryScore(e.key, e.value))
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    return ClassificationResult(
      imagePath: imagePath,
      resized: resized,
      input: input,
      ranked: ranked,
      categories: categories,
    );
  }

  Future<HeatmapResult> explain(
    ClassificationResult result, {
    void Function(double progress)? onProgress,
  }) async {
    final classIndex = result.top.index;
    final baseScore = result.top.score;

    final sum = List.generate(cells, (_) => List.filled(cells, 0.0));
    final count = List.generate(cells, (_) => List.filled(cells, 0));

    final positions = (size - patch) ~/ stride + 1; // 7
    final total = positions * positions; // 49 kali run
    final work = Float32List(result.input.length);
    int done = 0;

    for (int py = 0; py < positions; py++) {
      for (int px = 0; px < positions; px++) {

        work.setAll(0, result.input);
        final x0 = px * stride;
        final y0 = py * stride;
        for (int y = y0; y < y0 + patch; y++) {
          for (int x = x0; x < x0 + patch; x++) {
            final idx = (y * size + x) * 3;
            work[idx] = fillValue;
            work[idx + 1] = fillValue;
            work[idx + 2] = fillValue;
          }
        }

        final newScore = _predict(work)[classIndex];
        final drop = math.max(0.0, baseScore - newScore);

        final cs = patch ~/ stride;
        for (int cy = py; cy < py + cs; cy++) {
          for (int cx = px; cx < px + cs; cx++) {
            sum[cy][cx] += drop;
            count[cy][cx]++;
          }
        }

        done++;
        onProgress?.call(done / total);
        // Bagi UI peluang update (spinner tak freeze)
        await Future.delayed(Duration.zero);
      }
    }

    final grid = List.generate(cells, (_) => List.filled(cells, 0.0));
    double maxVal = 0;
    for (int y = 0; y < cells; y++) {
      for (int x = 0; x < cells; x++) {
        grid[y][x] = count[y][x] == 0 ? 0.0 : sum[y][x] / count[y][x];
        maxVal = math.max(maxVal, grid[y][x]);
      }
    }
    if (maxVal > 0) {
      for (int y = 0; y < cells; y++) {
        for (int x = 0; x < cells; x++) {
          grid[y][x] /= maxVal;
        }
      }
    }

    return HeatmapResult(
      grid: grid,
      originalPng: Uint8List.fromList(img.encodePng(result.resized)),
      overlayPng: _buildOverlay(result.resized, grid),
      focusArea: _focusArea(grid),
      coverage: _coverage(grid),
    );
  }

  static List<String> buildReasons(
    ClassificationResult r, [
    HeatmapResult? heat,
  ]) {
    final item = r.top.item;
    final cat = r.topCategory.category;
    final profile = item.xai;
    final reasons = <String>[
      item.xaiReason,
      '${item.name} belongs to the ${cat.name} category.',
    ];

    if (heat != null) {
      reasons.add(
        'The highlighted area (${heat.focusArea}) influenced this decision the most.',
      );
      if (heat.coverage < 0.25) {
        reasons.add('The AI focused on a small, specific part of the image.');
      } else if (heat.coverage > 0.6) {
        reasons.add('The AI looked at most of the image to decide.');
      }
    }

    final second = r.second;
    if (second != null && second.score >= 0.05) {
      final why = profile.notThis[second.modelLabel.toLowerCase()];
      if (why != null) reasons.add(why);
    }

    // Confidence Level
    final pct = r.topCategory.percent;
    switch (r.confidenceLevel) {
      case 'High':
        reasons.add('The AI is very confident this is ${cat.name} ($pct).');
        break;
      case 'Medium':
        reasons.add('The AI is fairly confident this is ${cat.name} ($pct).');
        break;
      default:
        reasons.add(
          'The AI is not very sure ($pct). ${profile.photoTip}',
        );
    }

    // AI keliru antara 2 category
    if (r.isConfused) {
      final sc = r.secondCategory!;
      reasons.add(
        'It also looks a bit like ${sc.category.name} (${sc.percent}), '
        'so double-check before disposing.',
      );
    } else if (r.isItemConfused) {

      reasons.add(
        'It could also be ${second!.item.name} (${second.percent}), '
        'but both are ${cat.name}, so the disposal method is the same.',
      );
    }
    return reasons;
  }

  Float32List _toInput(img.Image resized) {
    final data = Float32List(size * size * 3);
    int i = 0;
    for (int y = 0; y < size; y++) {
      for (int x = 0; x < size; x++) {
        final p = resized.getPixel(x, y);
        data[i++] = p.r / 255.0;
        data[i++] = p.g / 255.0;
        data[i++] = p.b / 255.0;
      }
    }
    return data;
  }

  List<double> _predict(Float32List input) {
    final output = [List<double>.filled(labels.length, 0.0)];
    interpreter.run(input.buffer, output);
    return List<double>.from(output[0]);
  }

  double _sample(List<List<double>> g, double fx, double fy) {
    fx = fx.clamp(0.0, cells - 1.0).toDouble();
    fy = fy.clamp(0.0, cells - 1.0).toDouble();
    final x0 = fx.floor(), y0 = fy.floor();
    final x1 = math.min(x0 + 1, cells - 1), y1 = math.min(y0 + 1, cells - 1);
    final tx = fx - x0, ty = fy - y0;
    final top = g[y0][x0] * (1 - tx) + g[y0][x1] * tx;
    final bot = g[y1][x0] * (1 - tx) + g[y1][x1] * tx;
    return top * (1 - ty) + bot * ty;
  }
  Uint8List _buildOverlay(img.Image base, List<List<double>> grid) {
    final out = img.Image.from(base);
    for (int y = 0; y < size; y++) {
      for (int x = 0; x < size; x++) {
        final v = _sample(
          grid,
          (x + 0.5) / stride - 0.5,
          (y + 0.5) / stride - 0.5,
        );
        if (v < 0.15) continue;

        final a = v * 0.65; 
        final cr = 255 + (229 - 255) * v;
        final cg = 235 + (57 - 235) * v;
        final cb = 59 + (53 - 59) * v;

        final p = base.getPixel(x, y);
        out.setPixelRgb(
          x,
          y,
          (p.r * (1 - a) + cr * a).round(),
          (p.g * (1 - a) + cg * a).round(),
          (p.b * (1 - a) + cb * a).round(),
        );
      }
    }
    return Uint8List.fromList(img.encodePng(out));
  }

  String _focusArea(List<List<double>> g) {
    int bx = 0, by = 0;
    double best = -1;
    for (int y = 0; y < cells; y++) {
      for (int x = 0; x < cells; x++) {
        if (g[y][x] > best) {
          best = g[y][x];
          bx = x;
          by = y;
        }
      }
    }
    const rows = ['top', 'middle', 'bottom'];
    const cols = ['left', 'centre', 'right'];
    final r = rows[(by * 3) ~/ cells];
    final c = cols[(bx * 3) ~/ cells];
    if (r == 'middle' && c == 'centre') return 'centre';
    return '$r-$c';
  }
  double _coverage(List<List<double>> g) {
    int n = 0;
    for (final row in g) {
      for (final v in row) {
        if (v >= 0.5) n++;
      }
    }
    return n / (cells * cells);
  }
}