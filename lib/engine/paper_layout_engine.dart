import 'dart:math' as math;
import 'dart:ui';

import 'package:handwritten_letter/models/letter_project.dart';

/// Metrics defining the paper geometry for a given viewport width and style.
class PaperMetrics {
  const PaperMetrics({
    required this.paperWidth,
    required this.paperStyle,
    required this.lineHeight,
    required this.glyphBoxSize,
    required this.glyphGap,
    required this.paddingLeft,
    required this.paddingRight,
    required this.paddingTop,
    required this.paddingBottom,
    required this.minLines,
    this.gridCellSize = 36.0,
    this.gridRowGap = 8.0,
    this.gridColumns = 8,
    this.verticalBandHeight = 320.0,
  });

  final double paperWidth;
  final PaperStyle paperStyle;
  final double lineHeight;
  final double glyphBoxSize;
  final double glyphGap;
  final double paddingLeft;
  final double paddingRight;
  final double paddingTop;
  final double paddingBottom;
  final int minLines;

  // Grid & vertical stationery parameters.
  final double gridCellSize;
  final double gridRowGap;
  final int gridColumns;
  final double verticalBandHeight;

  double get contentWidth =>
      math.max(40, paperWidth - paddingLeft - paddingRight);

  /// Standard mobile stationery metrics scaled cleanly to [paperWidth].
  factory PaperMetrics.forWidth(
    double paperWidth, {
    PaperStyle style = PaperStyle.lined,
    double lineSpacingScale = 1.0,
    int minLines = 10,
  }) {
    final double clamped = math.max(120, paperWidth);
    final double spacing = lineSpacingScale.clamp(0.75, 1.45);
    final double baseLineHeight = (clamped / 8.8).clamp(24.0, 56.0);
    final double lineHeight = baseLineHeight * spacing;
    final double glyphBoxSize = baseLineHeight * 0.74;
    final double glyphGap = baseLineHeight * 0.08;
    final double padLeft = style == PaperStyle.lined
        ? (clamped * 0.09).clamp(12.0, 42.0)
        : (clamped * 0.06).clamp(10.0, 28.0);
    final double padRight = (clamped * 0.06).clamp(10.0, 28.0);
    final double padTop = baseLineHeight * 0.7;
    final double padBottom = baseLineHeight * 1.4;

    final double usableW = math.max(40, clamped - padLeft - padRight);
    final int gridCols = math.max(4, (usableW / (baseLineHeight * 0.92)).floor());
    final double gridCell = usableW / gridCols;
    final double gridRowGap = (gridCell * 0.22 * spacing).clamp(4.0, 18.0);
    final double verticalBandH =
        math.max(gridCell * 8, (clamped * 1.05).clamp(220.0, 460.0));

    return PaperMetrics(
      paperWidth: clamped,
      paperStyle: style,
      lineHeight: lineHeight,
      glyphBoxSize: glyphBoxSize,
      glyphGap: glyphGap,
      paddingLeft: padLeft,
      paddingRight: padRight,
      paddingTop: padTop,
      paddingBottom: padBottom,
      minLines: minLines,
      gridCellSize: gridCell,
      gridRowGap: gridRowGap,
      gridColumns: gridCols,
      verticalBandHeight: verticalBandH,
    );
  }
}

/// Computed placement of a single [LetterEntry] on the paper.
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

/// Full layout result for a letter on stationery paper.
class PaperLayoutResult {
  const PaperLayoutResult({
    required this.metrics,
    required this.placedEntries,
    required this.lineCount,
    required this.cursorPosition,
    required this.cursorLineIndex,
    required this.cursorIndex,
    required this.totalHeight,
    required this.sealRect,
    this.isVerticalCursor = false,
  });

  final PaperMetrics metrics;
  final List<PlacedEntry> placedEntries;
  final int lineCount;

  /// Top-left position where the blinking cursor should be drawn.
  final Offset cursorPosition;
  final int cursorLineIndex;
  final int cursorIndex;
  final double totalHeight;

  /// Placement rectangle for the optional end-of-letter cinnabar seal.
  final Rect sealRect;

