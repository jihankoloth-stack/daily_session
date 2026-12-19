import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/constants/auth_constants.dart';

/// Back arrow button that nudges 5 px left while pressed.
class AnimatedBackButton extends StatefulWidget {
  const AnimatedBackButton({
    super.key,
    this.enabled = true,
    this.onPressed,
    this.tooltip = 'Back',
  });

  final bool enabled;
  final VoidCallback? onPressed;
  final String tooltip;

  @override
  State<AnimatedBackButton> createState() => _AnimatedBackButtonState();
}

class _AnimatedBackButtonState extends State<AnimatedBackButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final shiftX = (_pressed && widget.enabled && !disableAnimations)
        ? -5.0
        : 0.0;

    return IgnorePointer(
      ignoring: !widget.enabled,
      child: Tooltip(
        message: widget.tooltip,
        child: Listener(
          onPointerDown: (_) => _setPressed(true),
          onPointerUp: (_) => _setPressed(false),
          onPointerCancel: (_) => _setPressed(false),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.enabled
                ? () {
                    HapticFeedback.lightImpact();
                    if (widget.onPressed != null) {
                      widget.onPressed!();
                    } else {
                      Navigator.maybePop(context);
                    }
                  }
                : null,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 120),
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(shiftX, 0, 0),
                  child: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// AppBar that slides down from the top (500 ms, easeOutCubic) on entry.
class AnimatedProfileAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const AnimatedProfileAppBar({
    super.key,
    required this.title,
    required this.controller,
    this.slideKey,
    this.enabled = true,
    this.actions,
  });

  final String title;
  final AnimationController controller;
  final Key? slideKey;
  final bool enabled;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;

    final appBar = AppBar(
      automaticallyImplyLeading: false,
      leading: canPop ? AnimatedBackButton(enabled: enabled) : null,
      title: Text(title),
      actions: actions,
    );

    if (disableAnimations) return appBar;

    return SlideTransition(
      key: slideKey,
      position: Tween<Offset>(
        begin: const Offset(0, -1),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(
          parent: controller,
          curve: const Interval(0.0, 0.45, curve: Curves.easeOutCubic),
        ),
      ),
      child: appBar,
    );
  }
}

/// Fade + slide up (24 px) entry wrapper with 80 ms stagger per item.
class ProfileEntryItem extends StatelessWidget {
  const ProfileEntryItem({
    super.key,
    required this.controller,
    required this.index,
    required this.child,
    this.baseDelayMs = 120,
    this.staggerMs = 80,
    this.itemDurationMs = 420,
  });

  final AnimationController controller;
  final int index;
  final Widget child;
  final int baseDelayMs;
  final int staggerMs;
  final int itemDurationMs;

  @override
  Widget build(BuildContext context) {
    final content = RepaintBoundary(child: child);
    if (MediaQuery.disableAnimationsOf(context)) return content;

    final totalMs = controller.duration?.inMilliseconds ?? 1100;
    final start = ((baseDelayMs + index * staggerMs) / totalMs)
        .clamp(0.0, 0.72)
        .toDouble();
    final end = ((baseDelayMs + index * staggerMs + itemDurationMs) / totalMs)
        .clamp(start + 0.1, 1.0)
        .toDouble();

    final animation = CurvedAnimation(
      parent: controller,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );

    return AnimatedBuilder(
      animation: animation,
      child: content,
      builder: (context, widgetChild) {
        final value = animation.value.clamp(0.0, 1.0).toDouble();
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 24),
            child: widgetChild,
          ),
        );
      },
    );
  }
}

/// Elastic pop-in wrapper for badges such as the role chip.
class AnimatedElasticPop extends StatefulWidget {
  const AnimatedElasticPop({
    super.key,
    required this.child,
    this.delay = const Duration(milliseconds: 220),
    this.duration = const Duration(milliseconds: 700),
  });

  final Widget child;
  final Duration delay;
  final Duration duration;

  @override
  State<AnimatedElasticPop> createState() => _AnimatedElasticPopState();
}

