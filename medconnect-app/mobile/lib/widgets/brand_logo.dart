import 'package:flutter/material.dart';

import '../theme.dart';

class MedConnectLogo extends StatelessWidget {
  const MedConnectLogo({
    super.key,
    this.size = 72,
    this.showWordmark = true,
    this.darkBackground = true,
  });

  final double size;
  final bool showWordmark;
  final bool darkBackground;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: BrandColors.black,
            borderRadius: BorderRadius.circular(size * 0.26),
            border: Border.all(
              color: BrandColors.lime.withOpacity(0.45),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: BrandColors.lime.withOpacity(0.18),
                blurRadius: size * 0.35,
                spreadRadius: 2,
              ),
            ],
          ),
          child: CustomPaint(
            painter: const _MedConnectMarkPainter(),
            size: Size.square(size),
          ),
        ),
        if (showWordmark) ...[
          const SizedBox(height: 16),
          Text.rich(
            TextSpan(
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
              children: [
                TextSpan(
                  text: 'Med',
                  style: TextStyle(
                    color: darkBackground ? Colors.white : BrandColors.black,
                  ),
                ),
                const TextSpan(
                  text: 'Connect',
                  style: TextStyle(color: BrandColors.lime),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'by Brandit Volensque',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.6,
              color: darkBackground ? Colors.white60 : BrandColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

class _MedConnectMarkPainter extends CustomPainter {
  const _MedConnectMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final crossThickness = w * 0.22;
    final crossLength = w * 0.62;
    final crossPaint = Paint()..color = BrandColors.lime;

    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(w / 2, h / 2),
            width: crossThickness,
            height: crossLength,
          ),
          Radius.circular(w * 0.06),
        ),
        crossPaint,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(w / 2, h / 2),
            width: crossLength,
            height: crossThickness,
          ),
          Radius.circular(w * 0.06),
        ),
        crossPaint,
      );

    final pulsePaint = Paint()
      ..color = BrandColors.orange
      ..strokeWidth = w * 0.065
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final pulse = Path()
      ..moveTo(w * 0.14, h * 0.52)
      ..lineTo(w * 0.34, h * 0.52)
      ..lineTo(w * 0.42, h * 0.36)
      ..lineTo(w * 0.52, h * 0.66)
      ..lineTo(w * 0.60, h * 0.44)
      ..lineTo(w * 0.66, h * 0.52)
      ..lineTo(w * 0.86, h * 0.52);
    canvas.drawPath(pulse, pulsePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
