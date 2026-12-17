import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/auth_constants.dart';

/// Floating Material 3 snackbar styled for auth feedback messages.
class AppSnackBar {
  AppSnackBar._();

  static void showSuccess(BuildContext context, String message) {
    _show(
      context,
      message: message,
      icon: Icons.check_circle_rounded,
      iconColor: AuthConstants.successGreen,
    );
  }

  static void showError(BuildContext context, String message) {
    _show(
      context,
      message: message,
      icon: Icons.error_rounded,
      iconColor: AuthConstants.errorRed,
    );
  }

  static void showInfo(BuildContext context, String message) {
    _show(
      context,
      message: message,
      icon: Icons.info_rounded,
      iconColor: AuthConstants.primaryBlue,
    );
  }

  static void _show(
    BuildContext context, {
    required String message,
    required IconData icon,
    required Color iconColor,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AuthConstants.tabletBreakpoint;
    final disableAnimations = MediaQuery.of(context).disableAnimations;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AuthConstants.cardWhite,
          elevation: 6,
          width: isWide ? AuthConstants.desktopSnackBarWidth : null,
          margin: isWide ? null : const EdgeInsets.fromLTRB(16, 0, 16, 16),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AuthConstants.cardBorder),
          ),
          duration: const Duration(seconds: 3),
          content: _SlideUpSnackContent(
            animate: !disableAnimations,
            child: Row(
              children: [
                Icon(icon, color: iconColor, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(
                      color: AuthConstants.darkText,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
}

class _SlideUpSnackContent extends StatelessWidget {
  const _SlideUpSnackContent({required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, value, widgetChild) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 10),
          child: widgetChild,
        ),
      ),
      child: child,
    );
  }
}
