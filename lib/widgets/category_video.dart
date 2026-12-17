import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Video penerangan category (NotebookLM → YouTube unlisted).
/// Papar thumbnail + butang play, buka dalam app YouTube.
class CategoryVideo extends StatelessWidget {
  final String videoUrl;
  final Color color;

  const CategoryVideo({
    super.key,
    required this.videoUrl,
    required this.color,
  });

  // Ambil video ID dari link YouTube (youtu.be / watch?v= / shorts / embed)
  static String? _videoId(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return null;
    if (uri.host.contains('youtu.be')) {
      return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    }
    if (uri.queryParameters['v'] != null) return uri.queryParameters['v'];
    final seg = uri.pathSegments;
    final i = seg.indexWhere((s) => s == 'shorts' || s == 'embed');
    if (i != -1 && i + 1 < seg.length) return seg[i + 1];
    return null;
  }

  Future<void> _open(BuildContext context) async {
    final ok = await launchUrl(
      Uri.parse(videoUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open video.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = _videoId(videoUrl);

    if (id == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'Video not available right now.',
          style: TextStyle(color: Colors.grey, fontSize: 13),
        ),
      );
    }

    return GestureDetector(
      onTap: () => _open(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                'https://img.youtube.com/vi/$id/hqdefault.jpg',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Container(color: Colors.grey.shade300),
              ),
              Container(color: Colors.black.withOpacity(0.25)),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 36),
                ),
              ),
              Positioned(
                left: 10,
                bottom: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Watch on YouTube',
                    style: TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}