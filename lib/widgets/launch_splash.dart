import 'package:flutter/material.dart';

import 'package:UangKu/services/app_appearance.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'bear_painter.dart';

/// Paint the bear first, then prepare and mount the app behind it.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({
    super.key,
    required this.artwork,
    required this.prepareApp,
    required this.child,
  });

  final LaunchArtwork artwork;
  final Future<void> Function() prepareApp;
  final Widget child;

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1080),
  );
  bool _ready = false;
  bool _fading = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final motion = _controller.forward();
      await widget.prepareApp();
      if (!mounted) return;
      setState(() => _ready = true);
      // If setup was slow, the motion has already finished. Only fade once.
      await motion;
      if (mounted) setState(() => _fading = true);
    });
  }

  void _finish() {
    setState(() => _finished = true);
    widget.artwork.image.dispose();
  }

  @override
  void dispose() {
    if (!_finished) widget.artwork.image.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        if (_ready)
          ExcludeSemantics(excluding: !_finished, child: widget.child),
        if (!_finished)
          AnimatedOpacity(
            key: const ValueKey('launch-bear'),
            opacity: _fading ? 0 : 1,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            onEnd: _finish,
            child: ColoredBox(
              color: dark
                  ? AppColors.darkBackground
                  : AppColors.lightBackground,
              child: Center(
                child: RepaintBoundary(
                  child: CustomPaint(
                    willChange: true,
                    size: Size.square(widget.artwork.dimension),
                    painter: BearPainter(widget.artwork.image, _controller),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
