import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';

/// Shared renderer for flat stationery paper (lined/grid/vertical/dot),
/// calligraphic strokes, per-glyph ink colors, blinking cursor, and red seal.
class LinedPaperPainter extends CustomPainter {
  const LinedPaperPainter({
    required this.layout,
    required this.paperColor,
    required this.inkColor,
    required this.strokeWidth,
    this.seal,
    this.sealProgress = 1.0,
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
  final LetterSeal? seal;

  /// 0.0 = hidden, 0..1 = stamping animation, 1.0 = settled.
  final double sealProgress;

  /// Entry ID temporarily hidden while flying from the handwriting pad.
  final String? hiddenEntryId;

  /// When non-null, draws only the first [playbackUnitLimit] stroke segments.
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
      seal: seal,
      sealProgress: sealProgress,
      hiddenEntryId: hiddenEntryId,
      playbackUnitLimit: playbackUnitLimit,
      showCursor: showCursor,
      cursorOpacity: cursorOpacity,
      scrollOffsetY: scrollOffsetY,
    );
  }

  /// Static painting routine callable both from [CustomPainter] and offscreen
  /// [PictureRecorder] during PNG / MP4 export.
  static double? paintPaper({
    required Canvas canvas,
    required Size size,
    required PaperLayoutResult layout,
    required Color paperColor,
    required Color inkColor,
    required double strokeWidth,
    LetterSeal? seal,
    double sealProgress = 1.0,
    String? hiddenEntryId,
    double? playbackUnitLimit,
    bool showCursor = false,
    double cursorOpacity = 1.0,
    double scrollOffsetY = 0.0,
  }) {
    final PaperMetrics m = layout.metrics;

    // 1. Flat solid paper background (strictly no gradients).
    canvas.drawRect(Offset.zero & size, Paint()..color = paperColor);

    canvas.save();
    if (scrollOffsetY != 0.0) {
      canvas.translate(0, -scrollOffsetY);
    }

    // 2. Draw stationery ruling / grid / vertical columns / dots.
    _paintStationeryBackground(
      canvas: canvas,
      size: size,
      layout: layout,
      paperColor: paperColor,
      scrollOffsetY: scrollOffsetY,
    );

    // 3. Draw handwritten calligraphic glyphs.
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
          rect.bottom >= scrollOffsetY - m.lineHeight * 1.5 &&
          rect.top <= scrollOffsetY + size.height + m.lineHeight * 1.5;

      final Color glyphInk = placed.entry.inkColorValue != null
          ? Color(placed.entry.inkColorValue!)
          : inkColor;

      for (final GlyphStroke stroke in placed.entry.strokes) {
        final List<StrokePoint> pts = stroke.points;
        if (pts.isEmpty) continue;

        final int strokeUnits = math.max(1, pts.length - 1);
        if (playbackUnitLimit == null || remainingUnits >= strokeUnits) {
          if (isVisible) {
            drawCalligraphicNormalizedStroke(
              canvas,
              pts,
              rect,
              glyphInk,
              strokeWidth,
            );
          }
          if (playbackUnitLimit != null) {
            remainingUnits -= strokeUnits;
            activePenY = rect.center.dy;
          }
        } else {
          final Offset? tip = drawPartialCalligraphicStroke(
            canvas,
            pts,
            rect,
            glyphInk,
            strokeWidth,
            remainingUnits,
            shouldDraw: isVisible,
          );
          activePenY = tip?.dy ?? rect.center.dy;
          remainingUnits = 0;
          break;
        }
      }
    }

    // 4. Optional red cinnabar seal at the end of the letter.
    if (seal != null && seal.enabled && sealProgress > 0.001) {
      _paintSeal(
        canvas: canvas,
        rect: layout.sealRect,
        seal: seal,
        progress: sealProgress,
      );
      if (playbackUnitLimit != null && sealProgress < 1.0) {
        activePenY = layout.sealRect.center.dy;
      }
    }

    // 5. Blinking cursor in editor mode.
    if (showCursor && cursorOpacity > 0.01) {
      final Paint cursorPaint = Paint()
        ..color = inkColor.withValues(alpha: 0.78 * cursorOpacity)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      final Offset c = layout.cursorPosition;
      if (layout.isVerticalCursor) {
        final double barW = m.gridCellSize * 0.64;
        canvas.drawLine(
          Offset(c.dx, c.dy),
          Offset(c.dx + barW, c.dy),
          cursorPaint,
        );
      } else {
        final double barH = m.paperStyle == PaperStyle.grid
            ? m.gridCellSize * 0.72
            : m.glyphBoxSize - 2;
        canvas.drawLine(
          Offset(c.dx, c.dy + 2),
          Offset(c.dx, c.dy + barH),
          cursorPaint,
        );
      }
    }

