import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/services/pen_audio_synthesizer.dart';

void main() {
  group('PaperLayoutEngine', () {
    test('normalizes raw strokes within [0..1] while preserving calligraphy w', () {
      const Rect padBox = Rect.fromLTWH(20, 20, 200, 200);
      final List<GlyphStroke> bigChar = <GlyphStroke>[
        const GlyphStroke(
          points: <StrokePoint>[
            StrokePoint(x: 40, y: 40, tMs: 100, w: 1.2),
            StrokePoint(x: 180, y: 180, tMs: 260, w: 0.6),
          ],
        ),
      ];
      final List<GlyphStroke> smallDot = <GlyphStroke>[
        const GlyphStroke(
          points: <StrokePoint>[
            StrokePoint(x: 50, y: 180, tMs: 10, w: 1.1),
            StrokePoint(x: 62, y: 190, tMs: 40, w: 0.9),
          ],
        ),
      ];

      final NormalizedGlyphResult? bigRes =
          PaperLayoutEngine.normalizeRawStrokes(
        id: 'big',
        rawStrokes: bigChar,
        padBox: padBox,
        inkColorValue: 0xFFA62626,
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
      expect(bigRes.entry.inkColorValue, 0xFFA62626);
      expect(bigRes.entry.strokes.first.points.first.w, 1.2);
      expect(bigRes.entry.strokes.first.points.last.w, 0.6);
      for (final StrokePoint pt in bigRes.entry.strokes.first.points) {
        expect(pt.x, inInclusiveRange(0.0, 1.0));
        expect(pt.y, inInclusiveRange(0.0, 1.0));
      }
    });

    test('supports lined, grid, vertical (RTL), and dot styles + hit-testing', () {
      final List<LetterEntry> entries = <LetterEntry>[
        for (int i = 0; i < 6; i++)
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
        LetterEntry(
          id: 'g_next',
          type: LetterEntryType.glyph,
          strokes: const <GlyphStroke>[
            GlyphStroke(
              points: <StrokePoint>[
                StrokePoint(x: 0, y: 0, tMs: 0),
                StrokePoint(x: 1, y: 1, tMs: 40),
              ],
            ),
          ],
        ),
      ];

      // Lined + hit-test.
      final PaperLayoutResult lined = PaperLayoutEngine.layout(
        entries: entries,
        metrics: PaperMetrics.forWidth(320, style: PaperStyle.lined),
      );
      final Rect firstRect = lined.placedEntries.first.rect;
      expect(
        PaperLayoutEngine.hitTestCursorIndex(
          Offset(firstRect.left + 1, firstRect.center.dy),
          lined,
        ),
        0,
      );
      expect(
        PaperLayoutEngine.hitTestCursorIndex(
          Offset(firstRect.right - 1, firstRect.center.dy),
          lined,
        ),
        1,
      );

      // Grid style.
      final PaperLayoutResult grid = PaperLayoutEngine.layout(
        entries: entries,
        metrics: PaperMetrics.forWidth(320, style: PaperStyle.grid),
      );
      expect(grid.placedEntries.length, entries.length);

      // Vertical style: newline moves to the next column to the LEFT (RTL).
      final PaperLayoutResult vertical = PaperLayoutEngine.layout(
        entries: entries,
        metrics: PaperMetrics.forWidth(320, style: PaperStyle.vertical),
      );
      expect(vertical.isVerticalCursor, isTrue);
      expect(
        vertical.placedEntries.last.rect.center.dx,
        lessThan(vertical.placedEntries.first.rect.center.dx),
      );

      // Dot style.
      final PaperLayoutResult dot = PaperLayoutEngine.layout(
        entries: entries,
        metrics: PaperMetrics.forWidth(320, style: PaperStyle.dot),
      );
      expect(dot.placedEntries.length, entries.length);
    });

    test('builds playback timeline and synthesizes valid RIFF WAV audio', () {
      final List<LetterEntry> entries = <LetterEntry>[
        const LetterEntry(
          id: 'g1',
          type: LetterEntryType.glyph,
          strokes: <GlyphStroke>[
            GlyphStroke(
              points: <StrokePoint>[
                StrokePoint(x: 0.1, y: 0.1, tMs: 0),
                StrokePoint(x: 0.5, y: 0.5, tMs: 60),
                StrokePoint(x: 0.9, y: 0.9, tMs: 140),
              ],
            ),
          ],
        ),
      ];

      final PlaybackTimeline timeline = PaperLayoutEngine.buildTimeline(
        entries: entries,
        realRhythm: true,
        speed: 1.0,
        hasSeal: true,
      );

      expect(timeline.totalUnits, 2);
      expect(timeline.unitLimitAt(0), 0.0);
      expect(timeline.unitLimitAt(timeline.writeEndSec), 2.0);
      expect(timeline.sealProgressAt(timeline.sealStartSec), 0.0);
      expect(timeline.sealProgressAt(timeline.sealEndSec), 1.0);

      final Uint8List wav = PenAudioSynthesizer.synthesizeWav(timeline);
      expect(wav.length, greaterThan(44));
      // Verify "RIFF" and "WAVE" magic headers.
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    });
  });

  group('LetterProject JSON round-trip & v1 compatibility', () {
    test('serializes and deserializes v2 schema with seal, style, and ink overrides', () {
      final LetterProject original = LetterProject.create(
        id: 'p1',
        title: '第一封信',
        nowMs: 1700000000000,
      ).copyWith(
        paperColorValue: 0xFFF3EAD8,
        inkColorValue: 0xFF1F1E1C,
        paperStyle: PaperStyle.vertical,
        lineSpacingScale: 1.22,
        seal: const LetterSeal(
          enabled: true,
          text: '安好',
          colorValue: 0xFFB83B32,
          isRound: true,
        ),
        entries: const <LetterEntry>[
          LetterEntry(
            id: 'e1',
            type: LetterEntryType.glyph,
            widthRatio: 0.85,
            heightRatio: 0.9,
            verticalOffsetRatio: 0.05,
            inkColorValue: 0xFFA62626,
            strokes: <GlyphStroke>[
              GlyphStroke(
                points: <StrokePoint>[
                  StrokePoint(x: 0.1, y: 0.2, tMs: 0, w: 1.25),
                  StrokePoint(x: 0.9, y: 0.8, tMs: 120, w: 0.65),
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
      expect(decoded.paperStyle, PaperStyle.vertical);
      expect(decoded.lineSpacingScale, 1.22);
      expect(decoded.seal.enabled, isTrue);
      expect(decoded.seal.text, '安好');
      expect(decoded.seal.isRound, isTrue);
      expect(decoded.entries.first.inkColorValue, 0xFFA62626);
      expect(decoded.entries.first.strokes.first.points.first.w, 1.25);
    });
  });
}
