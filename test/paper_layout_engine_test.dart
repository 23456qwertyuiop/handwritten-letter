import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';

void main() {
  group('PaperLayoutEngine', () {
    test('normalizes raw strokes within [0..1] while preserving relative size', () {
      const Rect padBox = Rect.fromLTWH(20, 20, 200, 200);
      final List<GlyphStroke> bigChar = <GlyphStroke>[
        const GlyphStroke(
          points: <StrokePoint>[
            StrokePoint(x: 40, y: 40, tMs: 100),
            StrokePoint(x: 180, y: 180, tMs: 260),
          ],
        ),
      ];
      final List<GlyphStroke> smallDot = <GlyphStroke>[
        const GlyphStroke(
          points: <StrokePoint>[
            StrokePoint(x: 50, y: 180, tMs: 10),
            StrokePoint(x: 62, y: 190, tMs: 40),
          ],
        ),
      ];

      final NormalizedGlyphResult? bigRes =
          PaperLayoutEngine.normalizeRawStrokes(
        id: 'big',
        rawStrokes: bigChar,
        padBox: padBox,
      );
      final NormalizedGlyphResult? dotRes =
          PaperLayoutEngine.normalizeRawStrokes(
        id: 'dot',
        rawStrokes: smallDot,
        padBox: padBox,
      );

      expect(bigRes, isNotNull);
      expect(dotRes, isNotNull);
      expect(bigRes!.entry.heightRatio, greaterThan(dotRes!.entry.heightRatio));
      expect(bigRes.entry.strokes.first.points.first.tMs, 0);
      expect(bigRes.entry.strokes.first.points.last.tMs, 160);
      for (final StrokePoint pt in bigRes.entry.strokes.first.points) {
        expect(pt.x, inInclusiveRange(0.0, 1.0));
        expect(pt.y, inInclusiveRange(0.0, 1.0));
      }
    });

    test('wraps lines cleanly and advances cursor on newline', () {
      final PaperMetrics metrics = PaperMetrics.forWidth(300, minLines: 6);
      final List<LetterEntry> entries = <LetterEntry>[
        for (int i = 0; i < 12; i++)
          LetterEntry(
            id: 'g$i',
            type: LetterEntryType.glyph,
            strokes: const <GlyphStroke>[
              GlyphStroke(
                points: <StrokePoint>[
                  StrokePoint(x: 0, y: 0, tMs: 0),
                  StrokePoint(x: 1, y: 1, tMs: 50),
                ],
              ),
            ],
          ),
        LetterEntry.newline('nl1'),
        LetterEntry.space('sp1'),
      ];

      final PaperLayoutResult result = PaperLayoutEngine.layout(
        entries: entries,
        metrics: metrics,
      );

      expect(result.placedEntries.length, entries.length);
      expect(result.cursorLineIndex, greaterThanOrEqualTo(2));
      expect(PaperLayoutEngine.totalDrawableUnits(entries), 12);
    });
  });

  group('LetterProject JSON round-trip', () {
    test('serializes and deserializes without data loss', () {
      final LetterProject original = LetterProject.create(
        id: 'p1',
        title: '第一封信',
        nowMs: 1700000000000,
      ).copyWith(
        paperColorValue: 0xFFF3EAD8,
        inkColorValue: 0xFFA62626,
        entries: const <LetterEntry>[
          LetterEntry(
            id: 'e1',
            type: LetterEntryType.glyph,
            widthRatio: 0.85,
            heightRatio: 0.9,
            verticalOffsetRatio: 0.05,
            strokes: <GlyphStroke>[
              GlyphStroke(
                points: <StrokePoint>[
                  StrokePoint(x: 0.1, y: 0.2, tMs: 0),
                  StrokePoint(x: 0.9, y: 0.8, tMs: 120),
                ],
              ),
            ],
          ),
        ],
        updatedAtMs: 1700000005000,
      );

      final LetterProject decoded =
          LetterProject.fromJsonString(original.toJsonString());

      expect(decoded.id, original.id);
      expect(decoded.title, original.title);
      expect(decoded.paperColorValue, original.paperColorValue);
      expect(decoded.inkColorValue, original.inkColorValue);
      expect(decoded.entries.length, 1);
      expect(decoded.entries.first.strokes.first.points.length, 2);
      expect(decoded.entries.first.strokes.first.points.last.tMs, 120);
    });
  });
}
