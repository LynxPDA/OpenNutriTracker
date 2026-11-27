import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';

/// First screen shown on launch: the OpenNutriTracker logo with the spoon
/// making a single accelerating-then-settling spin, after which it routes on
/// to the main screen (returning user) or onboarding (first run).
///
/// The native launch screen (Android `launch_background`, iOS
/// `LaunchScreen.storyboard`) paints the same canvas colour behind the Flutter
/// engine while it boots, so the hand-off into this animated splash is seamless.
class SplashScreen extends StatefulWidget {
  /// Whether the user has already completed onboarding. Decides where the
  /// splash routes once the animation finishes.
  final bool userInitialized;

  const SplashScreen({super.key, required this.userInitialized});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _logoSize = 168.0;
  // Hive and initLocator() have already finished by the time `runApp()`
  // runs, so this screen holds the launch for no functional reason. It used
  // to hold it for 350 ms + 1700 ms = 2.05 s on every cold start; the beat is
  // now one frame's worth of nothing and the spin short enough that the whole
  // screen is gone inside 250 ms.
  static const _spinDuration = Duration(milliseconds: 180);

  late final AnimationController _controller;
  late final Animation<double> _spin;
  Timer? _startTimer;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _spinDuration);

    // Accelerate in, then decelerate to a stop — mirrors the design mock's
    // cubic-bezier easing (0.45, 0, 0.12, 1). A single full turn (turns: 0 → 1)
    // leaves the spoon back in its original upright position.
    _spin = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(
        parent: _controller, curve: const Cubic(0.45, 0.0, 0.12, 1.0)));

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) _goNext();
    });

    // Honour the OS "reduce motion" setting: no beat, no spin, no wait.
    final reduceMotion = WidgetsBinding.instance.platformDispatcher
        .accessibilityFeatures.disableAnimations;
    if (reduceMotion) {
      // A zero-length timer rather than a post-frame callback: the latter
      // needs a pumped frame, and this screen may never paint one.
      _startTimer = Timer(Duration.zero, _goNext);
    } else {
      // No beat before the spin: the logo is already upright and the app is
      // already built, so the only thing a pause adds is a held breath.
      _controller.forward();
    }
  }

  void _goNext() {
    if (_navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacementNamed(widget.userInitialized
        ? NavigationOptions.mainRoute
        : NavigationOptions.onboardingRoute);
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // The spoon follows the theme, matching the app's own white/dark logo
    // variants: black on the light canvas, white on the dark canvas.
    final spoonColor = isDark ? Colors.white : Colors.black;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Center(
        child: SizedBox(
          width: _logoSize,
          height: _logoSize,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // The SVG carried a hardcoded neon green that clashed with
              // AppPalette's own green and ignored the user's accent colour.
              SvgPicture.asset(
                'assets/icon/ont_splash_rings.svg',
                width: _logoSize,
                height: _logoSize,
                colorFilter: ColorFilter.mode(
                  Theme.of(context).colorScheme.primary,
                  BlendMode.srcIn,
                ),
              ),
              RotationTransition(
                turns: _spin,
                child: SvgPicture.asset(
                  'assets/icon/ont_splash_spoon.svg',
                  width: _logoSize,
                  height: _logoSize,
                  // `theme:` is deprecated and never took effect, so the
                  // spoon was drawn in the SVG's own fill rather than the
                  // colour the theme asks for.
                  colorFilter: ColorFilter.mode(spoonColor, BlendMode.srcIn),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
