import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/widgets/app_logo.dart';

/// Shared responsive shell for Login and Create Account screens.
///
/// Breakpoints (via [LayoutBuilder]):
/// - `>= 900`: Two-pane desktop row (left navy brand flex 5, right card flex 4)
/// - `600..899`: Narrower two-pane tablet row (brand flex 3, card flex 4)
/// - `< 600`: Single scrollable column with centered compact navy header and
///   responsive full-width form card below
class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.child,
    this.isSignup = false,
    this.onBackPressed,
  });

  final Widget child;
  final bool isSignup;
  final VoidCallback? onBackPressed;

  static double scaledFont(
    double width, {
    required double min,
    required double max,
  }) {
    final t = ((width - 360) / (1440 - 360)).clamp(0.0, 1.0);
    return min + (max - min) * t;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthConstants.pageBackground,
      resizeToAvoidBottomInset: true,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (width >= AuthConstants.desktopBreakpoint) {
            return _TwoPaneAuthShell(
              width: width,
              isSignup: isSignup,
              brandFlex: 5,
              formFlex: 4,
              outerPadding: 24,
              paneGap: 24,
              panelRadius: 26,
              cardPadding: const EdgeInsets.fromLTRB(28, 28, 28, 22),
              child: child,
            );
          }
          if (width >= AuthConstants.tabletBreakpoint) {
            return _TwoPaneAuthShell(
              width: width,
              isSignup: isSignup,
              brandFlex: 3,
              formFlex: 4,
              outerPadding: 18,
              paneGap: 18,
              panelRadius: 24,
              cardPadding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
              child: child,
            );
          }
          return _MobileAuthShell(
            width: width,
            isSignup: isSignup,
            onBackPressed: onBackPressed,
            child: child,
          );
        },
      ),
    );
  }
}

class _TwoPaneAuthShell extends StatelessWidget {
  const _TwoPaneAuthShell({
    required this.width,
    required this.isSignup,
    required this.brandFlex,
    required this.formFlex,
    required this.outerPadding,
    required this.paneGap,
    required this.panelRadius,
    required this.cardPadding,
    required this.child,
  });

  final double width;
  final bool isSignup;
  final int brandFlex;
  final int formFlex;
  final double outerPadding;
  final double paneGap;
  final double panelRadius;
  final EdgeInsets cardPadding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brandTitleSize = AuthLayout.scaledFont(width, min: 24, max: 32);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(outerPadding),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: brandFlex,
              child: _BrandPanel(
                borderRadius: BorderRadius.circular(panelRadius),
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 32,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AuthLogo(tile: 84, logo: 58),
                        const SizedBox(height: 24),
                        Text(
                          AppConstants.appName,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: brandTitleSize,
                            letterSpacing: -0.4,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(width: paneGap),
            Expanded(
              flex: formFlex,
              child: LayoutBuilder(
                builder: (context, paneConstraints) => SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (paneConstraints.maxHeight - 16).clamp(
                        0.0,
                        double.infinity,
                      ),
                    ),
                    child: Align(
                      alignment:
                          isSignup ? Alignment.topCenter : Alignment.center,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AuthConstants.cardMaxWidth,
                        ),
                        child: _FormCard(
                          bordered: true,
                          padding: cardPadding,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileAuthShell extends StatelessWidget {
  const _MobileAuthShell({
    required this.width,
    required this.isSignup,
    required this.child,
    this.onBackPressed,
  });

  final double width;
  final bool isSignup;
  final VoidCallback? onBackPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final titleSize = AuthLayout.scaledFont(width, min: 19, max: 21);
    final canPop = Navigator.canPop(context);

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BrandPanel(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(28),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, topInset + 18, 16, 22),
              child: SizedBox(
                width: double.infinity,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (isSignup && (canPop || onBackPressed != null))
                      Positioned(
                        left: 0,
                        top: 0,
                        child: SizedBox(
                          width: AuthConstants.minTouchTarget,
                          height: AuthConstants.minTouchTarget,
                          child: IconButton(
                            onPressed:
                                onBackPressed ?? () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                            ),
                            tooltip: 'Back to Login',
                          ),
                        ),
                      ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const AuthLogo(tile: 56, logo: 36),
                        const SizedBox(height: 12),
                        Text(
                          AppConstants.appName,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: titleSize,
                            letterSpacing: -0.3,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: _FormCard(
                bordered: true,
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.borderRadius, required this.child});

  final BorderRadius borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: DecoratedBox(
        decoration: const BoxDecoration(color: AuthConstants.brandNavy),
        child: Stack(
          children: [
            Positioned(
              top: -60,
              right: -50,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AuthConstants.primaryBlue.withValues(alpha: 0.22),
                ),
              ),
            ),
            Positioned(
              bottom: -70,
              left: -40,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class _FormCard extends StatelessWidget {
  const _FormCard({
    required this.child,
    required this.bordered,
    required this.padding,
  });

  final Widget child;
  final bool bordered;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AuthConstants.cardWhite,
        borderRadius: BorderRadius.circular(26),
        border: bordered ? Border.all(color: AuthConstants.cardBorder) : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x141B2559),
            blurRadius: 30,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Fade + slide-up entry item driven by a parent stagger [AnimationController].
class AuthStaggerItem extends StatelessWidget {
  const AuthStaggerItem({
    super.key,
    required this.controller,
    required this.index,
    required this.totalItems,
    required this.child,
  });

  final AnimationController controller;
  final int index;
  final int totalItems;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    final totalMs = controller.duration?.inMilliseconds ?? 800;
    final start = ((index * 70) / totalMs).clamp(0.0, 0.72);
    final end = (start + 0.38).clamp(start + 0.08, 1.0);
    final animation = CurvedAnimation(
      parent: controller,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );

    return AnimatedBuilder(
      animation: animation,
      builder: (context, itemChild) {
        final v = animation.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, (1 - v) * 18),
            child: itemChild,
          ),
        );
      },
      child: child,
    );
  }
}
