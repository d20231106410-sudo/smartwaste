import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class CategoryVideo extends StatefulWidget {
  final String videoUrl;
  final Color color;

  const CategoryVideo({
    super.key,
    required this.videoUrl,
    required this.color,
  });

  @override
  State<CategoryVideo> createState() => _CategoryVideoState();
}

class _CategoryVideoState extends State<CategoryVideo> {
  late final VideoPlayerController _controller;
  bool _ready = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    final url = widget.videoUrl.trim();
    _controller = url.startsWith('http')
        ? VideoPlayerController.networkUrl(Uri.parse(url))
        : VideoPlayerController.asset(url);

    _controller.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
    }).catchError((e) {
      debugPrint('Video error: $e');
      if (mounted) setState(() => _error = true);
    });

    _controller.addListener(_onTick);
  }

  void _onTick() {
    if (!mounted) return;
    // Habis main -> balik ke awal
    final v = _controller.value;
    if (v.isInitialized && !v.isPlaying && v.position >= v.duration && v.duration > Duration.zero) {
      _controller.seekTo(Duration.zero);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  void _togglePlay() {
    if (!_ready) return;
    _controller.value.isPlaying ? _controller.pause() : _controller.play();
  }

  void _openFullscreen() {
    if (!_ready) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullscreenVideo(controller: _controller),
      ),
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (_error) {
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

    if (!_ready) {
      return Container(
        height: 220,
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(child: CircularProgressIndicator(color: widget.color)),
      );
    }

    final v = _controller.value;

    return Center(
      child: ConstrainedBox(
        // Video menegak (Shorts) tak jadi terlalu tinggi
        constraints: const BoxConstraints(maxHeight: 420),
        child: AspectRatio(
          aspectRatio: v.aspectRatio,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onTap: _togglePlay,
                  child: VideoPlayer(_controller),
                ),
                // Butang play besar bila pause
                if (!v.isPlaying)
                  GestureDetector(
                    onTap: _togglePlay,
                    child: Container(
                      color: Colors.black26,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: widget.color,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.play_arrow_rounded,
                              color: Colors.white, size: 36),
                        ),
                      ),
                    ),
                  ),
                // Bar kawalan bawah
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 6, 4, 4),
                    color: Colors.black45,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        VideoProgressIndicator(
                          _controller,
                          allowScrubbing: true,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          colors: VideoProgressColors(
                            playedColor: widget.color,
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                        Row(
                          children: [
                            InkWell(
                              onTap: _togglePlay,
                              child: Icon(
                                v.isPlaying ? Icons.pause : Icons.play_arrow,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${_fmt(v.position)} / ${_fmt(v.duration)}',
                              style: const TextStyle(color: Colors.white, fontSize: 11),
                            ),
                            const Spacer(),
                            InkWell(
                              onTap: () => _controller.setVolume(v.volume > 0 ? 0 : 1),
                              child: Icon(
                                v.volume > 0 ? Icons.volume_up : Icons.volume_off,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            InkWell(
                              onTap: _openFullscreen,
                              child: const Icon(Icons.fullscreen, color: Colors.white, size: 22),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Skrin penuh (guna controller yang sama, sambung dari saat yang sama)
class _FullscreenVideo extends StatefulWidget {
  final VideoPlayerController controller;
  const _FullscreenVideo({required this.controller});

  @override
  State<_FullscreenVideo> createState() => _FullscreenVideoState();
}

class _FullscreenVideoState extends State<_FullscreenVideo> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: GestureDetector(
                onTap: () => c.value.isPlaying ? c.pause() : c.play(),
                child: AspectRatio(
                  aspectRatio: c.value.aspectRatio,
                  child: VideoPlayer(c),
                ),
              ),
            ),
            if (!c.value.isPlaying)
              Center(
                child: IconButton(
                  iconSize: 64,
                  color: Colors.white,
                  icon: const Icon(Icons.play_circle_fill),
                  onPressed: c.play,
                ),
              ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                color: Colors.white,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: VideoProgressIndicator(c, allowScrubbing: true),
            ),
          ],
        ),
      ),
    );
  }
}
