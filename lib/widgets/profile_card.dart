import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/core/theme/app_theme.dart';

/// Menu row card with press scale, desktop hover lift, light blue shadow, and Dark/Light theme support.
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? AppTheme.darkBorder : AppTheme.outline,
          ),
          boxShadow: [
            BoxShadow(
              color: (active && _pressed)
                  ? const Color(0x521D4ED8)
                  : (active && _hovered)
                      ? const Color(0x383B82F6)
                      : (isDark
                            ? const Color(0x2E3B82F6)
                            : const Color(0x211D4ED8)),
              blurRadius: (active && _pressed)
                  ? 24
                  : ((active && _hovered) ? 18 : 12),
              spreadRadius: (active && _pressed) ? 1 : 0,
              offset: Offset(0, (active && _pressed) ? 8 : 5),
            ),
          ],
        ),
        child: AnimatedScale(
          scale: cardScale,
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Material(
              color: isDark ? AppTheme.darkSurface : AppTheme.cardColor,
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
                    style: TextStyle(
                      color: isDark
                          ? AppTheme.darkTextPrimary
                          : AppTheme.deepNavy,
                      fontWeight: FontWeight.w600,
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
                        backgroundColor: isDark
                            ? const Color(0x333B82F6)
                            : AppTheme.cardSoftBlue,
                        foregroundColor: isDark
                            ? const Color(0xFF93C5FD)
                            : AppTheme.primaryColor,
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
                          : (isDark
                                ? AppTheme.darkTextMuted
                                : AppTheme.mutedText),
                      size: 22,
                    ),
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
