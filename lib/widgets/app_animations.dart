import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/theme/app_theme.dart';

/// Fade + slide up (24 px) with 70 ms stagger for the first 8 items.
class StaggerIn extends StatefulWidget {
  const StaggerIn({
    super.key,
    required this.index,
    required this.child,
    this.duration = AppTheme.entryItemDuration,
    this.offsetY = 24,
  });

  final int index;
  final Widget child;
  final Duration duration;
  final double offsetY;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final skip =
        MediaQuery.disableAnimationsOf(context) || widget.index >= 8;
    if (skip) return;

    final delayMs = widget.index * AppTheme.staggerDelay.inMilliseconds;
    final totalMs = delayMs + widget.duration.inMilliseconds;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    )..forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = RepaintBoundary(child: widget.child);
    final controller = _controller;
    if (controller == null || MediaQuery.disableAnimationsOf(context)) {
      return content;
    }

    final delayMs = widget.index * AppTheme.staggerDelay.inMilliseconds;
    final totalMs = controller.duration!.inMilliseconds;
    final start = (delayMs / totalMs).clamp(0.0, 0.9);
    final curve = CurvedAnimation(
      parent: controller,
      curve: Interval(start, 1.0, curve: Curves.easeOutCubic),
    );

    return AnimatedBuilder(
      animation: curve,
      child: content,
      builder: (context, child) {
        final v = curve.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, (1 - v) * widget.offsetY),
            child: child,
          ),
        );
      },
    );
  }
}

/// Interactive card: borderRadius 20, border #DBE6FB, dynamic idle/hover/press elevation.
class PressableCard extends StatefulWidget {
  const PressableCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = 20,
    this.color,
    this.borderColor,
    this.padding,
    this.margin,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double borderRadius;
  final Color? color;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final bool enabled;

  @override
  State<PressableCard> createState() => _PressableCardState();
}

class _PressableCardState extends State<PressableCard> {
  bool _hovered = false;
  bool _pressed = false;

  void _setHovered(bool v) {
    if (_hovered != v) setState(() => _hovered = v);
  }

  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor =
        widget.color ?? (isDark ? AppTheme.darkSurface : AppTheme.cardColor);
    final borderCol =
        widget.borderColor ?? (isDark ? AppTheme.darkBorder : AppTheme.outline);
    final interactive = widget.enabled && widget.onTap != null;
    final liftY = (interactive && _hovered && !disableAnimations) ? -2.0 : 0.0;
    final scale = (interactive && _pressed && !disableAnimations) ? 0.97 : 1.0;

    final radius = BorderRadius.circular(widget.borderRadius);

    return Padding(
      padding: widget.margin ?? EdgeInsets.zero,
      child: MouseRegion(
        cursor: interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => _setHovered(true),
        onExit: (_) {
          _setHovered(false);
          _setPressed(false);
        },
        child: AnimatedScale(
          scale: scale,
          duration: disableAnimations ? Duration.zero : AppTheme.pressDuration,
          child: AnimatedContainer(
            duration: disableAnimations ? Duration.zero : AppTheme.hoverDuration,
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, liftY, 0),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: borderCol),
              // Light blue shadow across both Light and Dark themes.
              boxShadow: [
                BoxShadow(
                  color: _pressed
                      ? const Color(0x521D4ED8)
                      : _hovered
                          ? const Color(0x383B82F6)
                          : (isDark
                                ? const Color(0x2E3B82F6)
                                : const Color(0x211D4ED8)),
                  blurRadius: _pressed ? 24 : (_hovered ? 18 : 12),
                  spreadRadius: _pressed ? 1 : 0,
                  offset: Offset(0, _pressed ? 8 : 5),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Material(
                color: surfaceColor,
                child: InkWell(
                  onTap: interactive
                      ? () {
                          HapticFeedback.selectionClick();
                          widget.onTap!();
                        }
                      : null,
                  onHighlightChanged: interactive ? _setPressed : null,
                  onHover: interactive ? _setHovered : null,
                  child: widget.padding == null
                      ? widget.child
                      : Padding(padding: widget.padding!, child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Activities progress chip whose green fill animates smoothly from 0 to done/total.
class ProgressChip extends StatelessWidget {
  const ProgressChip({
    super.key,
    required this.done,
    required this.total,
  });

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final fraction = total == 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: disableAnimations ? fraction : 0.0, end: fraction),
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0x2612B886))),
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: v,
                  child: const ColoredBox(
                    color: Color(0x6612B886),
                    child: SizedBox.expand(),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Text(
                '$done/$total activities',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xFF0B6B52),
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Animated integer counter using tabular figures so digits never jump.
class CountUpText extends StatelessWidget {
  const CountUpText({
    super.key,
    required this.value,
    this.style,
    this.duration = AppTheme.countUpDuration,
    this.prefix = '',
    this.suffix = '',
  });

  final int value;
  final TextStyle? style;
  final Duration duration;
  final String prefix;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = (style ?? Theme.of(context).textTheme.headlineMedium)
        ?.copyWith(fontFeatures: AppTheme.tabularFigures);

    if (MediaQuery.disableAnimationsOf(context)) {
      return Text('$prefix$value$suffix', style: effectiveStyle);
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) => Text(
        '$prefix${animated.round()}$suffix',
        style: effectiveStyle,
      ),
    );
  }
}

/// Shimmer placeholder built with a moving LinearGradient (no package).
class ShimmerBox extends StatefulWidget {
  const ShimmerBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 14,
  });

  final double width;
  final double height;
  final double borderRadius;

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.borderRadius);
    if (MediaQuery.disableAnimationsOf(context)) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: const Color(0xFFE1EAF9),
          borderRadius: radius,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final shift = _controller.value * 2 - 1;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment(-1.2 + shift * 1.4, -0.2),
              end: Alignment(0.2 + shift * 1.4, 0.2),
              colors: const [
                Color(0xFFE2EBF8),
                Color(0xFFF3F7FF),
                Color(0xFFE2EBF8),
              ],
            ),
          ),
        );
      },
    );
  }
}

