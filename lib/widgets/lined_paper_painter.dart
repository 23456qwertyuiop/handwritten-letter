import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';

/// Shared renderer for flat lined paper and handwritten glyphs.
/// Used by the editor, home thumbnails, playback preview, and MP4 exporter.
class LinedPaperPainter extends CustomPainter {
  const LinedPaperPainter({
    required this.layout,
    required this.paperColor,
    required this.inkColor,
    required this.strokeWidth,
    this.hiddenEntryId,
    this.playbackUnitLimit,
    this.showCursor = false,
    this.cursorOpacity = 1.0,
    this.scrollOffsetY = 0.0,
  });

  final PaperLayoutResult layout;
  final Color paperColor;
  final Color inkColor;
  final double strokeWidth;

  /// Entry ID temporarily hidden while flying from the handwriting pad.
  final String? hiddenEntryId;

  /// When non-null, draws only the first [playbackUnitLimit] stroke segments
  /// (fractional part interpolates the active segment smoothly).
  final double? playbackUnitLimit;

  final bool showCursor;
  final double cursorOpacity;

  /// Vertical camera offset (used during offscreen video frame rendering).
  final double scrollOffsetY;

  @override
  void paint(Canvas canvas, Size size) {
    paintPaper(
      canvas: canvas,
      size: size,
      layout: layout,
      paperColor: paperColor,
      inkColor: inkColor,
      strokeWidth: strokeWidth,
      hiddenEntryId: hiddenEntryId,
      playbackUnitLimit: playbackUnitLimit,
      showCursor: showCursor,
      cursorOpacity: cursorOpacity,
      scrollOffsetY: scrollOffsetY,
    );
  }

  /// Static painting routine callable both from [CustomPainter] and offscreen
  /// [PictureRecorder] during MP4 export.
  static double? paintPaper({
    required Canvas canvas,
    required Size size,
    required PaperLayoutResult layout,
    required Color paperColor,
    required Color inkColor,
    required double strokeWidth,
    String? hiddenEntryId,
    double? playbackUnitLimit,
    bool showCursor = false,
    double cursorOpacity = 1.0,
    double scrollOffsetY = 0.0,
  }) {
    final PaperMetrics m = layout.metrics;

    // 1. Flat solid paper background (strictly no gradients).
    final Paint bgPaint = Paint()..color = paperColor;
    canvas.drawRect(Offset.zero & size, bgPaint);

    canvas.save();
    if (scrollOffsetY != 0.0) {
      canvas.translate(0, -scrollOffsetY);
    }

    // 2. Horizontal ruled lines across visible vertical span.
    final Paint linePaint = Paint()
      ..color = AppPalette.ruledLineColor(paperColor)
      ..strokeWidth = 1.0;

    final int totalVisibleLines = math.max(
      layout.lineCount,
      ((size.height + scrollOffsetY - m.paddingTop) / m.lineHeight).ceil() + 2,
    );

    for (int i = 1; i <= totalVisibleLines; i++) {
      final double y = m.paddingTop + i * m.lineHeight;
      if (y < scrollOffsetY - m.lineHeight ||
          y > scrollOffsetY + size.height + m.lineHeight) {
        continue;
      }
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    // 3. Subtle left margin vertical rule.
    final Paint marginPaint = Paint()
      ..color = AppPalette.marginLineColor(paperColor)
      ..strokeWidth = 1.0;
    final double marginX = math.max(8.0, m.paddingLeft * 0.68);
    canvas.drawLine(
      Offset(marginX, scrollOffsetY),
      Offset(marginX, scrollOffsetY + size.height),
      marginPaint,
    );

    // 4. Handwritten glyphs.
    final Paint inkPaint = Paint()
      ..color = inkColor
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    double? activePenY;
    double remainingUnits = playbackUnitLimit ?? double.infinity;

    for (final PlacedEntry placed in layout.placedEntries) {
      if (placed.entry.type != LetterEntryType.glyph) continue;
      if (placed.entry.id == hiddenEntryId) continue;

      if (playbackUnitLimit != null && remainingUnits <= 0) {
        break;
      }

      final Rect rect = placed.rect;
      final bool isVisible =
          rect.bottom >= scrollOffsetY - m.lineHeight &&
          rect.top <= scrollOffsetY + size.height + m.lineHeight;

      for (final GlyphStroke stroke in placed.entry.strokes) {
        final List<StrokePoint> pts = stroke.points;
        if (pts.isEmpty) continue;

        final int strokeUnits = math.max(1, pts.length - 1);
        if (playbackUnitLimit == null || remainingUnits >= strokeUnits) {
          if (isVisible) {
            drawNormalizedStroke(canvas, pts, rect, inkPaint);
          }
          if (playbackUnitLimit != null) {
            remainingUnits -= strokeUnits;
            activePenY = rect.center.dy;
          }
        } else {
          // Partial stroke for smooth stroke-by-stroke playback.
          final Offset? tip = drawPartialNormalizedStroke(
            canvas,
            pts,
            rect,
            inkPaint,
            remainingUnits,
            shouldDraw: isVisible,
          );
          activePenY = tip?.dy ?? rect.center.dy;
          remainingUnits = 0;
          break;
        }
      }
    }

    // 5. Blinking cursor in editor mode.
    if (showCursor && cursorOpacity > 0.01) {
      final Paint cursorPaint = Paint()
        ..color = inkColor.withValues(alpha: 0.72 * cursorOpacity)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      final Offset c = layout.cursorPosition;
      canvas.drawLine(
        Offset(c.dx, c.dy + 2),
        Offset(c.dx, c.dy + m.glyphBoxSize - 2),
        cursorPaint,
      );
    }

    canvas.restore();
    return activePenY;
  }

  /// Draws a smooth quadratic Bezier path for a normalized stroke inside [rect].
  static void drawNormalizedStroke(
    Canvas canvas,
    List<StrokePoint> pts,
    Rect rect,
    Paint paint,
  ) {
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      final Offset p = _mapPoint(pts.first, rect);
      canvas.drawCircle(p, paint.strokeWidth * 0.5, Paint()..color = paint.color);
      return;
    }

    final Path path = Path();
    Offset p0 = _mapPoint(pts.first, rect);
    path.moveTo(p0.dx, p0.dy);

    if (pts.length == 2) {
      final Offset p1 = _mapPoint(pts[1], rect);
      path.lineTo(p1.dx, p1.dy);
      canvas.drawPath(path, paint);
      return;
    }

    for (int i = 1; i < pts.length - 1; i++) {
      final Offset curr = _mapPoint(pts[i], rect);
      final Offset next = _mapPoint(pts[i + 1], rect);
      final Offset mid = Offset((curr.dx + next.dx) * 0.5, (curr.dy + next.dy) * 0.5);
      path.quadraticBezierTo(curr.dx, curr.dy, mid.dx, mid.dy);
    }
    final Offset last = _mapPoint(pts.last, rect);
    path.lineTo(last.dx, last.dy);
    canvas.drawPath(path, paint);
  }

