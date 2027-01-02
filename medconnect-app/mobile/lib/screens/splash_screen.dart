import 'package:flutter/material.dart';

import '../../theme.dart';

/// Change to Color(0xFF22D3EE) for the cyan glow in the reference video.
const splashAccent = BrandColors.limeBright;

/// Progress of [t] between [a] and [b], from 0 to 1.
double _part(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.next});

  final Widget next;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 4200));
  bool left = false;

  @override
  void initState() {
    super.initState();
    controller.forward().whenComplete(open);
  }

  void open() {
    if (!mounted || left) return;
    left = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 700),
      pageBuilder: (_, __, ___) => widget.next,
      transitionsBuilder: (_, a, __, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 1), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ));
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: BrandColors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open, // tap to skip
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              final t = controller.value;
              final logo = Curves.easeOutBack.transform(_part(t, 0.48, 0.7));
              final words = _part(t, 0.56, 0.74);
              // The glowing mark settles to white at the end
              final ink = Color.lerp(
                  splashAccent, BrandColors.card, _part(t, 0.76, 0.9))!;
              return Stack(children: [
                Positioned.fill(
                    child: DecoratedBox(
                        decoration: BoxDecoration(
                            gradient: RadialGradient(
                                radius: 0.5 + 0.4 * t,
                                colors: [
                      splashAccent.withOpacity(0.18 * t),
                      BrandColors.orange.withOpacity(0.05 * t),
                      Colors.transparent,
                    ])))),
                Positioned.fill(child: CustomPaint(painter: _Beat(t))),
                Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Transform.scale(
                      scale: logo,
                      child: CustomPaint(
                          size: const Size(130, 115), painter: _Heart(ink)),
                    ),
                    const SizedBox(height: 18),
                    Opacity(
                      opacity: words,
                      child: Transform.translate(
                        offset: Offset(0, 16 * (1 - words)),
                        child: const Text('MedConnect',
                            style: TextStyle(
                                color: BrandColors.card,
                                fontSize: 32,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ]),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 40,
                  child: Opacity(
                    opacity: words,
                    child: const Text('Pharmacy  •  Clinic  •  Delivery',
                        textAlign: TextAlign.center,
                        style:
                            TextStyle(color: Colors.white54, fontSize: 12)),
                  ),
                ),
              ]);
            },
          ),
        ),
      );
}

Paint _stroke(Color c, double width, [double blur = 0]) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;

/// The heartbeat line that draws across the screen, then flashes.
class _Beat extends CustomPainter {
  _Beat(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = 1 - _part(t, 0.46, 0.6);
    if (fade == 0) return;
    final w = size.width, y = size.height / 2;
    const points = [
      [0.0, 0.0], [0.2, 0.0], [0.25, -14.0], [0.3, 0.0], [0.38, 0.0],
      [0.44, -90.0], [0.5, 60.0], [0.56, 0.0], [0.64, -26.0], [0.69, 0.0],
      [0.76, -60.0], [0.81, 20.0], [0.85, 0.0], [1.0, 0.0],
    ];
    final path = Path()..moveTo(0, y);
    for (final p in points.skip(1)) {
      path.lineTo(w * p[0], y + p[1]);
    }
    final metric = path.computeMetrics().first;
    final length = metric.length * _part(t, 0.02, 0.44);
    final drawn = metric.extractPath(0, length);
    canvas.drawPath(
        drawn, _stroke(splashAccent.withOpacity(0.6 * fade), 10, 10));
    canvas.drawPath(drawn, _stroke(splashAccent.withOpacity(fade), 3));
    final head = metric.getTangentForOffset(length)!.position;
    final flash = _part(t, 0.42, 0.5);
    canvas.drawCircle(
        head,
        7 + 60 * flash,
        Paint()
          ..color = splashAccent.withOpacity(0.9 * fade)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 + 30 * flash));
  }

  @override
  bool shouldRepaint(_Beat old) => old.t != t;
}

class _Heart extends CustomPainter {
  _Heart(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final heart = Path()
      ..moveTo(w * 0.5, h * 0.95)
      ..cubicTo(w * -0.25, h * 0.45, w * 0.12, h * -0.18, w * 0.5, h * 0.24)
      ..cubicTo(w * 0.88, h * -0.18, w * 1.25, h * 0.45, w * 0.5, h * 0.95);
    final pulse = Path()
      ..moveTo(w * 0.05, h * 0.5)
      ..lineTo(w * 0.32, h * 0.5)
      ..lineTo(w * 0.42, h * 0.32)
      ..lineTo(w * 0.53, h * 0.7)
      ..lineTo(w * 0.63, h * 0.42)
      ..lineTo(w * 0.69, h * 0.5)
      ..lineTo(w * 0.95, h * 0.5);
    for (final p in [heart, pulse]) {
      canvas.drawPath(p, _stroke(color.withOpacity(0.5), 11, 9));
      canvas.drawPath(p, _stroke(color, 5));
    }
  }

  @override
  bool shouldRepaint(_Heart old) => old.color != color;
}
