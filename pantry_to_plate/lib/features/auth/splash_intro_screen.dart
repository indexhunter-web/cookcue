import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/food_image_helper.dart';
import '../../core/widgets/soft_3d_card.dart';

/// Plays the Cookcue intro video (`assets/videos/cookcue_intro.mp4`),
/// with a graceful animated fallback when video playback
/// is unavailable (e.g. headless widget tests), then reveals [child].
class SplashIntroGate extends StatefulWidget {
  const SplashIntroGate({
    super.key,
    required this.child,
    this.skipIntro = false,
  });

  final Widget child;
  final bool skipIntro;

  @override
  State<SplashIntroGate> createState() => _SplashIntroGateState();
}

class _SplashIntroGateState extends State<SplashIntroGate>
    with SingleTickerProviderStateMixin {
  static const String _introVideoAsset = 'assets/videos/cookcue_intro.mp4';

  late final AnimationController _controller;
  late final Animation<double> _logoScale;
  late final Animation<double> _titleFade;
  late final Animation<Offset> _quoteSlide;
  late final Animation<double> _quoteFade;

  VideoPlayerController? _videoController;
  bool _videoReady = false;
  bool _videoFailed = false;
  Timer? _advanceTimer;
  late bool _showGetStarted;

  @override
  void initState() {
    super.initState();
    _showGetStarted = widget.skipIntro;

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );

    _logoScale = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOutBack),
    );
    _titleFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.15, 0.65, curve: Curves.easeOut),
    );
    _quoteFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.45, 0.95, curve: Curves.easeOut),
    );
    _quoteSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.45, 0.95, curve: Curves.easeOutCubic),
      ),
    );

    if (!widget.skipIntro) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.forward();
        _initIntroVideo();
      });
    }
  }

  Future<void> _initIntroVideo() async {
    // Safety fallback timer in case video decoding fails or stalls on a device.
    _scheduleFinish(const Duration(milliseconds: 2800));

    final videoCtrl = VideoPlayerController.asset(_introVideoAsset);
    _videoController = videoCtrl;
    try {
      await videoCtrl.initialize();
      if (!mounted || _showGetStarted) return;

      final duration = videoCtrl.value.duration;
      if (duration > Duration.zero) {
        _scheduleFinish(duration + const Duration(milliseconds: 700));
      } else {
        _scheduleFinish(const Duration(milliseconds: 5200));
      }

      await videoCtrl.setLooping(false);
      await videoCtrl.setVolume(1.0);
      videoCtrl.addListener(_onVideoTick);

      if (mounted) {
        setState(() => _videoReady = true);
      }
      await videoCtrl.play();
    } catch (_) {
      // Headless widget tests or unsupported codecs keep the branded fallback.
      if (mounted) {
        setState(() => _videoFailed = true);
      }
    }
  }

  void _scheduleFinish(Duration delay) {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(delay, _finishIntro);
  }

  void _onVideoTick() {
    final ctrl = _videoController;
    if (ctrl == null || !mounted || _showGetStarted) return;
    final val = ctrl.value;
    if (val.isInitialized &&
        val.duration > Duration.zero &&
        val.position >= val.duration - const Duration(milliseconds: 120)) {
      _finishIntro();
    }
  }

  void _finishIntro() {
    _advanceTimer?.cancel();
    _videoController?.removeListener(_onVideoTick);
    _videoController?.pause();
    if (mounted && !_showGetStarted) {
      setState(() => _showGetStarted = true);
    }
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    _controller.dispose();
    _videoController?.removeListener(_onVideoTick);
    _videoController?.dispose();
    super.dispose();
  }

  Widget _buildFallbackIntro(ThemeData theme) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: _logoScale,
                child: Soft3DSurface(
                  borderRadius: 34,
                  padding: const EdgeInsets.all(16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.asset(
                      FoodImageHelper.logoAsset,
                      width: 112,
                      height: 112,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.ramen_dining_rounded,
                        size: 56,
                        color: AppTheme.coral,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FadeTransition(
                opacity: _titleFade,
                child: Text(
                  'Cookcue',
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontSize: 34,
                    letterSpacing: -0.8,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FadeTransition(
                opacity: _quoteFade,
                child: SlideTransition(
                  position: _quoteSlide,
                  child: Text(
                    '"reminds you what to cook before each meal"',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.mutedInk,
                      fontStyle: FontStyle.italic,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final videoCtrl = _videoController;
    final showVideo = _videoReady &&
        !_videoFailed &&
        videoCtrl != null &&
        videoCtrl.value.isInitialized;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: _showGetStarted
          ? KeyedSubtree(
              key: const ValueKey('get_started'),
              child: widget.child,
            )
          : Scaffold(
              key: const ValueKey('cookcue_intro'),
              backgroundColor:
                  showVideo ? Colors.black : theme.scaffoldBackgroundColor,
              body: showVideo
                  ? SizedBox.expand(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: videoCtrl.value.size.width > 0
                              ? videoCtrl.value.size.width
                              : 1080,
                          height: videoCtrl.value.size.height > 0
                              ? videoCtrl.value.size.height
                              : 1920,
                          child: VideoPlayer(videoCtrl),
                        ),
                      ),
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _finishIntro,
                      child: _buildFallbackIntro(theme),
                    ),
            ),
    );
  }
}
