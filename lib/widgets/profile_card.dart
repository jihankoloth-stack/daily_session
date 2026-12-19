import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/core/theme/app_theme.dart';

/// Menu row card with press scale, desktop hover lift, icon pop, and chevron slide.
class ProfileCard extends StatefulWidget {
  final String name;
  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;

  const ProfileCard({
    super.key,
    required this.name,
    required this.icon,
    required this.onTap,
    this.enabled = true,
  });

  @override
  State<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<ProfileCard> {
  bool _hovered = false;
  bool _pressed = false;

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final active = widget.enabled;
    final highlighted = active && (_hovered || _pressed);
    final liftY = (active && _hovered && !disableAnimations) ? -2.0 : 0.0;
    final cardScale = (active && _pressed && !disableAnimations) ? 0.97 : 1.0;

    return MouseRegion(
      cursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => _setHovered(true),
      onExit: (_) {
        _setHovered(false);
        _setPressed(false);
      },
      child: AnimatedContainer(
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, liftY, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: (active && _hovered)
              ? [
                  BoxShadow(
                    color: AuthConstants.primaryBlue.withValues(alpha: 0.14),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : const [],
        ),
        child: AnimatedScale(
          scale: cardScale,
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: Listener(
              onPointerDown: active ? (_) => _setPressed(true) : null,
              onPointerUp: active ? (_) => _setPressed(false) : null,
              onPointerCancel: active ? (_) => _setPressed(false) : null,
              child: ListTile(
                onTap: active
                    ? () {
                        HapticFeedback.lightImpact();
                        widget.onTap();
                      }
                    : null,
                title: Text(
                  widget.name,
                  style: const TextStyle(
                    color: AppTheme.deepNavy,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                leading: AnimatedScale(
                  scale: (highlighted && !disableAnimations) ? 1.12 : 1.0,
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: AnimatedRotation(
                    turns: (highlighted && !disableAnimations) ? -0.03 : 0.0,
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: CircleAvatar(
                      backgroundColor: AppTheme.cardSoftBlue,
                      foregroundColor: AppTheme.primaryColor,
                      child: Icon(widget.icon, size: 20),
                    ),
                  ),
                ),
                trailing: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(
                    (highlighted && !disableAnimations) ? 5.0 : 0.0,
                    0,
                    0,
                  ),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: highlighted
                        ? AuthConstants.primaryBlue
                        : AppTheme.mutedText,
                    size: 22,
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