    canvas.restore();
    return activePenY;
  }

  static void _paintStationeryBackground({
    required Canvas canvas,
    required Size size,
    required PaperLayoutResult layout,
    required Color paperColor,
    required double scrollOffsetY,
  }) {
    final PaperMetrics m = layout.metrics;
    final Color lineColor = AppPalette.ruledLineColor(paperColor);
    final Paint linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;

    switch (m.paperStyle) {
      case PaperStyle.lined:
        final int totalLines = math.max(
          layout.lineCount,
          ((size.height + scrollOffsetY - m.paddingTop) / m.lineHeight).ceil() +
              2,
        );
        for (int i = 1; i <= totalLines; i++) {
          final double y = m.paddingTop + i * m.lineHeight;
          if (y < scrollOffsetY - m.lineHeight ||
              y > scrollOffsetY + size.height + m.lineHeight) {
            continue;
          }
          canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
        }
        final Paint marginPaint = Paint()
          ..color = AppPalette.marginLineColor(paperColor)
          ..strokeWidth = 1.0;
        final double marginX = math.max(8.0, m.paddingLeft * 0.68);
        canvas.drawLine(
          Offset(marginX, scrollOffsetY),
          Offset(marginX, scrollOffsetY + size.height),
          marginPaint,
        );
        break;

      case PaperStyle.grid:
        final double cell = m.gridCellSize;
        final double rowStride = cell + m.gridRowGap;
        final int totalRows = math.max(
          layout.lineCount,
          ((size.height + scrollOffsetY - m.paddingTop) / rowStride).ceil() + 2,
        );
        final double left = m.paddingLeft;
        final double right = left + m.gridColumns * cell;
        final Paint boxPaint = Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;

        for (int r = 0; r < totalRows; r++) {
          final double top = m.paddingTop + r * rowStride;
          if (top + cell < scrollOffsetY - rowStride ||
              top > scrollOffsetY + size.height + rowStride) {
            continue;
          }
          // Outer row strip frame.
          canvas.drawRect(Rect.fromLTRB(left, top, right, top + cell), boxPaint);
          // Inner vertical dividers.
          for (int c = 1; c < m.gridColumns; c++) {
            final double x = left + c * cell;
            canvas.drawLine(Offset(x, top), Offset(x, top + cell), linePaint);
          }
        }
        break;

      case PaperStyle.vertical:
        final double colW = m.gridCellSize;
        final double bandH = m.verticalBandHeight;
        final double bandGap = colW * 0.7;
        final int totalBands = math.max(
          layout.lineCount,
          ((size.height + scrollOffsetY - m.paddingTop) / (bandH + bandGap))
                  .ceil() +
              1,
        );
        final double left = m.paddingLeft;
        final double right = left + m.gridColumns * colW;
        final Paint framePaint = Paint()
          ..color = AppPalette.marginLineColor(paperColor)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;

        for (int b = 0; b < totalBands; b++) {
          final double top = m.paddingTop + b * (bandH + bandGap);
          final double bottom = top + bandH;
          if (bottom < scrollOffsetY - bandGap ||
              top > scrollOffsetY + size.height + bandGap) {
            continue;
          }
          canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), framePaint);
          for (int c = 1; c < m.gridColumns; c++) {
            final double x = left + c * colW;
            canvas.drawLine(Offset(x, top), Offset(x, bottom), linePaint);
          }
        }
        break;

      case PaperStyle.dot:
        final double step = math.max(18.0, m.lineHeight * 0.55);
        final Paint dotPaint = Paint()..color = lineColor;
        final double startY =
            math.max(m.paddingTop, (scrollOffsetY / step).floor() * step);
        final double endY = scrollOffsetY + size.height + step;
        for (double y = startY; y <= endY; y += step) {
          for (double x = m.paddingLeft; x <= size.width - m.paddingRight; x += step) {
            canvas.drawCircle(Offset(x, y), 1.15, dotPaint);
          }
        }
        break;
    }
  }

  /// Draws a variable-width calligraphic stroke inside [rect].
  static void drawCalligraphicNormalizedStroke(
    Canvas canvas,
    List<StrokePoint> pts,
    Rect rect,
    Color color,
    double baseStrokeWidth,
  ) {
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      final Offset p = _mapPoint(pts.first, rect);
      final double r = (baseStrokeWidth * pts.first.w * 0.5).clamp(0.6, 12.0);
      canvas.drawCircle(p, r, Paint()..color = color);
      return;
    }

    final Paint segPaint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    Offset prevMid = _mapPoint(pts.first, rect);
    for (int i = 0; i < pts.length - 1; i++) {
      final StrokePoint a = pts[i];
      final StrokePoint b = pts[i + 1];
      final Offset pA = _mapPoint(a, rect);
      final Offset pB = _mapPoint(b, rect);
      final Offset nextMid =
          i == pts.length - 2 ? pB : Offset((pA.dx + pB.dx) * 0.5, (pA.dy + pB.dy) * 0.5);

      final double w = (baseStrokeWidth * ((a.w + b.w) * 0.5)).clamp(0.8, 16.0);
      segPaint.strokeWidth = w;

      final Path path = Path()
        ..moveTo(prevMid.dx, prevMid.dy)
        ..quadraticBezierTo(pA.dx, pA.dy, nextMid.dx, nextMid.dy);
      canvas.drawPath(path, segPaint);
      prevMid = nextMid;
    }
  }

  /// Draws a fractional prefix of [pts] up to [units] segments with calligraphy widths.
  static Offset? drawPartialCalligraphicStroke(
    Canvas canvas,
    List<StrokePoint> pts,
    Rect rect,
    Color color,
    double baseStrokeWidth,
    double units, {
    required bool shouldDraw,
  }) {
    if (pts.isEmpty || units <= 0) return null;
    if (pts.length == 1) {
      final Offset p = _mapPoint(pts.first, rect);
      if (shouldDraw) {
        canvas.drawCircle(
          p,
          (baseStrokeWidth * pts.first.w * 0.5).clamp(0.6, 12.0),
          Paint()..color = color,
        );
      }
      return p;
    }

    final int wholeSegments = units.floor().clamp(0, pts.length - 1);
    final double frac = (units - wholeSegments).clamp(0.0, 1.0);

    final List<StrokePoint> partial = <StrokePoint>[
      for (int i = 0; i <= wholeSegments; i++) pts[i],
    ];
    if (wholeSegments < pts.length - 1 && frac > 0) {
      final StrokePoint a = pts[wholeSegments];
      final StrokePoint b = pts[wholeSegments + 1];
      partial.add(
        StrokePoint(
          x: a.x + (b.x - a.x) * frac,
          y: a.y + (b.y - a.y) * frac,
          tMs: a.tMs,
          w: a.w + (b.w - a.w) * frac,
        ),
      );
    }

    if (shouldDraw) {
      drawCalligraphicNormalizedStroke(
        canvas,
        partial,
        rect,
        color,
        baseStrokeWidth,
      );
    }
    return _mapPoint(partial.last, rect);
  }

  static void _paintSeal({
    required Canvas canvas,
    required Rect rect,
    required LetterSeal seal,
    required double progress,
  }) {
    final double eased = Curves.easeOutBack.transform(progress.clamp(0.0, 1.0));
    final double scale = 1.55 - 0.55 * eased;
    final double opacity = (progress * 1.4).clamp(0.0, 1.0);
    final Color sealColor = Color(seal.colorValue).withValues(alpha: opacity);

    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.scale(scale, scale);
    canvas.translate(-rect.center.dx, -rect.center.dy);

    final Paint borderPaint = Paint()
      ..color = sealColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = (rect.width * 0.065).clamp(1.2, 3.0);

    if (seal.isRound) {
      canvas.drawCircle(rect.center, rect.width * 0.46, borderPaint);
    } else {
      final RRect rrect = RRect.fromRectAndRadius(
        rect.deflate(1.0),
        Radius.circular(rect.width * 0.12),
      );
      canvas.drawRRect(rrect, borderPaint);
    }

    final String label = seal.text.isEmpty ? '信' : seal.text;
    final List<String> chars = label.runes
        .take(4)
        .map((int r) => String.fromCharCode(r))
        .toList();

    final double fontSize = chars.length <= 1
        ? rect.width * 0.54
        : chars.length == 2
            ? rect.width * 0.36
            : rect.width * 0.32;

    if (chars.length <= 1) {
      _drawSealChar(canvas, chars.first, rect.center, fontSize, sealColor);
    } else if (chars.length == 2) {
      _drawSealChar(
        canvas,
        chars[0],
        Offset(rect.center.dx, rect.top + rect.height * 0.32),
        fontSize,
        sealColor,
      );
      _drawSealChar(
        canvas,
        chars[1],
        Offset(rect.center.dx, rect.top + rect.height * 0.68),
        fontSize,
        sealColor,
      );
    } else {
      // Classic 2x2 traditional seal reading right-column top-down, then left-column.
      final List<Offset> slots = <Offset>[
        Offset(rect.left + rect.width * 0.68, rect.top + rect.height * 0.32),
        Offset(rect.left + rect.width * 0.68, rect.top + rect.height * 0.68),
        Offset(rect.left + rect.width * 0.32, rect.top + rect.height * 0.32),
        Offset(rect.left + rect.width * 0.32, rect.top + rect.height * 0.68),
      ];
      for (int i = 0; i < chars.length && i < 4; i++) {
        _drawSealChar(canvas, chars[i], slots[i], fontSize, sealColor);
      }
    }

    canvas.restore();
  }

  static void _drawSealChar(
    Canvas canvas,
    String ch,
    Offset center,
    double fontSize,
    Color color,
  ) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: ch,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(center.dx - tp.width * 0.5, center.dy - tp.height * 0.5),
    );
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
        oldDelegate.seal != seal ||
        oldDelegate.sealProgress != sealProgress ||
        oldDelegate.hiddenEntryId != hiddenEntryId ||
        oldDelegate.playbackUnitLimit != playbackUnitLimit ||
        oldDelegate.showCursor != showCursor ||
        oldDelegate.cursorOpacity != cursorOpacity ||
        oldDelegate.scrollOffsetY != scrollOffsetY;
  }
}
