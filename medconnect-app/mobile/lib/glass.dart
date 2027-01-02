import 'dart:ui';
import 'package:flutter/material.dart';
import 'prefs.dart';
import 'theme.dart';

/// Soft brand colour behind the glass, so there is something to see through.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});
  final Widget child;

  Widget _glow(Color c) => Container(
        width: 340,
        height: 340,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
              colors: [c.withOpacity(0.28), c.withOpacity(0)]),
        ),
      );

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: BrandColors.surface,
        child: Stack(children: [
          Positioned(top: -90, right: -110, child: _glow(BrandColors.lime)),
          Positioned(
              bottom: 40, left: -140, child: _glow(BrandColors.orange)),
          Positioned.fill(child: child),
        ]),
      );
}

/// Real blur. Use it sparingly (bars, panels), never on every list item.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 28});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => !Prefs.glass.value
      ? Material(
          color: BrandColors.panel,
          borderRadius: BorderRadius.circular(radius),
          child: child)
      : ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: BrandColors.border, width: 1.2),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  BrandColors.panel.withOpacity(0.85),
                  BrandColors.panel.withOpacity(0.55),
                ],
              ),
            ),
            child: child,
          ),
        ),
      );
}

/// Fade and rise; later items arrive slightly after earlier ones.
class Entrance extends StatelessWidget {
  const Entrance(this.index, {super.key, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final step = index.clamp(0, 6);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 280 + step * 60),
      curve: Interval(step * 60 / (280 + step * 60), 1,
          curve: Curves.easeOutCubic),
      child: child,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
            offset: Offset(0, 18 * (1 - t)), child: child),
      ),
    );
  }
}

/// Every pushed page fades and slides in over its own background.
class GlassTransitions extends PageTransitionsBuilder {
  const GlassTransitions();

  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child) {
    final curved =
        CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(begin: const Offset(0.06, 0), end: Offset.zero)
            .animate(curved),
        child: GlassBackground(child: child),
      ),
    );
  }
}

IconData actionIcon(String label) {
  const icons = {
    'pay': Icons.payments_outlined,
    'book': Icons.event_available,
    'add': Icons.add,
    'new': Icons.add,
    'accept': Icons.check,
    'approve': Icons.check,
    'verify': Icons.verified_outlined,
    'reject': Icons.close,
    'revoke': Icons.block,
    'suspend': Icons.block,
    'place': Icons.shopping_bag_outlined,
    'request': Icons.two_wheeler,
    'dispatch': Icons.two_wheeler,
    'upload': Icons.upload_file,
    'view': Icons.image_outlined,
    'go online': Icons.wifi,
    'go offline': Icons.wifi_off,
    'send': Icons.send,
    'write': Icons.edit_note,
    'change': Icons.tune,
    'copy': Icons.copy,
  };
  final l = label.toLowerCase();
  for (final e in icons.entries) {
    if (l.startsWith(e.key)) return e.value;
  }
  return Icons.arrow_forward;
}