  /// True for vertical right-to-left stationery (draws a horizontal cursor bar).
  final bool isVerticalCursor;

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

/// A timed drawable segment interval used by both playback and audio synthesis.
class TimedStrokeInterval {
  const TimedStrokeInterval({
    required this.startSec,
    required this.endSec,
    required this.unitIndex,
    required this.speedFactor,
  });

  final double startSec;
  final double endSec;
  final int unitIndex;

  /// Normalized pen speed (0.3..1.0) for modulating paper-scratch audio.
  final double speedFactor;
}

/// Deterministic playback timeline supporting both authentic pen rhythm and uniform speed.
class PlaybackTimeline {
  const PlaybackTimeline({
    required this.intervals,
    required this.writeEndSec,
    required this.sealStartSec,
    required this.sealEndSec,
    required this.totalDurationSec,
    required this.totalUnits,
  });

  final List<TimedStrokeInterval> intervals;
  final double writeEndSec;
  final double sealStartSec;
  final double sealEndSec;
  final double totalDurationSec;
  final int totalUnits;

  /// Returns fractional drawable units completed at [timeSec].
  double unitLimitAt(double timeSec) {
    if (intervals.isEmpty || timeSec <= 0) return 0.0;
    if (timeSec >= writeEndSec) return totalUnits.toDouble();

    // Binary search for the active or last completed interval.
    int lo = 0;
    int hi = intervals.length - 1;
    while (lo <= hi) {
      final int mid = (lo + hi) >> 1;
      final TimedStrokeInterval seg = intervals[mid];
      if (timeSec < seg.startSec) {
        hi = mid - 1;
      } else if (timeSec > seg.endSec) {
        lo = mid + 1;
      } else {
        final double span = math.max(0.0001, seg.endSec - seg.startSec);
        final double frac = ((timeSec - seg.startSec) / span).clamp(0.0, 1.0);
        return (seg.unitIndex - 1) + frac;
      }
    }
    if (hi < 0) return 0.0;
    return intervals[hi].unitIndex.toDouble();
  }

  /// Returns 0.0 before seal stamps, 0..1 during stamp drop, 1.0 when settled.
  double sealProgressAt(double timeSec) {
    if (sealEndSec <= sealStartSec) return 1.0;
    if (timeSec <= sealStartSec) return 0.0;
    if (timeSec >= sealEndSec) return 1.0;
    return ((timeSec - sealStartSec) / (sealEndSec - sealStartSec))
        .clamp(0.0, 1.0);
  }
}

/// Pure-Dart layout, hit-testing, stroke normalization, and playback engine.
/// Deterministic and headless-testable (UX + DX + AX).
abstract final class PaperLayoutEngine {
  /// Normalizes raw pad-local strokes into a proportion-preserving [LetterEntry].
  static NormalizedGlyphResult? normalizeRawStrokes({
    required String id,
    required List<GlyphStroke> rawStrokes,
    required Rect padBox,
    int? inkColorValue,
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

    final double refUnit = math.max(padBox.shortestSide * 0.72, 48.0);
    final double maxDim = math.max(rawW, rawH);
    final double scaleDown = maxDim > refUnit ? (refUnit / maxDim) : 1.0;

    final double heightRatio = ((rawH * scaleDown) / refUnit).clamp(0.18, 1.0);
    final double widthRatio = ((rawW * scaleDown) / refUnit).clamp(0.22, 1.15);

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
            w: pt.w,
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
        inkColorValue: inkColorValue,
      ),
      rawBounds: rawBounds,
    );
  }

  /// Lays out all [entries] according to [metrics.paperStyle].
  static PaperLayoutResult layout({
    required List<LetterEntry> entries,
    required PaperMetrics metrics,
    int? cursorIndex,
  }) {
    final int clampedCursor =
        (cursorIndex ?? entries.length).clamp(0, entries.length);
    switch (metrics.paperStyle) {
      case PaperStyle.lined:
      case PaperStyle.dot:
        return _layoutHorizontalFree(entries, metrics, clampedCursor);
      case PaperStyle.grid:
        return _layoutGrid(entries, metrics, clampedCursor);
      case PaperStyle.vertical:
        return _layoutVertical(entries, metrics, clampedCursor);
    }
  }