enum _ActionPhase { idle, loading, success, error }

/// Morphing action button (Save, Create group, Assign session, Login):
/// idle pill -> #0B1440 circle spinner -> green check or red X shake.
class AnimatedActionButton extends StatefulWidget {
  const AnimatedActionButton({
    super.key,
    required this.label,
    required this.color,
    required this.onPressed,
    this.onSuccess,
    this.onError,
    this.onLoadingChanged,
    this.icon,
    this.externalLoading = false,
  });

  final String label;
  final Color color;
  final Future<bool> Function()? onPressed;
  final VoidCallback? onSuccess;
  final VoidCallback? onError;
  final ValueChanged<bool>? onLoadingChanged;
  final IconData? icon;
  final bool externalLoading;

  @override
  State<AnimatedActionButton> createState() => _AnimatedActionButtonState();
}

class _AnimatedActionButtonState extends State<AnimatedActionButton>
    with TickerProviderStateMixin {
  _ActionPhase _phase = _ActionPhase.idle;
  bool _pressed = false;
  bool _hovered = false;

  late final AnimationController _successController;
  late final AnimationController _errorController;

  @override
  void initState() {
    super.initState();
    _successController =
        AnimationController(vsync: this, duration: AppTheme.successDuration)
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed && mounted) {
              widget.onSuccess?.call();
              setState(() => _phase = _ActionPhase.idle);
            }
          });

    _errorController =
        AnimationController(vsync: this, duration: AppTheme.errorDuration)
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed && mounted) {
              setState(() => _phase = _ActionPhase.idle);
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
    if (_phase != _ActionPhase.idle ||
        widget.externalLoading ||
        widget.onPressed == null) {
      return;
    }

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    HapticFeedback.lightImpact();
    setState(() {
      _pressed = false;
      _phase = _ActionPhase.loading;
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
      setState(() => _phase = _ActionPhase.success);
      _successController.duration = disableAnimations
          ? const Duration(milliseconds: 50)
          : AppTheme.successDuration;
      _successController.forward(from: 0);
    } else {
      HapticFeedback.heavyImpact();
      widget.onLoadingChanged?.call(false);
      setState(() => _phase = _ActionPhase.error);
      widget.onError?.call();
      _errorController.duration = disableAnimations
          ? const Duration(milliseconds: 120)
          : AppTheme.errorDuration;
      _errorController.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final showSpinner =
        _phase == _ActionPhase.loading ||
        (_phase == _ActionPhase.idle && widget.externalLoading);
    final isCircle =
        showSpinner ||
        _phase == _ActionPhase.success ||
        _phase == _ActionPhase.error;
    final enabled =
        _phase == _ActionPhase.idle &&
        !widget.externalLoading &&
        widget.onPressed != null;

    final Color bgColor = switch (_phase) {
      _ActionPhase.loading => AppTheme.darkLoadingNavy,
      _ActionPhase.success => AppTheme.successGreen,
      _ActionPhase.error => AppTheme.errorRed,
      _ActionPhase.idle =>
        showSpinner
            ? AppTheme.darkLoadingNavy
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
        final targetWidth = isCircle ? 56.0 : maxWidth;
        final targetRadius = isCircle ? 28.0 : 18.0;

        return Center(
          child: IgnorePointer(
            ignoring: !enabled,
            child: AnimatedBuilder(
              animation: _errorController,
              builder: (context, child) {
                double shakeX = 0;
                if (_phase == _ActionPhase.error && !disableAnimations) {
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
                child: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : AppTheme.hoverDuration,
                  transform: Matrix4.translationValues(
                    0,
                    (_hovered && enabled && !disableAnimations) ? -2.0 : 0.0,
                    0,
                  ),
                  child: AnimatedScale(
                    scale: (_pressed && enabled && !disableAnimations)
                        ? 0.96
                        : 1.0,
                    duration: disableAnimations
                        ? Duration.zero
                        : AppTheme.pressDuration,
                    child: AnimatedContainer(
                      width: targetWidth,
                      height: 56,
                      duration: disableAnimations
                          ? Duration.zero
                          : AppTheme.morphDuration,
                      curve: Curves.easeOutBack,
                      child: Material(
                        color: bgColor,
                        elevation: enabled ? (_hovered ? 8 : 3) : 0,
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
                          child: Center(
                            child: _buildContent(
                              showSpinner,
                              disableAnimations,
                            ),
                          ),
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

    if (_phase == _ActionPhase.success) {
      final icon = const Icon(
        Icons.check_rounded,
        color: Colors.white,
        size: 28,
      );
      if (disableAnimations) return icon;
      return AnimatedBuilder(
        animation: _successController,
        child: icon,
        builder: (context, child) {
          final pop = Curves.elasticOut.transform(
            (_successController.value / 0.45).clamp(0.0, 1.0),
          );
          return Transform.scale(scale: pop, child: child);
        },
      );
    }

    if (_phase == _ActionPhase.error) {
      return const Icon(Icons.close_rounded, color: Colors.white, size: 26);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, color: Colors.white, size: 20),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Bottom navigation bar using Material 3 NavigationDestination with sliding pill and icon bounce.
class AnimatedNavBar extends StatelessWidget {
  const AnimatedNavBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
  });

  final int selectedIndex;
  final List<(IconData icon, IconData selectedIcon, String label)> destinations;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderCol = isDark ? AppTheme.darkBorder : AppTheme.outline;
    final activeColor = isDark ? const Color(0xFF93C5FD) : AppTheme.deepNavy;
    final pillColor = isDark
        ? const Color(0x383B82F6)
        : AppTheme.cardLightBlue.withValues(alpha: 0.7);
    final count = destinations.length;
    final alignX = count <= 1 ? 0.0 : -1.0 + (2.0 * selectedIndex / (count - 1));

    return DecoratedBox(
      decoration: BoxDecoration(
        color: barBg,
        border: Border(top: BorderSide(color: borderCol)),
        boxShadow: [
          BoxShadow(
            color: isDark ? const Color(0x333B82F6) : const Color(0x241D4ED8),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          NavigationBar(
            backgroundColor: Colors.transparent,
            indicatorColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            height: 70,
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) {
              HapticFeedback.lightImpact();
              onSelected(index);
            },
            destinations: [
              for (final (index, item) in destinations.indexed)
                NavigationDestination(
                  icon: Icon(item.$1),
                  selectedIcon: TweenAnimationBuilder<double>(
                    key: ValueKey('nav-icon-$index-$selectedIndex'),
                    tween: Tween(
                      begin: disableAnimations ? 1.0 : 0.7,
                      end: 1.0,
                    ),
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 300),
                    curve: Curves.easeOutBack,
                    builder: (context, scale, child) =>
                        Transform.scale(scale: scale, child: child),
                    child: Icon(item.$2, color: activeColor),
                  ),
                  label: item.$3,
                ),
            ],
          ),
          // Sliding selected pill aligned behind the active icon.
          IgnorePointer(
            child: SizedBox(
              height: 70,
              child: SafeArea(
                top: false,
                child: AnimatedAlign(
                  duration: disableAnimations
                      ? Duration.zero
                      : AppTheme.navPillDuration,
                  curve: Curves.easeOutBack,
                  alignment: Alignment(alignX, -0.45),
                  child: FractionallySizedBox(
                    widthFactor: 1 / count,
                    child: Center(
                      child: Container(
                        width: 64,
                        height: 32,
                        decoration: BoxDecoration(
                          color: pillColor,
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Extended FAB that slides in on entry, shrinks/expands, and hides on scroll down.
class AnimatedFab extends StatelessWidget {
  const AnimatedFab({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.visible = true,
    this.extended = true,
    this.backgroundColor = AppTheme.navyBlue,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool visible;
  final bool extended;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : AppTheme.fabDuration;

    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        duration: duration,
        curve: Curves.easeOutBack,
        offset: visible ? Offset.zero : const Offset(0, 1.8),
        child: AnimatedOpacity(
          duration: duration,
          opacity: visible ? 1.0 : 0.0,
          child: FloatingActionButton.extended(
            onPressed: () {
              HapticFeedback.lightImpact();
              onPressed();
            },
            backgroundColor: backgroundColor,
            foregroundColor: Colors.white,
            isExtended: extended,
            icon: Icon(icon),
            label: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

/// Empty state that fades and scales in with a soft floating icon.
class AnimatedEmptyState extends StatefulWidget {
  const AnimatedEmptyState({super.key, required this.child});

  final Widget child;

  @override
  State<AnimatedEmptyState> createState() => _AnimatedEmptyStateState();
}

class _AnimatedEmptyStateState extends State<AnimatedEmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatController;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _floatController.value = 1;
    } else if (_floatController.status == AnimationStatus.dismissed) {
      _floatController.forward();
    }
  }

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.scale(scale: 0.92 + 0.08 * value, child: child),
      ),
      child: AnimatedBuilder(
        animation: _floatController,
        child: widget.child,
        builder: (context, child) {
          final dy = -5.0 * math.sin(_floatController.value * math.pi * 2);
          return Transform.translate(offset: Offset(0, dy), child: child);
        },
      ),
    );
  }
}

/// Bell icon button that wobbles (600 ms) on tap with an elastic badge.
class AnimatedBellButton extends StatefulWidget {
  const AnimatedBellButton({
    super.key,
    required this.onPressed,
    this.badgeCount = 0,
    this.tooltip = 'Notifications',
  });

  final VoidCallback onPressed;
  final int badgeCount;
  final String tooltip;

  @override
  State<AnimatedBellButton> createState() => _AnimatedBellButtonState();
}

class _AnimatedBellButtonState extends State<AnimatedBellButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wobbleController;

  @override
  void initState() {
    super.initState();
    _wobbleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
  }

  @override
  void dispose() {
    _wobbleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return IconButton(
      tooltip: widget.tooltip,
      onPressed: () {
        HapticFeedback.lightImpact();
        if (!disableAnimations) {
          _wobbleController.forward(from: 0);
        }
        widget.onPressed();
      },
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedBuilder(
            animation: _wobbleController,
            builder: (context, child) {
              final t = _wobbleController.value;
              final angle = t == 0
                  ? 0.0
                  : math.sin(t * math.pi * 6) * 0.22 * (1 - t);
              return Transform.rotate(angle: angle, child: child);
            },
            child: const Icon(Icons.notifications_outlined),
          ),
          if (widget.badgeCount > 0)
            Positioned(
              right: -4,
              top: -4,
              child: TweenAnimationBuilder<double>(
                key: ValueKey('badge-${widget.badgeCount}'),
                tween: Tween(begin: disableAnimations ? 1.0 : 0.0, end: 1.0),
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 500),
                curve: Curves.elasticOut,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppTheme.errorRed,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    widget.badgeCount > 9 ? '9+' : '${widget.badgeCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Profile icon button that pulses (scale + rotate) on tap.
class AnimatedProfileIconButton extends StatefulWidget {
  const AnimatedProfileIconButton({
    super.key,
    required this.onPressed,
    this.icon = Icons.person_outline_rounded,
    this.tooltip = 'Profile',
  });

  final VoidCallback onPressed;
  final IconData icon;
  final String tooltip;

  @override
  State<AnimatedProfileIconButton> createState() =>
      _AnimatedProfileIconButtonState();
}

class _AnimatedProfileIconButtonState extends State<AnimatedProfileIconButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return IconButton(
      tooltip: widget.tooltip,
      onPressed: () {
        HapticFeedback.lightImpact();
        if (!disableAnimations) {
          _pulseController.forward(from: 0);
        }
        widget.onPressed();
      },
      icon: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, child) {
          final t = _pulseController.value;
          final scale = 1.0 + math.sin(t * math.pi) * 0.18;
          final angle = math.sin(t * math.pi) * 0.18;
          return Transform.rotate(
            angle: angle,
            child: Transform.scale(scale: scale, child: child),
          );
        },
        child: Icon(widget.icon),
      ),
    );
  }
}