class _AnimatedElasticPopState extends State<AnimatedElasticPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool? _reduceMotion;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.delay + widget.duration,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion == null) {
      _reduceMotion = reduce;
      if (reduce) {
        _controller.value = 1;
      } else {
        _controller.forward();
      }
    } else if (reduce && !_reduceMotion!) {
      _reduceMotion = true;
      _controller.value = 1;
    } else {
      _reduceMotion = reduce;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;

    final totalMs = (widget.delay + widget.duration).inMilliseconds;
    final start = totalMs > 0
        ? (widget.delay.inMilliseconds / totalMs).clamp(0.0, 0.9)
        : 0.0;

    return ScaleTransition(
      scale: CurvedAnimation(
        parent: _controller,
        curve: Interval(start, 1.0, curve: Curves.elasticOut),
      ),
      child: widget.child,
    );
  }
}

/// Avatar with elastic pop-in, repeating soft blue pulse ring, and tap twirl.
class AnimatedProfileAvatar extends StatefulWidget {
  const AnimatedProfileAvatar({
    super.key,
    required this.radius,
    required this.child,
    this.pulseColor = AuthConstants.primaryBlue,
    this.enablePulse = true,
  });

  final double radius;
  final Widget child;
  final Color pulseColor;
  final bool enablePulse;

  @override
  State<AnimatedProfileAvatar> createState() => _AnimatedProfileAvatarState();
}

class _AnimatedProfileAvatarState extends State<AnimatedProfileAvatar>
    with TickerProviderStateMixin {
  late final AnimationController _popController;
  late final AnimationController _pulseController;
  late final AnimationController _twirlController;
  bool? _reduceMotion;

  @override
  void initState() {
    super.initState();
    _popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _twirlController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion == null) {
      _reduceMotion = reduce;
      if (reduce) {
        _popController.value = 1;
      } else {
        _popController.forward().whenComplete(() {
          if (mounted &&
              widget.enablePulse &&
              !MediaQuery.disableAnimationsOf(context)) {
            _pulseController.repeat();
          }
        });
      }
    } else if (reduce && !_reduceMotion!) {
      _reduceMotion = true;
      _popController.value = 1;
      _pulseController.stop();
      _pulseController.reset();
      _twirlController.stop();
      _twirlController.reset();
    } else if (!reduce && _reduceMotion!) {
      _reduceMotion = false;
      if (widget.enablePulse) {
        _pulseController.repeat();
      }
    }
  }

  @override
  void dispose() {
    _popController.dispose();
    _pulseController.dispose();
    _twirlController.dispose();
    super.dispose();
  }

  void _triggerTwirl() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    HapticFeedback.lightImpact();
    _twirlController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final diameter = widget.radius * 2;

    if (disableAnimations) {
      return Center(child: widget.child);
    }

    return Center(
      child: GestureDetector(
        onTap: _triggerTwirl,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: SizedBox(
            width: diameter,
            height: diameter,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (widget.enablePulse)
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, _) {
                      final t = _pulseController.value;
                      if (t == 0) return const SizedBox.shrink();
                      final scale = 1.0 + t * 0.8;
                      final opacity = (1.0 - t) * 0.7;
                      return Transform.scale(
                        scale: scale,
                        child: Container(
                          width: diameter,
                          height: diameter,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: widget.pulseColor.withValues(
                                alpha: opacity,
                              ),
                              width: 2,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                AnimatedBuilder(
                  animation: Listenable.merge([
                    _popController,
                    _twirlController,
                  ]),
                  child: widget.child,
                  builder: (context, child) {
                    final popCurve = Curves.elasticOut.transform(
                      _popController.value,
                    );
                    final popScale = popCurve;
                    final popAngle = (1 - _popController.value.clamp(0.0, 1.0)) *
                        -0.25;

                    final twirlT = _twirlController.value;
                    final twirlScale = 1.0 + math.sin(twirlT * math.pi) * 0.2;
                    final twirlAngle =
                        Curves.easeInOutCubic.transform(twirlT) * math.pi * 2;

                    return Transform.rotate(
                      angle: popAngle + twirlAngle,
                      child: Transform.scale(
                        scale: popScale * twirlScale,
                        child: child,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
