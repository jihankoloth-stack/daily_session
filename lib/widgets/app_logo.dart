import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/constants/auth_constants.dart';

/// Displays `assets/images/logo.png` when bundled, or a crisp blue "B" + chevron
/// fallback mark if the custom asset has not been added yet.
class AppLogo extends StatefulWidget {
  const AppLogo({super.key, this.size = 58, this.fit = BoxFit.contain});

  final double size;
  final BoxFit fit;

  @override
  State<AppLogo> createState() => _AppLogoState();
}

class _AppLogoState extends State<AppLogo> {
  static Future<bool>? _hasLogoAssetFuture;

  static Future<bool> _checkLogoAsset() {
    return _hasLogoAssetFuture ??= AssetManifest.loadFromAssetBundle(rootBundle)
        .then((manifest) => manifest.listAssets().contains(AuthConstants.logoAsset))
        .catchError((_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _checkLogoAsset(),
      builder: (context, snapshot) {
        if (snapshot.data == true) {
          return Image.asset(
            AuthConstants.logoAsset,
            width: widget.size,
            height: widget.size,
            fit: widget.fit,
          );
        }
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(painter: _BChevronLogoPainter()),
        );
      },
    );
  }
}

class _BChevronLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AuthConstants.primaryBlue, AuthConstants.brandNavy],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.fill;

    // Outer stylized "B" body silhouette
    final body = Path()
      ..moveTo(w * 0.14, h * 0.08)
      ..lineTo(w * 0.56, h * 0.08)
      ..cubicTo(w * 0.80, h * 0.08, w * 0.86, h * 0.28, w * 0.78, h * 0.41)
      ..cubicTo(w * 0.74, h * 0.47, w * 0.69, h * 0.49, w * 0.69, h * 0.50)
      ..cubicTo(w * 0.73, h * 0.52, w * 0.88, h * 0.58, w * 0.86, h * 0.74)
      ..cubicTo(w * 0.84, h * 0.89, w * 0.72, h * 0.92, w * 0.54, h * 0.92)
      ..lineTo(w * 0.14, h * 0.92)
      ..quadraticBezierTo(w * 0.08, h * 0.92, w * 0.08, h * 0.85)
      ..lineTo(w * 0.08, h * 0.15)
      ..quadraticBezierTo(w * 0.08, h * 0.08, w * 0.14, h * 0.08)
      ..close();

    canvas.drawPath(body, bPaint);

    // Inner white chevron arrow pointing right inside the B shape
    final chevronPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final chevron = Path()
      ..moveTo(w * 0.34, h * 0.31)
      ..lineTo(w * 0.55, h * 0.50)
      ..lineTo(w * 0.34, h * 0.69);

    canvas.drawPath(chevron, chevronPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
