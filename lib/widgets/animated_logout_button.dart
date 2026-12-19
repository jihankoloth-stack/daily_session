import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/widgets/app_snackbar.dart';
import 'package:mini_project/widgets/confirm_dialog.dart';

enum _LogoutPhase { idle, loading, success, error }

/// Reusable animated Logout button matching the app's morphing auth button style:
/// idle pill with shine sweep -> confirm dialog -> dark navy circle spinner
/// -> green check (success) or red X shake (error).
class AnimatedLogoutButton extends StatefulWidget {
  const AnimatedLogoutButton({
    super.key,
    required this.onLogout,
    this.onSuccess,
    this.onLoadingChanged,
    this.label = 'Logout',
    this.confirmTitle = 'Log out?',
    this.confirmMessage = 'You will need to sign in again.',
    this.successMessage = 'Logged out successfully',
    this.errorMessage = 'Could not log out. Please try again.',
    this.color = AuthConstants.primaryBlue,
    this.externalLoading = false,
  });

  /// Executes the logout call. Returns true on success, false on failure.
  final Future<bool> Function() onLogout;

  /// Called after the success animation finishes (e.g., navigation).
  final VoidCallback? onSuccess;

  /// Notifies the parent when logout loading begins/ends so siblings can lock.
  final ValueChanged<bool>? onLoadingChanged;

  final String label;
  final String confirmTitle;
  final String confirmMessage;
  final String successMessage;
  final String errorMessage;
  final Color color;
  final bool externalLoading;

  @override
  State<AnimatedLogoutButton> createState() => _AnimatedLogoutButtonState();
}

class _AnimatedLogoutButtonState extends State<AnimatedLogoutButton>
    with TickerProviderStateMixin {
  _LogoutPhase _phase = _LogoutPhase.idle;
  bool _pressed = false;
  bool _hovered = false;

  late final AnimationController _shineController;
  late final AnimationController _successController;
  late final AnimationController _errorController;
  bool? _reduceMotion;

  @override
  void initState() {
    super.initState();
    _shineController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    );

    _successController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 900),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            widget.onSuccess?.call();
          }
        });

    _errorController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1800),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _phase = _LogoutPhase.idle);
            _syncShine();
          }
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncShine();
  }

  void _syncShine() {
    final shouldShine =
        !(_reduceMotion ?? false) &&
        _phase == _LogoutPhase.idle &&
        !widget.externalLoading;
    if (shouldShine) {
      if (!_shineController.isAnimating) {
        _shineController.repeat();
      }
    } else {
      if (_shineController.isAnimating) {
        _shineController.stop();
        _shineController.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _shineController.dispose();
    _successController.dispose();
    _errorController.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    if (_phase != _LogoutPhase.idle || widget.externalLoading) return;

    HapticFeedback.lightImpact();
    setState(() => _pressed = false);

    final confirmed = await showConfirmDialog(
      context: context,
      title: widget.confirmTitle,
      message: widget.confirmMessage,
      confirmLabel: widget.label,
      confirmColor: widget.color,
    );
    if (!confirmed || !mounted) return;

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    setState(() => _phase = _LogoutPhase.loading);
    _syncShine();
    widget.onLoadingChanged?.call(true);

    bool ok = false;
    try {
      ok = await widget.onLogout();
    } catch (_) {
      ok = false;
    }

    if (!mounted) return;

    if (ok) {
      HapticFeedback.mediumImpact();
      setState(() => _phase = _LogoutPhase.success);
      AppSnackBar.showSuccess(context, widget.successMessage);
      _successController.duration = disableAnimations
          ? const Duration(milliseconds: 50)
          : const Duration(milliseconds: 900);
      _successController.forward(from: 0);
    } else {
      HapticFeedback.heavyImpact();
      setState(() => _phase = _LogoutPhase.error);
      AppSnackBar.showError(context, widget.errorMessage);
      widget.onLoadingChanged?.call(false);
      _errorController.duration = disableAnimations
          ? const Duration(milliseconds: 120)
          : const Duration(milliseconds: 1800);
      _errorController.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final showSpinner =
        _phase == _LogoutPhase.loading ||
        (_phase == _LogoutPhase.idle && widget.externalLoading);
    final isCircle =
        showSpinner ||
        _phase == _LogoutPhase.success ||
        _phase == _LogoutPhase.error;
    final enabled = _phase == _LogoutPhase.idle && !widget.externalLoading;

    final Color bgColor = switch (_phase) {
      _LogoutPhase.loading => AuthConstants.darkLoadingNavy,
      _LogoutPhase.success => AuthConstants.successGreen,
      _LogoutPhase.error => AuthConstants.errorRed,
      _LogoutPhase.idle =>
        showSpinner
            ? AuthConstants.darkLoadingNavy
            : (_hovered && enabled
                  ? Color.lerp(widget.color, Colors.black, 0.08)!
                  : widget.color),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        final targetWidth = isCircle ? 54.0 : maxWidth;
        final targetRadius = isCircle ? 27.0 : 16.0;

        return Center(
          child: IgnorePointer(
            ignoring: !enabled,
            child: AnimatedBuilder(
              animation: _errorController,
              builder: (context, child) {
                double shakeX = 0;
                if (_phase == _LogoutPhase.error && !disableAnimations) {
                  // Damped sine wave (10 px max) during the first ~550 ms.
                  final p = (_errorController.value / 0.32).clamp(0.0, 1.0);
                  shakeX = math.sin(p * math.pi * 6) * 10 * (1 - p);
                }
                return Transform.translate(
                  offset: Offset(shakeX, 0),
                  child: child,
                );
              },
              child: MouseRegion(
                cursor: enabled
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: AnimatedScale(
                  scale: (_pressed && enabled && !disableAnimations)
                      ? 0.96
                      : 1.0,
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 120),
                  child: AnimatedContainer(
                    width: targetWidth,
                    height: 54,
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 450),
                    curve: Curves.easeOutBack,
                    child: Material(
                      color: bgColor,
                      elevation: enabled ? (_hovered ? 6 : 2) : 0,
                      shadowColor: widget.color.withValues(alpha: 0.35),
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
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (enabled && !disableAnimations)
                              _ShineOverlay(
                                animation: _shineController,
                                width: maxWidth,
                              ),
                            Center(
                              child: _buildContent(
                                showSpinner,
                                disableAnimations,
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

    if (_phase == _LogoutPhase.success) {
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

    if (_phase == _LogoutPhase.error) {
      return const Icon(Icons.close_rounded, color: Colors.white, size: 26);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.logout, color: Colors.white, size: 20),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
        ),
      ],
    );
  }
}

/// Soft diagonal white shine sweeping across the idle button every 3.4 s.
class _ShineOverlay extends StatelessWidget {
  const _ShineOverlay({required this.animation, required this.width});

  final Animation<double> animation;
  final double width;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          // Sweep during the first 35% of the cycle, pause for the rest.
          final p = (animation.value / 0.35).clamp(0.0, 1.0);
          if (p <= 0 || p >= 1) return const SizedBox.shrink();
          final x = -120.0 + p * (width + 240.0);
          return Transform.translate(
            offset: Offset(x, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Transform.rotate(
                angle: 0.35,
                child: Container(
                  width: 72,
                  height: 110,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0),
                        Colors.white.withValues(alpha: 0.22),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
