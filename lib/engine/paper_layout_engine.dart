import 'dart:math' as math;
import 'dart:ui';

import 'package:handwritten_letter/models/letter_project.dart';

/// Metrics defining the lined paper geometry for a given viewport width.
class PaperMetrics {
  const PaperMetrics({
    required this.paperWidth,
    required this.lineHeight,
    required this.glyphBoxSize,
    required this.glyphGap,
    required this.paddingLeft,
    required this.paddingRight,
    required this.paddingTop,
    required this.paddingBottom,
    required this.minLines,
  });

  final double paperWidth;
  final double lineHeight;
  final double glyphBoxSize;
  final double glyphGap;
  final double paddingLeft;
  final double paddingRight;
  final double paddingTop;
  final double paddingBottom;
  final int minLines;

  double get contentWidth => math.max(40, paperWidth - paddingLeft - paddingRight);

  /// Standard mobile stationery metrics scaled cleanly to [paperWidth].
  factory PaperMetrics.forWidth(double paperWidth, {int minLines = 10}) {
    final double clamped = math.max(120, paperWidth);
    final double lineHeight = (clamped / 8.8).clamp(24.0, 56.0);
    final double glyphBoxSize = lineHeight * 0.74;
    final double glyphGap = lineHeight * 0.08;
    final double padLeft = (clamped * 0.09).clamp(12.0, 42.0);
    final double padRight = (clamped * 0.06).clamp(10.0, 32.0);
    final double padTop = lineHeight * 0.7;
    final double padBottom = lineHeight * 1.4;
    return PaperMetrics(
      paperWidth: clamped,
      lineHeight: lineHeight,
      glyphBoxSize: glyphBoxSize,
      glyphGap: glyphGap,
      paddingLeft: padLeft,
      paddingRight: padRight,
      paddingTop: padTop,
      paddingBottom: padBottom,
      minLines: minLines,
    );
  }
}

/// Computed placement of a single [LetterEntry] on the ruled paper.
class PlacedEntry {
  const PlacedEntry({
    required this.entry,
    required this.index,
    required this.lineIndex,
    required this.rect,
  });

  final LetterEntry entry;
  final int index;
  final int lineIndex;

  /// Exact bounding rectangle of the glyph strokes in paper-local coordinates.
  final Rect rect;
}

/// Full layout result for a letter on ruled paper.
class PaperLayoutResult {
  const PaperLayoutResult({
    required this.metrics,
    required this.placedEntries,
    required this.lineCount,
    required this.cursorPosition,
    required this.cursorLineIndex,
    required this.totalHeight,
  });

  final PaperMetrics metrics;
  final List<PlacedEntry> placedEntries;
  final int lineCount;

  /// Top-left position where the blinking cursor should be drawn.
  final Offset cursorPosition;
  final int cursorLineIndex;
  final double totalHeight;

  PlacedEntry? findById(String id) {
    for (final PlacedEntry placed in placedEntries) {
      if (placed.entry.id == id) return placed;
    }
    return null;
  }
}

/// Result of normalizing raw handwriting pad strokes into a [LetterEntry].
class NormalizedGlyphResult {
  const NormalizedGlyphResult({
    required this.entry,
    required this.rawBounds,
  });

  final LetterEntry entry;

  /// Tight bounding box of the original strokes in pad-local coordinates.
  final Rect rawBounds;
}

