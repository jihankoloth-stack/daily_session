import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/auth_constants.dart';

/// Displays the app's primary logo asset (`assets/images/logo.png`).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 58, this.fit = BoxFit.contain});

  final double size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      AuthConstants.logoAsset,
      width: size,
      height: size,
      fit: fit,
    );
  }
}

/// Animated white rounded tile displaying `assets/images/logo.png`.
///
/// - Springs in on mount (scale 0.3 -> 1, rotate -25deg -> 0, fade)
/// - Gently floats and sends expanding white pulse rings (tap to replay)
/// - Shares a [Hero] tag between Login and Create Account
class AuthLogo extends StatefulWidget {
  const AuthLogo({super.key, this.tile = 84, this.logo = 58});

  final double tile;
  final double logo;

  @override
  State<AuthLogo> createState() => _AuthLogoState();
}

class _AuthLogoState extends State<AuthLogo> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  // Bounded 2-cycle float + ring animation (~5.2s) so widget tests settle cleanly.
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5200),
  );
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _in.value = 1;
      _ambient.value = 0;
    } else {
      _play();
    }
  }

  void _play() {
    _in.forward(from: 0);
    _ambient.forward(from: 0);
  }

  @override
  void dispose() {
    _in.dispose();
    _ambient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tile;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return Hero(
      tag: AuthConstants.logoHeroTag,
      child: GestureDetector(
        onTap: disableAnimations ? null : _play,
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _ambient]),
          builder: (context, _) {
            final enter = Curves.easeOutBack.transform(_in.value);
            final fade = (_in.value * 2).clamp(0.0, 1.0).toDouble();

            // 2 smooth float cycles that ease back to rest at 0.
            final lift = disableAnimations
                ? 0.0
                : -5.0 * math.sin(_ambient.value * math.pi * 2).abs() *
                    (1 - _ambient.value * 0.25);

            // 2 expanding pulse rings across the ambient duration.
            final ringCycle = (_ambient.value * 2) % 1.0;
            final showRing =
                !disableAnimations && _ambient.isAnimating && _in.value > 0.4;
            final ringOpacity = showRing
                ? (0.55 * (1 - ringCycle)).clamp(0.0, 1.0).toDouble()
                : 0.0;

            return Transform.translate(
              offset: Offset(0, lift),
              child: Opacity(
                opacity: fade,
                child: Transform.rotate(
                  angle: -25 * math.pi / 180 * (1 - enter),
                  child: Transform.scale(
                    scale: 0.3 + 0.7 * enter,
                    child: SizedBox(
                      width: t,
                      height: t,
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          if (ringOpacity > 0)
                            Opacity(
                              opacity: ringOpacity,
                              child: Transform.scale(
                                scale: 1 + 0.65 * ringCycle,
                                child: Container(
                                  width: t,
                                  height: t,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      t * 0.29,
                                    ),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Container(
                            width: t,
                            height: t,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(t * 0.29),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x40000000),
                                  blurRadius: 20,
                                  offset: Offset(0, 8),
                                ),
                              ],
                            ),
                            child: AppLogo(size: widget.logo),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
