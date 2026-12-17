import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/widgets/app_logo.dart';

/// Shared responsive shell for Login and Create Account screens.
///
/// Breakpoints (via [LayoutBuilder]):
/// - `>= 900`: Two-pane desktop row (left navy brand flex 5, right card flex 4)
/// - `600..899`: Narrower two-pane tablet row (brand flex 3, card flex 4)
/// - `< 600`: Single column with compact navy header and full-width light card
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
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            if (width >= AuthConstants.desktopBreakpoint) {
              return _TwoPaneAuthShell(
                width: width,
                brandFlex: 5,
                formFlex: 4,
                outerPadding: 22,
                paneGap: 22,
                panelRadius: 26,
                cardPadding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 28,
                ),
                child: child,
              );
            }
            if (width >= AuthConstants.tabletBreakpoint) {
              return _TwoPaneAuthShell(
                width: width,
                brandFlex: 3,
                formFlex: 4,
                outerPadding: 18,
                paneGap: 18,
                panelRadius: 24,
                cardPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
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
      ),
    );
  }
}

class _TwoPaneAuthShell extends StatelessWidget {
  const _TwoPaneAuthShell({
    required this.width,
    required this.brandFlex,
    required this.formFlex,
    required this.outerPadding,
    required this.paneGap,
    required this.panelRadius,
    required this.cardPadding,
    required this.child,
  });

  final double width;
  final int brandFlex;
  final int formFlex;
  final double outerPadding;
  final double paneGap;
  final double panelRadius;
  final EdgeInsets cardPadding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brandTitleSize = AuthLayout.scaledFont(width, min: 22, max: 32);

    return Padding(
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
                      const _HeroBrandLogoTile(
                        tileSize: 84,
                        logoSize: 58,
                        borderRadius: 22,
                      ),
                      const SizedBox(height: 22),
                      Text(
                        AppConstants.appName,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: brandTitleSize,
                          letterSpacing: -0.6,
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
            child: Center(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AuthConstants.cardMaxWidth,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AuthConstants.cardWhite,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AuthConstants.cardBorder),
                      boxShadow: [
                        BoxShadow(
                          color: AuthConstants.brandNavy.withValues(
                            alpha: 0.06,
                          ),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    padding: cardPadding,
                    child: child,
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
    final titleSize = AuthLayout.scaledFont(width, min: 19, max: 22);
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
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
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const _HeroBrandLogoTile(
                          tileSize: 56,
                          logoSize: 36,
                          borderRadius: 16,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          AppConstants.appName,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: titleSize,
                            letterSpacing: -0.4,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Container(
              decoration: BoxDecoration(
                color: AuthConstants.cardWhite,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AuthConstants.cardBorder),
                boxShadow: [
                  BoxShadow(
                    color: AuthConstants.brandNavy.withValues(alpha: 0.05),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
              child: child,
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

class _HeroBrandLogoTile extends StatelessWidget {
  const _HeroBrandLogoTile({
    required this.tileSize,
    required this.logoSize,
    required this.borderRadius,
  });

  final double tileSize;
  final double logoSize;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: AuthConstants.logoHeroTag,
      child: Container(
        width: tileSize,
        height: tileSize,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(borderRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Center(child: AppLogo(size: logoSize)),
      ),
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
    if (MediaQuery.of(context).disableAnimations) {
      return child;
    }

    final totalMs = controller.duration?.inMilliseconds ?? 800;
    final start = ((index * 80) / totalMs).clamp(0.0, 0.72);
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
