import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Soft 3D surface with layered ambient + contact shadows and a crisp top edge.
/// Paints shadows on an outer DecoratedBox and surface color on Material so
/// ListTile/InkWell ripples remain crisp without extra GPU blurs.
class Soft3DSurface extends StatelessWidget {
  const Soft3DSurface({
    super.key,
    required this.child,
    this.color = AppTheme.surface,
    this.borderRadius = 22,
    this.padding,
    this.onTap,
  });

  final Widget child;
  final Color color;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final content = padding != null
        ? Padding(padding: padding!, child: child)
        : child;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF3D3326).withValues(alpha: 0.09),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: const Color(0xFF3D3326).withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: color,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.88),
            width: 1.2,
          ),
        ),
        child: onTap != null
            ? InkWell(borderRadius: radius, onTap: onTap, child: content)
            : content,
      ),
    );
  }
}

/// Interactive 3D perspective-tilting card driven by raw [Listener] pointer
/// events so it never competes with ListView scrolling or Dismissible swipes.
class Tilting3DCard extends StatefulWidget {
  const Tilting3DCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = 22,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double borderRadius;

  @override
  State<Tilting3DCard> createState() => _Tilting3DCardState();
}

class _Tilting3DCardState extends State<Tilting3DCard> {
  double _rotateX = 0;
  double _rotateY = 0;
  double _scale = 1.0;

  void _updateTilt(Offset localPosition) {
    final renderBox = context.findRenderObject() as RenderBox?;
    final size = renderBox?.size ?? const Size(320, 120);
    if (size.width <= 0 || size.height <= 0) return;

    final dx = ((localPosition.dx / size.width) - 0.5) * 2;
    final dy = ((localPosition.dy / size.height) - 0.5) * 2;
    setState(() {
      _rotateY = dx.clamp(-1.0, 1.0) * 0.055;
      _rotateX = -dy.clamp(-1.0, 1.0) * 0.055;
      _scale = 0.985;
    });
  }

  void _resetTilt() {
    if (_rotateX == 0 && _rotateY == 0 && _scale == 1.0) return;
    setState(() {
      _rotateX = 0;
      _rotateY = 0;
      _scale = 1.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) => _updateTilt(event.localPosition),
      onPointerMove: (event) => _updateTilt(event.localPosition),
      onPointerUp: (_) => _resetTilt(),
      onPointerCancel: (_) => _resetTilt(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        transformAlignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateX(_rotateX)
          ..rotateY(_rotateY)
          ..scaleByDouble(_scale, _scale, 1.0, 1.0),
        child: Soft3DSurface(
          borderRadius: widget.borderRadius,
          onTap: widget.onTap,
          child: widget.child,
        ),
      ),
    );
  }
}
