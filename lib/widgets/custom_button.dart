import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/theme/app_theme.dart';

/// Shared primary button with press scale, hover lift, and morphing dark spinner.
class CustomButton extends StatefulWidget {
  final String buttontext;
  final VoidCallback? onPressed;
  final bool isLoading;
  final Color? backgroundColor;

  const CustomButton({
    super.key,
    required this.buttontext,
    required this.onPressed,
    this.isLoading = false,
    this.backgroundColor,
  });

  @override
  State<CustomButton> createState() => _CustomButtonState();
}

class _CustomButtonState extends State<CustomButton> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final enabled = !widget.isLoading && widget.onPressed != null;
    final baseColor = widget.backgroundColor ?? AppTheme.buttonColor;
    final bgColor = widget.isLoading
        ? AppTheme.darkLoadingNavy
        : (enabled
              ? (_hovered
                    ? Color.lerp(baseColor, Colors.black, 0.08)!
                    : baseColor)
              : baseColor.withValues(alpha: 0.45));

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        final targetWidth = widget.isLoading ? 52.0 : maxWidth;
        final targetRadius = widget.isLoading ? 26.0 : 16.0;

        return Center(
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
                scale: (_pressed && enabled && !disableAnimations) ? 0.96 : 1.0,
                duration: disableAnimations
                    ? Duration.zero
                    : AppTheme.pressDuration,
                child: AnimatedContainer(
                  width: targetWidth,
                  height: 52,
                  duration: disableAnimations
                      ? Duration.zero
                      : AppTheme.morphDuration,
                  curve: Curves.easeOutBack,
                  child: Material(
                    color: bgColor,
                    elevation: enabled ? (_hovered ? 6 : 2) : 0,
                    shadowColor: baseColor.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(targetRadius),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(targetRadius),
                      onTap: enabled
                          ? () {
                              HapticFeedback.lightImpact();
                              widget.onPressed!();
                            }
                          : null,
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
                        child: widget.isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Text(
                                widget.buttontext,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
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
}
