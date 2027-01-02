import 'dart:io';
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
  final double aspectRatio; // lebar / tinggi gambar asal
  final Float32List input; // input model, dipakai semula untuk findFocus
  final List<XaiPrediction> ranked; 
  final List<CategoryScore> categories; 

  ClassificationResult({
    required this.imagePath,
    required this.aspectRatio,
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

/// Bahagian gambar yang paling mempengaruhi AI (Occlusion Sensitivity).
/// cx, cy dan radius ialah nisbah 0..1 daripada saiz gambar.
class FocusResult {
  final double cx;
  final double cy;
  final double radius;
  final double before; // skor item, gambar penuh
  final double after; // skor item bila bahagian ni ditutup
  final WasteItem? newGuess; // tekaan AI kalau jawapan bertukar

  const FocusResult({
    required this.cx,
    required this.cy,
    required this.radius,
    required this.before,
    required this.after,
    this.newGuess,
  });

  double get drop => before - after;

  /// Kurang 10% = tiada satu bahagian yang betul-betul menentukan
  bool get hasFocus => drop >= 0.10;
}

class XaiService {
  final Interpreter interpreter;
  final List<String> labels;

  static const int size = 224;

  // findFocus: bulatan yang ditutup dan jarak setiap langkah (pixel)
  static const int _coverRadius = 42;
  static const int _coverStep = 28;
  static const double _coverFill = 0.5; // kelabu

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

    final r = _rank(scores);

    return ClassificationResult(
      imagePath: imagePath,
      aspectRatio: upright.width / upright.height,
      input: input,
      ranked: r.ranked,
      categories: r.categories,
    );
  }

  ({List<XaiPrediction> ranked, List<CategoryScore> categories}) _rank(
      List<double> scores) {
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

    return (ranked: ranked, categories: categories);
  }

  /// Tutup gambar sikit demi sikit dengan satu bulatan, dan cari bahagian
  /// yang paling banyak menurunkan skor item. Return null kalau dibatalkan.
  Future<FocusResult?> findFocus(
    ClassificationResult result, {
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final itemIndex = result.top.index;
    final work = Float32List(result.input.length);
    const last = size - _coverRadius;
    final steps = (last - _coverRadius) ~/ _coverStep + 1; // 6
    final total = steps * steps; // 36 kali run

    List<double>? bestScores;
    int bestX = 0, bestY = 0, done = 0;

    for (int cy = _coverRadius; cy <= last; cy += _coverStep) {
      for (int cx = _coverRadius; cx <= last; cx += _coverStep) {
        if (isCancelled?.call() ?? false) return null;

        work.setAll(0, result.input);
        for (int y = cy - _coverRadius; y < cy + _coverRadius; y++) {
          for (int x = cx - _coverRadius; x < cx + _coverRadius; x++) {
            final dx = x - cx, dy = y - cy;
            if (dx * dx + dy * dy > _coverRadius * _coverRadius) continue;
            final idx = (y * size + x) * 3;
            work[idx] = _coverFill;
            work[idx + 1] = _coverFill;
            work[idx + 2] = _coverFill;
          }
        }

        final scores = _predict(work);
        if (bestScores == null || scores[itemIndex] < bestScores[itemIndex]) {
          bestScores = scores;
          bestX = cx;
          bestY = cy;
        }

        done++;
        onProgress?.call(done / total);
        // Bagi UI peluang update (page tak freeze)
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
    }

    // Jawapan AI bila bahagian tu ditutup (cara pilih sama macam classify)
    final covered = _rank(bestScores!);
    final topCategory = covered.categories.first.category;
    final guess = covered.ranked.firstWhere((p) => p.category == topCategory);

    return FocusResult(
      cx: bestX / size,
      cy: bestY / size,
      radius: _coverRadius / size,
      before: result.top.score,
      after: bestScores[itemIndex],
      newGuess: guess.index == itemIndex ? null : guess.item,
    );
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
}