/// Pure-Dart layout and stroke normalization engine.
/// Deterministic and headless-testable (UX + DX + AX).
abstract final class PaperLayoutEngine {
  /// Normalizes raw pad-local strokes into a proportion-preserving [LetterEntry].
  ///
  /// Uses [padBox] (the square writing guide area inside the handwriting pad)
  /// as the reference scale so small punctuation stays naturally sized while
  /// full characters align cleanly to the ruled line height.
  static NormalizedGlyphResult? normalizeRawStrokes({
    required String id,
    required List<GlyphStroke> rawStrokes,
    required Rect padBox,
  }) {
    final List<GlyphStroke> nonEmpty =
        rawStrokes.where((s) => s.points.isNotEmpty).toList();
    if (nonEmpty.isEmpty) return null;

    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = double.negativeInfinity;
    double maxY = double.negativeInfinity;
    int firstT = nonEmpty.first.points.first.tMs;

    for (final GlyphStroke stroke in nonEmpty) {
      for (final StrokePoint pt in stroke.points) {
        if (pt.x < minX) minX = pt.x;
        if (pt.y < minY) minY = pt.y;
        if (pt.x > maxX) maxX = pt.x;
        if (pt.y > maxY) maxY = pt.y;
        if (pt.tMs < firstT) firstT = pt.tMs;
      }
    }

    final double rawW = math.max(maxX - minX, 1.0);
    final double rawH = math.max(maxY - minY, 1.0);
    final Rect rawBounds = Rect.fromLTRB(minX, minY, minX + rawW, minY + rawH);

    // Reference unit is 72% of the writing guide box so comfortable characters
    // map naturally to ~1.0 glyphBoxSize without blowing up punctuation.
    final double refUnit = math.max(padBox.shortestSide * 0.72, 48.0);
    final double maxDim = math.max(rawW, rawH);
    final double scaleDown = maxDim > refUnit ? (refUnit / maxDim) : 1.0;

    final double heightRatio = ((rawH * scaleDown) / refUnit).clamp(0.18, 1.0);
    final double widthRatio = ((rawW * scaleDown) / refUnit).clamp(0.22, 1.15);

    // Preserve where the user wrote vertically inside the pad guide
    // (e.g. commas sit near the bottom baseline, quotes near the top).
    final double padHeight = math.max(padBox.height, 1.0);
    final double rawCenterYRatio =
        ((rawBounds.center.dy - padBox.top) / padHeight).clamp(0.0, 1.0);
    final double availableVerticalRoom = math.max(0.0, 1.0 - heightRatio);
    final double verticalOffsetRatio =
        (rawCenterYRatio - heightRatio * 0.5).clamp(0.0, availableVerticalRoom);

    final List<GlyphStroke> normalizedStrokes = nonEmpty.map((stroke) {
      return GlyphStroke(
        points: stroke.points.map((pt) {
          final double nx = rawW <= 1.0 ? 0.5 : (pt.x - minX) / rawW;
          final double ny = rawH <= 1.0 ? 0.5 : (pt.y - minY) / rawH;
          return StrokePoint(
            x: nx.clamp(0.0, 1.0),
            y: ny.clamp(0.0, 1.0),
            tMs: math.max(0, pt.tMs - firstT),
          );
        }).toList(),
      );
    }).toList();

    return NormalizedGlyphResult(
      entry: LetterEntry(
        id: id,
        type: LetterEntryType.glyph,
        strokes: normalizedStrokes,
        widthRatio: widthRatio,
        heightRatio: heightRatio,
        verticalOffsetRatio: verticalOffsetRatio,
      ),
      rawBounds: rawBounds,
    );
  }

  /// Lays out all [entries] onto ruled lines and returns exact rects & cursor.
  static PaperLayoutResult layout({
    required List<LetterEntry> entries,
    required PaperMetrics metrics,
  }) {
    final List<PlacedEntry> placed = <PlacedEntry>[];
    final double maxRight = metrics.paddingLeft + metrics.contentWidth;
    final double baselinePadding =
        (metrics.lineHeight - metrics.glyphBoxSize) * 0.65;

    int line = 0;
    double x = metrics.paddingLeft;

    for (int i = 0; i < entries.length; i++) {
      final LetterEntry entry = entries[i];

      if (entry.type == LetterEntryType.newline) {
        final double lineTop = metrics.paddingTop + line * metrics.lineHeight;
        placed.add(
          PlacedEntry(
            entry: entry,
            index: i,
            lineIndex: line,
            rect: Rect.fromLTWH(x, lineTop + baselinePadding, 0, metrics.glyphBoxSize),
          ),
        );
        line += 1;
        x = metrics.paddingLeft;
        continue;
      }

      final double glyphW = metrics.glyphBoxSize * entry.widthRatio;
      final double glyphH = metrics.glyphBoxSize * entry.heightRatio;

      if (x > metrics.paddingLeft && x + glyphW > maxRight) {
        line += 1;
        x = metrics.paddingLeft;
      }

      final double lineTop = metrics.paddingTop + line * metrics.lineHeight;
      final double glyphTop =
          lineTop + baselinePadding + entry.verticalOffsetRatio * metrics.glyphBoxSize;

      placed.add(
        PlacedEntry(
          entry: entry,
          index: i,
          lineIndex: line,
          rect: Rect.fromLTWH(x, glyphTop, glyphW, glyphH),
        ),
      );

      x += glyphW + metrics.glyphGap;
    }

    // Wrap cursor to next line if current x is too close to the right edge.
    int cursorLine = line;
    double cursorX = x;
    if (cursorX > metrics.paddingLeft &&
        cursorX + metrics.glyphBoxSize * 0.5 > maxRight) {
      cursorLine += 1;
      cursorX = metrics.paddingLeft;
    }

    final int lineCount = math.max(metrics.minLines, cursorLine + 3);
    final double totalHeight =
        metrics.paddingTop + lineCount * metrics.lineHeight + metrics.paddingBottom;
    final double cursorY =
        metrics.paddingTop + cursorLine * metrics.lineHeight + baselinePadding;

    return PaperLayoutResult(
      metrics: metrics,
      placedEntries: placed,
      lineCount: lineCount,
      cursorPosition: Offset(cursorX, cursorY),
      cursorLineIndex: cursorLine,
      totalHeight: totalHeight,
    );
  }

  /// Counts total drawable polyline segments across all glyph entries.
  /// Used to drive smooth stroke-by-stroke playback and video export.
  static int totalDrawableUnits(List<LetterEntry> entries) {
    int total = 0;
    for (final LetterEntry entry in entries) {
      if (entry.type != LetterEntryType.glyph) continue;
      for (final GlyphStroke stroke in entry.strokes) {
        if (stroke.points.isEmpty) continue;
        total += math.max(1, stroke.points.length - 1);
      }
    }
    return total;
  }
}
