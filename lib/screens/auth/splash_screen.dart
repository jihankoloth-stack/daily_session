import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:provider/provider.dart';

const _kNavy = Color(0xFF0A1A5C);
const _kBlue = Color(0xFF1B4FD4);
const _kLogoPath = AuthConstants.logoAsset;
const _kTotal = 4.3; // seconds (last 0.3s is the pause before navigating)

class SplashScreen extends StatefulWidget {
  /// Optional builder for the next screen. When omitted, routes via [AppRoutes]
  /// based on the authenticated [AppAuthProvider] session state.
  final WidgetBuilder? next;
  const SplashScreen({super.key, this.next});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _main = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_kTotal * 1000).round()),
  );
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  late final AnimationController _reducedWait = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  bool _init = false;
  bool _started = false;
  bool _reduced = false;
  bool _navigated = false;
  Future<void>? _authInitFuture;

  @override
  void initState() {
    super.initState();
    _main.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_reduced) {
        unawaited(_next());
      }
    });
    _reducedWait.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        unawaited(_next());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _reduced = true;
      _main.value = 1;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _authInitFuture = context.read<AppAuthProvider>().initialize();

      if (reduceMotion) {
        _start();
        return;
      }

      // Preload the logo cleanly so it does not pop in late on web.
      precacheImage(const AssetImage(_kLogoPath), context)
          .timeout(const Duration(milliseconds: 250))
          .then((_) => _start(), onError: (_) => _start());
    });
  }

  void _start() {
    if (_started || !mounted) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _reduced = true;
      _main.value = 1;
      _reducedWait.forward(from: 0);
      return;
    }
    _main.forward();
    _loop.repeat(reverse: true);
  }

  Future<void> _next() async {
    if (!mounted || _navigated) return;
    if (_authInitFuture != null) {
      try {
        await _authInitFuture;
      } catch (_) {
        // Error state is handled on the destination screen / auth provider.
      }
    }
    if (!mounted || _navigated) return;
    _navigated = true;

    final auth = context.read<AppAuthProvider>();
    String targetRoute = AppRoutes.login;
    if (auth.isAuthenticated && auth.recoveringPassword) {
      targetRoute = AppRoutes.changePassword;
    } else if (auth.isAuthorized) {
      targetRoute = AppRoutes.dashboardForRole(auth.role);
    }

    final materialApp = context.findAncestorWidgetOfExactType<MaterialApp>();
    final namedBuilder = materialApp?.routes?[targetRoute];

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<dynamic>(
        settings: RouteSettings(name: targetRoute),
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (ctx, _, _) {
          if (widget.next != null) {
            return widget.next!(ctx);
          }
          if (namedBuilder != null) {
            return namedBuilder(ctx);
          }
          final generated = AppRoutes.onGenerateRoute(
            RouteSettings(name: targetRoute),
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
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _main.dispose();
    _loop.dispose();
    _reducedWait.dispose();
    super.dispose();
  }

  // Progress (0..1) of a step that runs from [from] to [to] seconds.
  double _v(double from, double to, [Curve curve = Curves.linear]) =>
      Interval(from / _kTotal, to / _kTotal, curve: curve).transform(_main.value);

  double _c(double v) => v.clamp(0.0, 1.0).toDouble();

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final isPhone = screenSize.width < AuthConstants.tabletBreakpoint;
    // Scale cleanly for phones (~0.85..1.0), tablets, and laptops (up to 1.55).
    final s = (screenSize.shortestSide / 400).clamp(0.85, 1.55).toDouble();

    return Scaffold(
      backgroundColor: Colors.white,
      body: ClipRect(
        child: AnimatedBuilder(
          animation: Listenable.merge([_main, _loop]),
          builder: (context, _) {
            final l = Curves.easeInOut.transform(_loop.value);
            final drift = Offset(-12 * s * l, 14 * s * l);
            return Stack(
              children: [
                // Decorative dark blue graphics anchored to corners
                Positioned(
                  right: -120 * s,
                  top: -100 * s,
                  child: _gfx(
                    0.0,
                    Alignment.topRight,
                    drift,
                    _circleTopRight(s),
                  ),
                ),
                Positioned(
                  left: -140 * s,
                  bottom: -130 * s,
                  child: _gfx(
                    0.1,
                    Alignment.bottomLeft,
                    drift,
                    _circleBottomLeft(s),
                  ),
                ),
                Positioned(
                  left: 22 * s,
                  top: 118 * s,
                  child: _gfx(0.2, Alignment.center, drift, _ring(s)),
                ),
                Positioned(
                  right: 24 * s,
                  bottom: 78 * s,
                  child: _gfx(0.3, Alignment.center, drift, _dots(s)),
                ),
                Positioned(
                  right: 46 * s,
                  top: 178 * s,
                  child: _gfx(0.4, Alignment.center, drift, _square(s)),
                ),
                Positioned(
                  left: 70 * s,
                  bottom: 190 * s,
                  child: _gfx(0.5, Alignment.center, drift, _dot(s)),
                ),

                // Centered responsive content
                SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: 24 * s,
                        vertical: 20 * s,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _logo(s),
                            SizedBox(height: 22 * s),
                            _title(s, isPhone: isPhone),
                            SizedBox(height: 26 * s),
                            _bar(s),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // Scale up from 0.4 + fade in, then drift slowly.
  Widget _gfx(double delay, Alignment origin, Offset drift, Widget child) {
    final t = _v(delay, delay + 1.1, Curves.easeOutQuart);
    return Opacity(
      opacity: _c(t),
      child: Transform.translate(
        offset: drift,
        child: Transform.scale(
          scale: 0.4 + 0.6 * t,
          alignment: origin,
          child: child,
        ),
      ),
    );
  }

  Widget _circleTopRight(double s) => SizedBox(
    width: 270 * s,
    height: 270 * s,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0A1A5C), Color(0xFF0A3FD6)],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(34 * s),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0x40FFFFFF), width: 2),
          ),
        ),
      ),
    ),
  );

  Widget _circleBottomLeft(double s) => SizedBox(
    width: 310 * s,
    height: 310 * s,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [
                  Color(0xFF06113F),
                  Color(0xFF0A1A5C),
                  Color(0xFF1B4FD4),
                ],
                stops: [0, 0.55, 1],
              ),
            ),
          ),
        ),
        Positioned(
          left: -26 * s,
          top: -26 * s,
          right: -26 * s,
          bottom: -26 * s,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0x260A1A5C), width: 3),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _ring(double s) => SizedBox(
    width: 92 * s,
    height: 92 * s,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x1F0A1A5C), width: 12 * s),
      ),
    ),
  );

  Widget _dots(double s) =>
      CustomPaint(size: Size(96 * s, 96 * s), painter: _DotGridPainter(s));

  Widget _square(double s) => Transform.rotate(
    angle: 22 * math.pi / 180,
    child: Container(
      width: 46 * s,
      height: 46 * s,
      decoration: BoxDecoration(
        color: _kNavy,
        borderRadius: BorderRadius.circular(14 * s),
      ),
    ),
  );

  Widget _dot(double s) => Container(
    width: 20 * s,
    height: 20 * s,
    decoration: const BoxDecoration(color: _kBlue, shape: BoxShape.circle),
  );

  Widget _logo(double s) {
    final size = 120 * s;

    // Spring in: scale 0.3 -> 1, rotate -25deg -> 0, fade in
    final enter = _v(0.35, 1.35, Curves.easeOutBack);
    final fade = _c(_v(0.35, 0.85, Curves.easeOut));
    final scale = 0.3 + 0.7 * enter;
    final angle = (-25 * math.pi / 180) * (1 - enter);

    // Quick pulse at 0.95s
    final pulseT = _v(0.95, 1.45);
    final pulse = 1 + 0.08 * math.sin(pulseT * math.pi);

    // Pulse ring at 1.1s
    final ringT = _v(1.1, 2.5, Curves.easeOut);

    // Shine sweep at 1.6s
    final shine = -1.2 + 2.4 * _v(1.6, 2.5, Curves.easeInOut);

    final image = Image.asset(
      _kLogoPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Opacity(
            opacity: _c(0.5 * (1 - ringT)),
            child: Transform.scale(
              scale: 0.6 + 1.3 * ringT,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF0A5CFF),
                    width: 3,
                  ),
                ),
              ),
            ),
          ),
          Opacity(
            opacity: fade,
            child: Transform.rotate(
              angle: angle,
              child: Transform.scale(
                scale: scale * pulse,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // Soft blue drop shadow following the B-logo silhouette
                    Transform.translate(
                      offset: Offset(0, 14 * s),
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: 11 * s,
                          sigmaY: 11 * s,
                        ),
                        child: ColorFiltered(
                          colorFilter: const ColorFilter.mode(
                            Color(0x4D0A3FD6),
                            BlendMode.srcIn,
                          ),
                          child: image,
                        ),
                      ),
                    ),
                    // Diagonal white shine clipped to the logo shape
                    ShaderMask(
                      blendMode: BlendMode.srcATop,
                      shaderCallback: (rect) => LinearGradient(
                        begin: const Alignment(-1, -0.4),
                        end: const Alignment(1, 0.4),
                        colors: const [
                          Color(0x00FFFFFF),
                          Color(0x73FFFFFF),
                          Color(0x00FFFFFF),
                        ],
                        stops: const [0.35, 0.5, 0.65],
                        transform: _SlideGradient(shine),
                      ).createShader(rect),
                      child: image,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(double s, {required bool isPhone}) {
    if (isPhone) {
      // On mobile: first line "Daily", second line "Session Manager"
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _word('Daily', 1.4, s),
          SizedBox(height: 2 * s),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _word('Session', 1.5, s),
              SizedBox(width: 8 * s),
              _word('Manager', 1.6, s),
            ],
          ),
        ],
      );
    }

    const words = ['Daily', 'Session', 'Manager'];
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8 * s,
      runSpacing: 4 * s,
      children: [
        for (var i = 0; i < words.length; i++)
          _word(words[i], 1.4 + 0.1 * i, s),
      ],
    );
  }

  Widget _word(String text, double start, double s) {
    final t = _v(start, start + 0.6, Curves.easeOutQuart);
    return Opacity(
      opacity: _c(t),
      child: Transform.translate(
        offset: Offset(0, 22 * s * (1 - t)),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 25 * s,
            fontWeight: FontWeight.w800,
            color: _kNavy,
            height: 1.15,
            letterSpacing: -0.4,
          ),
        ),
      ),
    );
  }

  Widget _bar(double s) {
    final show = _c(_v(2.2, 2.6));
    final fill = _v(2.2, 4.0, Curves.easeInOutCubic);
    return Opacity(
      opacity: show,
      child: Container(
        width: 110 * s,
        height: 5 * s,
        decoration: BoxDecoration(
          color: const Color(0xFFDBE6FF),
          borderRadius: BorderRadius.circular(5 * s),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5 * s),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: _c(fill),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF1457E6), Color(0xFF061C8F)],
                  ),
                ),
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Moves a gradient sideways (used for the shine sweep).
class _SlideGradient extends GradientTransform {
  final double percent;
  const _SlideGradient(this.percent);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * percent, 0, 0);
}

/// Dot grid: 2 px dots every 14 px, navy at 50% opacity.
class _DotGridPainter extends CustomPainter {
  final double s;
  const _DotGridPainter(this.s);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x800A1A5C);
    final gap = 14 * s;
    for (double y = gap / 2; y < size.height; y += gap) {
      for (double x = gap / 2; x < size.width; x += gap) {
        canvas.drawCircle(Offset(x, y), 1.1 * s, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter old) => old.s != s;
}
