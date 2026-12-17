import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/constants/auth_constants.dart';

enum _AuthButtonPhase { idle, loading, success, error }

/// Morphing submit button:
/// idle pill -> dark navy circle spinner -> green check (success) or red X shake (error).
class AnimatedAuthButton extends StatefulWidget {
  const AnimatedAuthButton({
    super.key,
    required this.label,
    required this.color,
    required this.onPressed,
    this.validateBeforeSubmit,
    this.onSuccess,
    this.onError,
    this.onLoadingChanged,
    this.externalLoading = false,
  });

  final String label;
  final Color color;
  final Future<bool> Function()? onPressed;
  final bool Function()? validateBeforeSubmit;
  final VoidCallback? onSuccess;
  final VoidCallback? onError;
  final ValueChanged<bool>? onLoadingChanged;
  final bool externalLoading;

  @override
  State<AnimatedAuthButton> createState() => AnimatedAuthButtonState();
}

class AnimatedAuthButtonState extends State<AnimatedAuthButton>
    with TickerProviderStateMixin {
  /// Allows keyboard Enter submission to trigger the same morphing button flow.
  Future<void> triggerSubmit() => _handleTap();
  _AuthButtonPhase _phase = _AuthButtonPhase.idle;
  bool _pressed = false;
  bool _hovered = false;

  late final AnimationController _successController;
  late final AnimationController _errorController;

  @override
  void initState() {
    super.initState();
    _successController =
        AnimationController(
          vsync: this,
          duration: AuthConstants.buttonSuccessDuration,
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            widget.onSuccess?.call();
          }
        });

    _errorController =
        AnimationController(
          vsync: this,
          duration: AuthConstants.buttonErrorDuration,
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _phase = _AuthButtonPhase.idle);
          }
        });
  }

  @override
  void dispose() {
    _successController.dispose();
    _errorController.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    if (_phase != _AuthButtonPhase.idle ||
        widget.externalLoading ||
        widget.onPressed == null) {
      return;
    }

    if (widget.validateBeforeSubmit != null &&
        !widget.validateBeforeSubmit!.call()) {
      HapticFeedback.lightImpact();
      return;
    }

    final disableAnimations = MediaQuery.of(context).disableAnimations;
    HapticFeedback.lightImpact();
    setState(() {
      _pressed = false;
      _phase = _AuthButtonPhase.loading;
    });
    widget.onLoadingChanged?.call(true);

    bool ok = false;
    try {
      ok = await widget.onPressed!.call();
    } catch (_) {
      ok = false;
    }

    if (!mounted) return;

    if (ok) {
      HapticFeedback.mediumImpact();
      setState(() => _phase = _AuthButtonPhase.success);
      _successController.duration = disableAnimations
          ? const Duration(milliseconds: 50)
          : AuthConstants.buttonSuccessDuration;
      _successController.forward(from: 0);
    } else {
      HapticFeedback.heavyImpact();
      // Unlock fields immediately so the user can fix input while the error badge resets.
      widget.onLoadingChanged?.call(false);
      setState(() => _phase = _AuthButtonPhase.error);
      widget.onError?.call();
      _errorController.duration = disableAnimations
          ? const Duration(milliseconds: 120)
          : AuthConstants.buttonErrorDuration;
      _errorController.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final showSpinner =
        _phase == _AuthButtonPhase.loading ||
        (_phase == _AuthButtonPhase.idle && widget.externalLoading);
    final enabled =
        _phase == _AuthButtonPhase.idle &&
        !widget.externalLoading &&
        widget.onPressed != null;

    final Color bgColor = switch (_phase) {
      _AuthButtonPhase.loading => AuthConstants.darkLoadingNavy,
      _AuthButtonPhase.success => AuthConstants.successGreen,
      _AuthButtonPhase.error => AuthConstants.errorRed,
      _AuthButtonPhase.idle =>
        showSpinner
            ? AuthConstants.darkLoadingNavy
            : (enabled
                  ? (_hovered
                        ? Color.lerp(widget.color, Colors.black, 0.08)!
                        : widget.color)
                  : widget.color.withValues(alpha: 0.45)),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        final isCircle =
            showSpinner ||
            _phase == _AuthButtonPhase.success ||
            _phase == _AuthButtonPhase.error;
        final targetWidth = isCircle ? 56.0 : maxWidth;
        final targetRadius = isCircle ? 28.0 : 18.0;

        return Center(
          child: AnimatedBuilder(
            animation: _errorController,
            builder: (context, child) {
              double shakeX = 0;
              if (_phase == _AuthButtonPhase.error && !disableAnimations) {
                // Damped sine wave during the first ~550ms of the 1.8s error phase.
                final p = (_errorController.value / 0.32).clamp(0.0, 1.0);
                shakeX = math.sin(p * math.pi * 6) * 10 * (1 - p);
              }
              return Transform.translate(offset: Offset(shakeX, 0), child: child);
            },
            child: MouseRegion(
              cursor: enabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: AnimatedScale(
                scale: (_pressed && enabled && !disableAnimations) ? 0.96 : 1.0,
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 120),
                child: AnimatedContainer(
                  width: targetWidth,
                  height: 56,
                  duration: disableAnimations
                      ? Duration.zero
                      : AuthConstants.buttonMorphDuration,
                  curve: Curves.easeOutBack,
                  child: Material(
                    color: bgColor,
                    elevation: enabled ? (_hovered ? 8 : 4) : 0,
                    shadowColor: widget.color.withValues(alpha: 0.4),
                    animationDuration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    borderRadius: BorderRadius.circular(targetRadius),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(targetRadius),
                      onTap: enabled ? _handleTap : null,
                      onTapDown: enabled
                          ? (_) => setState(() => _pressed = true)
                          : null,
                      onTapUp: enabled
                          ? (_) => setState(() => _pressed = false)
                          : null,
                      onTapCancel: enabled
                          ? () => setState(() => _pressed = false)
                          : null,
                      child: Center(
                        child: _buildContent(showSpinner, disableAnimations),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContent(bool showSpinner, bool disableAnimations) {
    if (showSpinner) {
      return const SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 3,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      );
    }

    if (_phase == _AuthButtonPhase.success) {
      if (disableAnimations) {
        return const Icon(Icons.check_rounded, color: Colors.white, size: 28);
      }
      return AnimatedBuilder(
        animation: _successController,
        builder: (context, child) {
          final pop = Curves.elasticOut.transform(
            (_successController.value / 0.45).clamp(0.0, 1.0),
          );
          return Transform.scale(scale: pop, child: child);
        },
        child: const Icon(Icons.check_rounded, color: Colors.white, size: 28),
      );
    }

    if (_phase == _AuthButtonPhase.error) {
      return const Icon(Icons.close_rounded, color: Colors.white, size: 26);
    }

    return Text(
      widget.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    );
  }
}

/// Interactive text link with hover/press color transition, animated underline,
/// press scale, and >=48px accessible touch target.
class AnimatedAuthLink extends StatefulWidget {
  const AnimatedAuthLink({
    super.key,
    required this.label,
    required this.onTap,
    this.color = AuthConstants.brandNavy,
    this.hoverColor = AuthConstants.primaryBlue,
    this.fontWeight = FontWeight.w700,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onTap;
  final Color color;
  final Color hoverColor;
  final FontWeight fontWeight;
  final bool enabled;

  @override
  State<AnimatedAuthLink> createState() => _AnimatedAuthLinkState();
}

class _AnimatedAuthLinkState extends State<AnimatedAuthLink> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && widget.onTap != null;
    final highlighted = active && (_hovered || _pressed);
    final disableAnimations = MediaQuery.of(context).disableAnimations;

    return MouseRegion(
      cursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: (_pressed && active && !disableAnimations) ? 0.96 : 1.0,
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 120),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: active
                ? () {
                    HapticFeedback.lightImpact();
                    widget.onTap?.call();
                  }
                : null,
            onTapDown: active ? (_) => setState(() => _pressed = true) : null,
            onTapUp: active ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: active
                ? () => setState(() => _pressed = false)
                : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AuthConstants.minTouchTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 12,
                ),
                child: IntrinsicWidth(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedDefaultTextStyle(
                        duration: disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        style: TextStyle(
                          color: active
                              ? (highlighted ? widget.hoverColor : widget.color)
                              : AuthConstants.mutedText,
                          fontSize: 14,
                          fontWeight: widget.fontWeight,
                        ),
                        child: Text(widget.label),
                      ),
                      const SizedBox(height: 2),
                      AnimatedContainer(
                        duration: disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        height: 2,
                        width: highlighted ? 32 : 0,
                        decoration: BoxDecoration(
                          color: widget.hoverColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
