import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/widgets/app_logo.dart';
import 'package:provider/provider.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const String _defaultNextRoute = AppRoutes.login;

  // Brand palette
  static const Color _bgWhite = Color(0xFFFFFFFF);
  static const Color _navyDarker = Color(0xFF06113F);
  static const Color _navyDeep = Color(0xFF0A1A5C);
  static const Color _blueAccent = Color(0xFF0A3FD6);
  static const Color _blueBright = Color(0xFF1B4FD4);
  static const Color _pulseRingBlue = Color(0xFF0A5CFF);
  static const Color _trackBlue = Color(0xFFDBE6FF);
  static const Color _barStart = Color(0xFF1457E6);
  static const Color _barEnd = Color(0xFF061C8F);

  late final AnimationController _mainController;
  late final AnimationController _floatController;

  // Decorative graphic staggered entrances (0.0s - 1.1s of 4.5s)
  late final List<Animation<double>> _decorOpacity;
  late final List<Animation<double>> _decorScale;

  // Logo spring entrance (0.35s - 1.35s) + quick pulse (0.95s - 1.25s)
  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoRotation;
  late final Animation<double> _logoPulse;

  // Expanding pulse ring behind logo (1.1s - 1.85s)
  late final Animation<double> _ringScale;
  late final Animation<double> _ringOpacity;

  // Diagonal white shine across logo (1.6s - 2.25s)
  late final Animation<double> _shineProgress;

  // Title word staggered rises (1.4s, 1.5s, 1.6s; 600ms each)
  late final List<Animation<double>> _wordOpacity;
  late final List<Animation<double>> _wordSlideY;

  // Loading bar fade in (2.2s) + 1.8s fill (2.2s - 4.0s)
  late final Animation<double> _barOpacity;
  late final Animation<double> _barFill;

  bool _bootScheduled = false;
  bool _navigated = false;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _mainController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    );
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    );

    // 1. Staggered decorative entrances across 0.0s..1.1s
    const decorStarts = [0.00, 0.03, 0.06, 0.09, 0.12];
    const decorEnds = [0.24, 0.27, 0.30, 0.33, 0.36];
    _decorOpacity = List.generate(5, (i) {
      return CurvedAnimation(
        parent: _mainController,
        curve: Interval(decorStarts[i], decorEnds[i], curve: Curves.easeOutQuart),
      );
    });
    _decorScale = List.generate(5, (i) {
      return Tween<double>(begin: 0.4, end: 1.0).animate(
        CurvedAnimation(
          parent: _mainController,
          curve: Interval(
            decorStarts[i],
            decorEnds[i],
            curve: Curves.easeOutQuart,
          ),
        ),
      );
    });

    // 2. Logo springs in at 0.35s over 1.0s (0.078 -> 0.300)
    _logoOpacity = CurvedAnimation(
      parent: _mainController,
      curve: const Interval(0.078, 0.180, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(
        parent: _mainController,
        curve: const Interval(0.078, 0.300, curve: Curves.easeOutBack),
      ),
    );
    _logoRotation = Tween<double>(
      begin: -25 * math.pi / 180,
      end: 0,
    ).animate(
      CurvedAnimation(
        parent: _mainController,
        curve: const Interval(0.078, 0.300, curve: Curves.easeOutBack),
      ),
    );

    // 3. Single-image quick scale pulse at 0.95s (0.211 -> 0.278)
    _logoPulse = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.09), weight: 45),
      TweenSequenceItem(tween: Tween(begin: 1.09, end: 1.0), weight: 55),
    ]).animate(
      CurvedAnimation(
        parent: _mainController,
        curve: const Interval(0.211, 0.278, curve: Curves.easeInOut),
      ),
    );

    // 4. Pulse ring behind logo at 1.1s (0.244 -> 0.411)
    _ringScale = Tween<double>(begin: 0.6, end: 1.9).animate(
      CurvedAnimation(
        parent: _mainController,
        curve: const Interval(0.244, 0.411, curve: Curves.easeOut),
      ),
    );
    _ringOpacity = Tween<double>(begin: 0.5, end: 0.0).animate(
      CurvedAnimation(
        parent: _mainController,
        curve: const Interval(0.244, 0.411, curve: Curves.easeOut),
      ),
    );

    // 5. Diagonal white shine sweep across logo at 1.6s (0.356 -> 0.500)
    _shineProgress = CurvedAnimation(
      parent: _mainController,
      curve: const Interval(0.356, 0.500, curve: Curves.easeInOut),
    );

    // 6. Title words rise from 22px below & fade in at 1.4s, 1.5s, 1.6s (600ms each)
    const wordIntervals = [
      (0.311, 0.444),
      (0.333, 0.467),
      (0.356, 0.489),
    ];
    _wordOpacity = wordIntervals
        .map(
          (range) => CurvedAnimation(
            parent: _mainController,
            curve: Interval(range.$1, range.$2, curve: Curves.easeOutQuart),
          ),
        )
        .toList();
    _wordSlideY = wordIntervals
        .map(
          (range) => Tween<double>(begin: 22.0, end: 0.0).animate(
            CurvedAnimation(
              parent: _mainController,
              curve: Interval(range.$1, range.$2, curve: Curves.easeOutQuart),
            ),
          ),
        )
        .toList();

    // 7. Loading bar fade-in & fill from 2.2s to 4.0s (0.489 -> 0.889)
    _barOpacity = CurvedAnimation(
      parent: _mainController,
      curve: const Interval(0.489, 0.555, curve: Curves.easeOut),
    );
    _barFill = CurvedAnimation(
      parent: _mainController,
      curve: const Interval(0.489, 0.889, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    if (_bootScheduled) return;
    _bootScheduled = true;
    _reduceMotion = disableAnimations;

    if (_reduceMotion) {
      _mainController.value = 1.0;
    } else {
      _mainController.forward();
      _floatController.repeat(reverse: true);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_boot());
    });
  }

  Future<void> _boot() async {
    final auth = context.read<AppAuthProvider>();
    // 8. Reduced-motion skips to 1s; full splash waits 4.3s (4.0s fill + 300ms pause)
    final waitDuration = _reduceMotion
        ? const Duration(seconds: 1)
        : const Duration(milliseconds: 4300);

    await Future.wait([auth.initialize(), Future<void>.delayed(waitDuration)]);

    if (!mounted || _navigated) return;
    _navigated = true;

    String targetRoute = _defaultNextRoute;
    if (auth.isAuthenticated && auth.recoveringPassword) {
      targetRoute = AppRoutes.changePassword;
    } else if (auth.isAuthorized) {
      targetRoute = AppRoutes.dashboardForRole(auth.role);
    }

    _pushFadeReplacement(targetRoute);
  }

  void _pushFadeReplacement(String routeName) {
    final materialApp = context.findAncestorWidgetOfExactType<MaterialApp>();
    final namedBuilder = materialApp?.routes?[routeName];

    final pageRoute = PageRouteBuilder<dynamic>(
      settings: RouteSettings(name: routeName),
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (ctx, _, _) {
        if (namedBuilder != null) {
          return namedBuilder(ctx);
        }
        final generated = AppRoutes.onGenerateRoute(
          RouteSettings(name: routeName),
        );
        if (generated is PageRoute) {
          return generated.buildPage(
            ctx,
            kAlwaysCompleteAnimation,
            kAlwaysDismissedAnimation,
          );
        }
        return const SizedBox.shrink();
      },
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );

    Navigator.of(context).pushReplacement(pageRoute);
  }

  @override
  void dispose() {
    _mainController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  Widget _buildDecor({
    required int index,
    required Offset floatOffset,
    required Alignment scaleOrigin,
    required Widget child,
  }) {
    final t = _floatController.value;
    final dx = floatOffset.dx * (t - 0.5) * 2;
    final dy = floatOffset.dy * (t - 0.5) * 2;
    return Opacity(
      opacity: _decorOpacity[index].value.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(dx, dy),
        child: Transform.scale(
          scale: _decorScale[index].value,
          alignment: scaleOrigin,
          child: child,
        ),
      ),
    );
  }

  Widget _buildTitleWord(String word, int wordIndex) {
    return Opacity(
      opacity: _wordOpacity[wordIndex].value.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, _wordSlideY[wordIndex].value),
        child: Text(
          word,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 25,
            color: _navyDeep,
            height: 1.15,
            letterSpacing: -0.3,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final topRightSize = math.min(270.0, size.width * 0.68);
    final bottomLeftSize = math.min(310.0, size.width * 0.78);

    return Scaffold(
      backgroundColor: _bgWhite,
      body: AnimatedBuilder(
        animation: Listenable.merge([_mainController, _floatController]),
        builder: (context, _) {
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // 1. Top-right large gradient circle + inner thin 25% white ring
              Positioned(
                top: -topRightSize * 0.36,
                right: -topRightSize * 0.28,
                child: _buildDecor(
                  index: 0,
                  floatOffset: const Offset(-8, 12),
                  scaleOrigin: Alignment.topRight,
                  child: Container(
                    width: topRightSize,
                    height: topRightSize,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [_navyDeep, _blueAccent],
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: topRightSize * 0.74,
                        height: topRightSize * 0.74,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // 2. Bottom-left bigger darker circle + faint outer ring
              Positioned(
                bottom: -bottomLeftSize * 0.38,
                left: -bottomLeftSize * 0.30,
                child: _buildDecor(
                  index: 1,
                  floatOffset: const Offset(10, -10),
                  scaleOrigin: Alignment.bottomLeft,
                  child: SizedBox(
                    width: bottomLeftSize + 24,
                    height: bottomLeftSize + 24,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: bottomLeftSize + 24,
                          height: bottomLeftSize + 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _navyDeep.withValues(alpha: 0.14),
                              width: 1.5,
                            ),
                          ),
                        ),
                        Container(
                          width: bottomLeftSize,
                          height: bottomLeftSize,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.bottomLeft,
                              end: Alignment.topRight,
                              colors: [_navyDarker, _navyDeep, _blueBright],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. Top-left 92px ring (12% navy, stroke 12)
              Positioned(
                top: size.height * 0.13,
                left: -22,
                child: _buildDecor(
                  index: 2,
                  floatOffset: const Offset(12, 8),
                  scaleOrigin: Alignment.topLeft,
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _navyDeep.withValues(alpha: 0.12),
                        width: 12,
                      ),
                    ),
                  ),
                ),
              ),

              // 4. Bottom-right 96x96 dot grid (2px dots, 14px spacing, 50% navy)
              Positioned(
                bottom: size.height * 0.14,
                right: 18,
                child: _buildDecor(
                  index: 3,
                  floatOffset: const Offset(-10, -10),
                  scaleOrigin: Alignment.bottomRight,
                  child: CustomPaint(
                    size: const Size(96, 96),
                    painter: _DotGridPainter(
                      color: _navyDeep.withValues(alpha: 0.50),
                    ),
                  ),
                ),
              ),

              // 5a. Right-side rotated rounded square (46px, radius 14, 22 deg)
              Positioned(
                top: size.height * 0.42,
                right: 26,
                child: _buildDecor(
                  index: 4,
                  floatOffset: const Offset(-8, 12),
                  scaleOrigin: Alignment.centerRight,
                  child: Transform.rotate(
                    angle: 22 * math.pi / 180,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: _navyDeep,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),

              // 5b. Bottom-left small 20px circle
              Positioned(
                bottom: size.height * 0.27,
                left: 34,
                child: _buildDecor(
                  index: 4,
                  floatOffset: const Offset(12, -8),
                  scaleOrigin: Alignment.bottomLeft,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      color: _blueBright,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),

              // Main centered content (pure white background, no card behind content)
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 24,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Logo with pulse ring behind & diagonal shine sweep across
                        SizedBox(
                          width: 150,
                          height: 150,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (_ringOpacity.value > 0)
                                Opacity(
                                  opacity: _ringOpacity.value.clamp(0.0, 1.0),
                                  child: Transform.scale(
                                    scale: _ringScale.value,
                                    child: Container(
                                      width: 120,
                                      height: 120,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: _pulseRingBlue,
                                          width: 3,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              Opacity(
                                opacity: _logoOpacity.value.clamp(0.0, 1.0),
                                child: Transform.rotate(
                                  angle: _logoRotation.value,
                                  child: Transform.scale(
                                    scale:
                                        _logoScale.value * _logoPulse.value,
                                    child: Container(
                                      width: 120,
                                      height: 120,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(28),
                                        boxShadow: [
                                          BoxShadow(
                                            color: _blueAccent.withValues(
                                              alpha: 0.30,
                                            ),
                                            blurRadius: 22,
                                            offset: const Offset(0, 14),
                                          ),
                                        ],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(28),
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            const ColoredBox(
                                              color: Colors.white,
                                              child: Center(
                                                child: AppLogo(size: 86),
                                              ),
                                            ),
                                            if (_shineProgress.value > 0 &&
                                                _shineProgress.value < 1)
                                              IgnorePointer(
                                                child: _DiagonalShine(
                                                  progress:
                                                      _shineProgress.value,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        _buildTitleWord('Daily', 0),
                        _buildTitleWord('Session', 1),
                        _buildTitleWord('Manager', 2),
                        const SizedBox(height: 28),

                        // Rounded loading bar (110x5)
                        Opacity(
                          opacity: _barOpacity.value.clamp(0.0, 1.0),
                          child: Container(
                            width: 110,
                            height: 5,
                            decoration: BoxDecoration(
                              color: _trackBlue,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            clipBehavior: Clip.antiAlias,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: _barFill.value.clamp(0.0, 1.0),
                              child: Container(
                                height: 5,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  gradient: const LinearGradient(
                                    colors: [_barStart, _barEnd],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  const _DotGridPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const spacing = 14.0;
    const radius = 1.0; // 2 px diameter
    for (double y = radius; y <= size.height - radius; y += spacing) {
      for (double x = radius; x <= size.width - radius; x += spacing) {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _DiagonalShine extends StatelessWidget {
  const _DiagonalShine({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final sweep = -1.6 + 3.2 * progress;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(sweep - 0.6, -0.8),
          end: Alignment(sweep + 0.6, 0.8),
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.45),
            Colors.transparent,
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
    );
  }
}