  /// Draws a fractional prefix of [pts] up to [units] segments and returns tip.
  static Offset? drawPartialNormalizedStroke(
    Canvas canvas,
    List<StrokePoint> pts,
    Rect rect,
    Paint paint,
    double units, {
    required bool shouldDraw,
  }) {
    if (pts.isEmpty || units <= 0) return null;
    if (pts.length == 1) {
      final Offset p = _mapPoint(pts.first, rect);
      if (shouldDraw) {
        canvas.drawCircle(
          p,
          paint.strokeWidth * 0.5,
          Paint()..color = paint.color,
        );
      }
      return p;
    }

    final int wholeSegments = units.floor().clamp(0, pts.length - 1);
    final double frac = (units - wholeSegments).clamp(0.0, 1.0);

    final List<Offset> mapped = <Offset>[];
    for (int i = 0; i <= wholeSegments; i++) {
      mapped.add(_mapPoint(pts[i], rect));
    }
    if (wholeSegments < pts.length - 1 && frac > 0) {
      final Offset a = _mapPoint(pts[wholeSegments], rect);
      final Offset b = _mapPoint(pts[wholeSegments + 1], rect);
      mapped.add(Offset.lerp(a, b, frac)!);
    }

    if (shouldDraw && mapped.length >= 2) {
      final Path path = Path()..moveTo(mapped.first.dx, mapped.first.dy);
      for (int i = 1; i < mapped.length - 1; i++) {
        final Offset curr = mapped[i];
        final Offset next = mapped[i + 1];
        path.quadraticBezierTo(
          curr.dx,
          curr.dy,
          (curr.dx + next.dx) * 0.5,
          (curr.dy + next.dy) * 0.5,
        );
      }
      path.lineTo(mapped.last.dx, mapped.last.dy);
      canvas.drawPath(path, paint);
    }

    return mapped.isEmpty ? null : mapped.last;
  }

  static Offset _mapPoint(StrokePoint pt, Rect rect) {
    return Offset(
      rect.left + pt.x * rect.width,
      rect.top + pt.y * rect.height,
    );
  }

  @override
  bool shouldRepaint(covariant LinedPaperPainter oldDelegate) {
    return oldDelegate.layout != layout ||
        oldDelegate.paperColor != paperColor ||
        oldDelegate.inkColor != inkColor ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.hiddenEntryId != hiddenEntryId ||
        oldDelegate.playbackUnitLimit != playbackUnitLimit ||
        oldDelegate.showCursor != showCursor ||
        oldDelegate.cursorOpacity != cursorOpacity ||
        oldDelegate.scrollOffsetY != scrollOffsetY;
  }
}