  static PaperLayoutResult _layoutHorizontalFree(
    List<LetterEntry> entries,
    PaperMetrics metrics,
    int cursorIndex,
  ) {
    final List<PlacedEntry> placed = <PlacedEntry>[];
    final double maxRight = metrics.paddingLeft + metrics.contentWidth;
    final double baselinePadding =
        (metrics.lineHeight - metrics.glyphBoxSize) * 0.65;

    int line = 0;
    double x = metrics.paddingLeft;
    Offset? cursorPos;
    int cursorLine = 0;

    void recordCursorIfAt(int idx) {
      if (idx != cursorIndex) return;
      int cLine = line;
      double cX = x;
      if (cX > metrics.paddingLeft &&
          cX + metrics.glyphBoxSize * 0.45 > maxRight) {
        cLine += 1;
        cX = metrics.paddingLeft;
      }
      cursorLine = cLine;
      cursorPos = Offset(
        cX,
        metrics.paddingTop + cLine * metrics.lineHeight + baselinePadding,
      );
    }

    for (int i = 0; i < entries.length; i++) {
      recordCursorIfAt(i);
      final LetterEntry entry = entries[i];

      if (entry.type == LetterEntryType.newline) {
        final double lineTop = metrics.paddingTop + line * metrics.lineHeight;
        placed.add(
          PlacedEntry(
            entry: entry,
            index: i,
            lineIndex: line,
            rect: Rect.fromLTWH(
              x,
              lineTop + baselinePadding,
              0,
              metrics.glyphBoxSize,
            ),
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
      final double glyphTop = lineTop +
          baselinePadding +
          entry.verticalOffsetRatio * metrics.glyphBoxSize;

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

    recordCursorIfAt(entries.length);

    // Compute seal rect neatly after the last glyph.
    final double sealSize = metrics.glyphBoxSize * 1.05;
    int sealLine = line;
    double sealX = x + metrics.glyphGap * 2;
    if (sealX + sealSize > maxRight) {
      sealLine += 1;
      sealX = maxRight - sealSize;
    }
    final double sealY =
        metrics.paddingTop + sealLine * metrics.lineHeight + baselinePadding;
    final Rect sealRect = Rect.fromLTWH(sealX, sealY, sealSize, sealSize);

    final int maxLine = math.max(cursorLine, sealLine);
    final int lineCount = math.max(metrics.minLines, maxLine + 3);
    final double totalHeight =
        metrics.paddingTop + lineCount * metrics.lineHeight + metrics.paddingBottom;

    return PaperLayoutResult(
      metrics: metrics,
      placedEntries: placed,
      lineCount: lineCount,
      cursorPosition: cursorPos ??
          Offset(metrics.paddingLeft, metrics.paddingTop + baselinePadding),
      cursorLineIndex: cursorLine,
      cursorIndex: cursorIndex,
      totalHeight: totalHeight,
      sealRect: sealRect,
    );
  }

  static PaperLayoutResult _layoutGrid(
    List<LetterEntry> entries,
    PaperMetrics metrics,
    int cursorIndex,
  ) {
    final List<PlacedEntry> placed = <PlacedEntry>[];
    final double cell = metrics.gridCellSize;
    final double rowStride = cell + metrics.gridRowGap;
    final int cols = metrics.gridColumns;
    final double innerPad = cell * 0.14;
    final double innerSize = cell - innerPad * 2;

    int row = 0;
    int col = 0;
    Offset? cursorPos;
    int cursorLine = 0;

    void recordCursorIfAt(int idx) {
      if (idx != cursorIndex) return;
      int cRow = row;
      int cCol = col;
      if (cCol >= cols) {
        cRow += 1;
        cCol = 0;
      }
      cursorLine = cRow;
      cursorPos = Offset(
        metrics.paddingLeft + cCol * cell + innerPad * 0.4,
        metrics.paddingTop + cRow * rowStride + innerPad,
      );
    }

    for (int i = 0; i < entries.length; i++) {
      recordCursorIfAt(i);
      final LetterEntry entry = entries[i];

      if (entry.type == LetterEntryType.newline) {
        final double cellX = metrics.paddingLeft + col * cell;
        final double cellY = metrics.paddingTop + row * rowStride;
        placed.add(
          PlacedEntry(
            entry: entry,
            index: i,
            lineIndex: row,
            rect: Rect.fromLTWH(cellX, cellY, 0, cell),
          ),
        );
        row += 1;
        col = 0;
        continue;
      }

      if (col >= cols) {
        row += 1;
        col = 0;
      }

      final double cellX = metrics.paddingLeft + col * cell;
      final double cellY = metrics.paddingTop + row * rowStride;
      final double glyphW = innerSize * entry.widthRatio.clamp(0.22, 1.0);
      final double glyphH = innerSize * entry.heightRatio.clamp(0.18, 1.0);
      final double dx = cellX + (cell - glyphW) * 0.5;
      final double dy =
          cellY + innerPad + entry.verticalOffsetRatio * (innerSize - glyphH);

      placed.add(
        PlacedEntry(
          entry: entry,
          index: i,
          lineIndex: row,
          rect: Rect.fromLTWH(dx, dy, glyphW, glyphH),
        ),
      );

      col += 1;
    }

    recordCursorIfAt(entries.length);

    int sealRow = row;
    int sealCol = col;
    if (sealCol >= cols) {
      sealRow += 1;
      sealCol = cols - 1;
    }
    final Rect sealRect = Rect.fromLTWH(
      metrics.paddingLeft + sealCol * cell + innerPad * 0.6,
      metrics.paddingTop + sealRow * rowStride + innerPad * 0.6,
      cell - innerPad * 1.2,
      cell - innerPad * 1.2,
    );

    final int maxRow = math.max(cursorLine, sealRow);
    final int lineCount = math.max(metrics.minLines, maxRow + 3);
    final double totalHeight =
        metrics.paddingTop + lineCount * rowStride + metrics.paddingBottom;

    return PaperLayoutResult(
      metrics: metrics,
      placedEntries: placed,
      lineCount: lineCount,
      cursorPosition: cursorPos ??
          Offset(metrics.paddingLeft + innerPad * 0.4, metrics.paddingTop + innerPad),
      cursorLineIndex: cursorLine,
      cursorIndex: cursorIndex,
      totalHeight: totalHeight,
      sealRect: sealRect,
    );
  }

  static PaperLayoutResult _layoutVertical(
    List<LetterEntry> entries,
    PaperMetrics metrics,
    int cursorIndex,
  ) {
    final List<PlacedEntry> placed = <PlacedEntry>[];
    final double colWidth = metrics.gridCellSize;
    final int cols = metrics.gridColumns;
    final double bandHeight = metrics.verticalBandHeight;
    final double bandGap = colWidth * 0.7;
    final double innerPad = colWidth * 0.14;
    final double innerSize = colWidth - innerPad * 2;
    final double stepY = innerSize + metrics.glyphGap;
    final int rowsPerBand = math.max(4, ((bandHeight - innerPad * 2) / stepY).floor());

    // Vertical writing flows right-to-left: col 0 is the rightmost column.
    int band = 0;
    int col = 0;
    int rowInCol = 0;

    Offset? cursorPos;
    int cursorLine = 0;

    double columnLeft(int c) =>
        metrics.paddingLeft + (cols - 1 - c) * colWidth;

    double bandTop(int b) =>
        metrics.paddingTop + b * (bandHeight + bandGap);

    void advanceCol() {
      col += 1;
      rowInCol = 0;
      if (col >= cols) {
        band += 1;
        col = 0;
      }
    }

    void recordCursorIfAt(int idx) {
      if (idx != cursorIndex) return;
      int cBand = band;
      int cCol = col;
      int cRow = rowInCol;
      if (cRow >= rowsPerBand) {
        cCol += 1;
        cRow = 0;
        if (cCol >= cols) {
          cBand += 1;
          cCol = 0;
        }
      }
      cursorLine = cBand * cols + cCol;
      cursorPos = Offset(
        columnLeft(cCol) + innerPad,
        bandTop(cBand) + innerPad + cRow * stepY,
      );
    }

    for (int i = 0; i < entries.length; i++) {
      recordCursorIfAt(i);
      final LetterEntry entry = entries[i];

      if (entry.type == LetterEntryType.newline) {
        placed.add(
          PlacedEntry(
            entry: entry,
            index: i,
            lineIndex: band * cols + col,
            rect: Rect.fromLTWH(
              columnLeft(col) + innerPad,
              bandTop(band) + innerPad + rowInCol * stepY,
              innerSize,
              0,
            ),
          ),
        );
        advanceCol();
        continue;
      }

      if (rowInCol >= rowsPerBand) {
        advanceCol();
      }

      final double cellLeft = columnLeft(col);
      final double cellTop = bandTop(band) + innerPad + rowInCol * stepY;
      final double glyphW = innerSize * entry.widthRatio.clamp(0.22, 1.0);
      final double glyphH = innerSize * entry.heightRatio.clamp(0.18, 1.0);

      placed.add(
        PlacedEntry(
          entry: entry,
          index: i,
          lineIndex: band * cols + col,
          rect: Rect.fromLTWH(
            cellLeft + (colWidth - glyphW) * 0.5,
            cellTop + (innerSize - glyphH) * 0.5,
            glyphW,
            glyphH,
          ),
        ),
      );

      rowInCol += 1;
    }

    recordCursorIfAt(entries.length);

    int sBand = band;
    int sCol = col;
    int sRow = rowInCol;
    if (sRow >= rowsPerBand) {
      sCol += 1;
      sRow = 0;
      if (sCol >= cols) {
        sBand += 1;
        sCol = 0;
      }
    }
    final Rect sealRect = Rect.fromLTWH(
      columnLeft(sCol) + innerPad * 0.7,
      bandTop(sBand) + innerPad + sRow * stepY,
      colWidth - innerPad * 1.4,
      colWidth - innerPad * 1.4,
    );

    final int bandCount = math.max(1, math.max(band, sBand) + 1);
    final double totalHeight = metrics.paddingTop +
        bandCount * bandHeight +
        math.max(0, bandCount - 1) * bandGap +
        metrics.paddingBottom;

    return PaperLayoutResult(
      metrics: metrics,
      placedEntries: placed,
      lineCount: bandCount,
      cursorPosition: cursorPos ??
          Offset(columnLeft(0) + innerPad, bandTop(0) + innerPad),
      cursorLineIndex: cursorLine,
      cursorIndex: cursorIndex,
      totalHeight: totalHeight,
      sealRect: sealRect,
      isVerticalCursor: true,
    );
  }

  /// Hit-tests a paper-local tap offset to the nearest insertion index (0..N).
  static int hitTestCursorIndex(Offset tapLocal, PaperLayoutResult layout) {
    final List<PlacedEntry> entries = layout.placedEntries;
    if (entries.isEmpty) return 0;

    if (layout.isVerticalCursor) {
      // Find closest entry center; place before if tapped above center, else after.
      double bestDist = double.infinity;
      int bestIndex = entries.length;
      for (final PlacedEntry p in entries) {
        final double dx = (tapLocal.dx - p.rect.center.dx) * 1.6;
        final double dy = tapLocal.dy - p.rect.center.dy;
        final double d = dx * dx + dy * dy;
        if (d < bestDist) {
          bestDist = d;
          bestIndex = tapLocal.dy < p.rect.center.dy ? p.index : p.index + 1;
        }
      }
      return bestIndex.clamp(0, entries.length);
    }

    // Horizontal modes: prioritize same line, then closest X.
    final PaperMetrics m = layout.metrics;
    final double rowStride = m.paperStyle == PaperStyle.grid
        ? (m.gridCellSize + m.gridRowGap)
        : m.lineHeight;
    final int tappedLine =
        math.max(0, ((tapLocal.dy - m.paddingTop) / rowStride).floor());

    PlacedEntry? bestOnLine;
    double bestDx = double.infinity;
    PlacedEntry? lastOnLine;

    for (final PlacedEntry p in entries) {
      if (p.lineIndex != tappedLine) continue;
      lastOnLine = p;
      final double dx = (tapLocal.dx - p.rect.center.dx).abs();
      if (dx < bestDx) {
        bestDx = dx;
        bestOnLine = p;
      }
    }

    if (bestOnLine != null) {
      if (bestOnLine.entry.type == LetterEntryType.newline) {
        return bestOnLine.index;
      }
      if (lastOnLine != null && tapLocal.dx > lastOnLine.rect.right) {
        return lastOnLine.entry.type == LetterEntryType.newline
            ? lastOnLine.index
            : lastOnLine.index + 1;
      }
      return tapLocal.dx < bestOnLine.rect.center.dx
          ? bestOnLine.index
          : bestOnLine.index + 1;
    }

    // Tapped below all written lines -> end of letter.
    if (tappedLine > entries.last.lineIndex) {
      return entries.length;
    }
    // Tapped above first written line -> start.
    return 0;
  }

  /// Counts total drawable polyline segments across all glyph entries.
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

  /// Builds a deterministic playback timeline (real pen rhythm or uniform speed).
  static PlaybackTimeline buildTimeline({
    required List<LetterEntry> entries,
    required bool realRhythm,
    double speed = 1.0,
    bool hasSeal = false,
  }) {
    final List<TimedStrokeInterval> intervals = <TimedStrokeInterval>[];
    final double clampedSpeed = speed.clamp(0.5, 5.0);
    double t = 0.0;
    int unitCounter = 0;

    for (final LetterEntry entry in entries) {
      if (entry.type != LetterEntryType.glyph) {
        if (realRhythm && intervals.isNotEmpty) {
          t += (entry.type == LetterEntryType.newline ? 0.22 : 0.12) /
              clampedSpeed;
        }
        continue;
      }

      for (int sIdx = 0; sIdx < entry.strokes.length; sIdx++) {
        final List<StrokePoint> pts = entry.strokes[sIdx].points;
        if (pts.isEmpty) continue;

        if (sIdx > 0 && realRhythm) {
          final int prevLastT = entry.strokes[sIdx - 1].points.isNotEmpty
              ? entry.strokes[sIdx - 1].points.last.tMs
              : pts.first.tMs;
          final int rawGapMs = (pts.first.tMs - prevLastT).clamp(40, 220);
          t += (rawGapMs / 1000.0) / clampedSpeed;
        }

        if (pts.length == 1) {
          unitCounter += 1;
          final double dur = (realRhythm ? 0.055 : 0.03) / clampedSpeed;
          intervals.add(
            TimedStrokeInterval(
              startSec: t,
              endSec: t + dur,
              unitIndex: unitCounter,
              speedFactor: 0.6,
            ),
          );
          t += dur;
          continue;
        }

        for (int i = 0; i < pts.length - 1; i++) {
          unitCounter += 1;
          final StrokePoint a = pts[i];
          final StrokePoint b = pts[i + 1];
          final double dist =
              math.sqrt(math.pow(b.x - a.x, 2) + math.pow(b.y - a.y, 2));

          double segSec;
          if (realRhythm) {
            final int dtMs = (b.tMs - a.tMs).clamp(10, 140);
            segSec = (dtMs / 1000.0) / clampedSpeed;
          } else {
            segSec = (1.0 / 42.0) / clampedSpeed;
          }

          final double speedFactor =
              (dist / math.max(0.01, segSec) * 0.25).clamp(0.35, 1.0);
          intervals.add(
            TimedStrokeInterval(
              startSec: t,
              endSec: t + segSec,
              unitIndex: unitCounter,
              speedFactor: speedFactor,
            ),
          );
          t += segSec;
        }
      }

      if (realRhythm && intervals.isNotEmpty) {
        t += 0.14 / clampedSpeed;
      }
    }

    final double writeEnd = math.max(t, 0.4);
    final double sealStart = hasSeal ? writeEnd + 0.18 : writeEnd;
    final double sealEnd = hasSeal ? sealStart + 0.34 : writeEnd;
    final double totalDuration = sealEnd + 0.8;

    return PlaybackTimeline(
      intervals: intervals,
      writeEndSec: writeEnd,
      sealStartSec: sealStart,
      sealEndSec: sealEnd,
      totalDurationSec: totalDuration,
      totalUnits: unitCounter,
    );
  }
}
