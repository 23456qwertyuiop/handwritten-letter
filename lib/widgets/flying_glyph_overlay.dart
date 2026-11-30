import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/widgets/lined_paper_painter.dart';

/// Immutable flight specification for a single glyph moving from pad to paper.
class FlyingGlyphSpec {
  const FlyingGlyphSpec({
    required this.entry,
    required this.sourceRect,
    required this.targetRect,
    required this.inkColor,
    required this.startStrokeWidth,
    required this.endStrokeWidth,
  });

  final LetterEntry entry;
  final Rect sourceRect;
  final Rect targetRect;
  final Color inkColor;
  final double startStrokeWidth;
  final double endStrokeWidth;
}

/// Overlay widget that flies a handwritten character from the lower pad
/// directly into its aligned slot on the upper lined paper.
class FlyingGlyphOverlay extends StatefulWidget {
  const FlyingGlyphOverlay({
    super.key,
    required this.spec,
    required this.onComplete,
    this.duration = const Duration(milliseconds: 380),
  });

  final FlyingGlyphSpec spec;
  final VoidCallback onComplete;
  final Duration duration;

  @override
  State<FlyingGlyphOverlay> createState() => _FlyingGlyphOverlayState();
}

class _FlyingGlyphOverlayState extends State<FlyingGlyphOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _curved = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _controller.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete();
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _curved,
        builder: (BuildContext context, Widget? _) {
          final double t = _curved.value;
          final Rect lerped =
              Rect.lerp(widget.spec.sourceRect, widget.spec.targetRect, t)!;
          // Gentle arc lift so the flying glyph feels light and physical.
          final double arcDy = -math.sin(t * math.pi) * 18.0;
          final Rect currentRect = lerped.shift(Offset(0, arcDy));
          final double strokeWidth =
              widget.spec.startStrokeWidth +
              (widget.spec.endStrokeWidth - widget.spec.startStrokeWidth) * t;

          return CustomPaint(
            size: Size.infinite,
            painter: _FlyingGlyphPainter(
              strokes: widget.spec.entry.strokes,
              rect: currentRect,
              inkColor: widget.spec.inkColor,
              strokeWidth: strokeWidth,
            ),
          );
        },
      ),
    );
  }
}

class _FlyingGlyphPainter extends CustomPainter {
  const _FlyingGlyphPainter({
    required this.strokes,
    required this.rect,
    required this.inkColor,
    required this.strokeWidth,
  });

  final List<GlyphStroke> strokes;
  final Rect rect;
  final Color inkColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = inkColor
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    for (final GlyphStroke stroke in strokes) {
      LinedPaperPainter.drawNormalizedStroke(canvas, stroke.points, rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FlyingGlyphPainter oldDelegate) =>
      oldDelegate.rect != rect ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.inkColor != inkColor;
}
