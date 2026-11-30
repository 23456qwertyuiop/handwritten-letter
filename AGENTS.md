# 手写信 (Handwritten Letter) — Architecture & Agent Guide

Flutter iOS & Android app for writing single-character handwritten letters that fly onto aligned lined paper and export as stroke-by-stroke MP4 videos.

## Core Design Invariants (UX / DX / AX)
1. **No gradients**: All surfaces, paper, ink, borders, and controls use flat solid colors (`lib/core/theme/app_palette.dart`).
2. **No taglines, hint texts, or secondary labels**: Layouts must be self-evident through visual structure (blank lined-paper `+` card, ruled lines + blinking cursor on upper half, square crosshair writing guide + top progress bar on lower half).
3. **Pure-Dart geometry**: `lib/engine/paper_layout_engine.dart` has zero Flutter widget dependencies and drives both live UI layout and offscreen MP4 rendering.
4. **Deterministic keys & semantics**: All interactive controls declare `ValueKey`s in `lib/core/keys.dart` and semantic labels for AX & automated testing.

## Directory Map
- `lib/core/theme/app_palette.dart` — Flat solid presets, luminance-based ruled-line derivation, zero-gradient `ThemeData`.
- `lib/core/keys.dart` — Deterministic `ValueKey` registry.
- `lib/models/letter_project.dart` — JSON-serializable `LetterProject`, `LetterEntry`, `GlyphStroke`, `StrokePoint`.
- `lib/engine/paper_layout_engine.dart` — Stroke normalization (`normalizeRawStrokes`), ruled-paper layout (`layout`), playback unit counter.
- `lib/services/project_repository.dart` — Atomic local JSON storage (`FileProjectRepository`) + `InMemoryProjectRepository` for tests.
- `lib/services/video_encoder_channel.dart` — Platform channel `com.handwrittenletter/video_encoder`.
- `lib/services/letter_video_exporter.dart` — Offscreen `PictureRecorder` frame renderer with smooth vertical camera follow.
- `lib/widgets/lined_paper_painter.dart` — Shared flat lined-paper & Bezier stroke renderer.
- `lib/widgets/handwriting_pad.dart` — Lower-half writing pad with 800ms auto-commit countdown bar.
- `lib/widgets/flying_glyph_overlay.dart` — Curved scale+translate overlay animation from pad to paper slot.
- `lib/widgets/color_swatch_sheet.dart` — Solid ink & paper color customizer (presets + flat RGB sliders).
- `lib/screens/` — `home_screen.dart`, `editor_screen.dart`, `export_preview_screen.dart`.

## Native Video Encoder Contract (`com.handwrittenletter/video_encoder`)
- **iOS**: `ios/Runner/AppDelegate.swift` (`VideoEncoderPlugin`, backed by `AVAssetWriter` H.264).
- **Android**: `android/app/src/main/kotlin/com/handwrittenletter/handwritten_letter/VideoEncoderHandler.kt` (`MediaCodec` + `MediaMuxer` H.264).
- Methods: `start({width, height, fps, outputPath})`, `appendFrame({rgba, frameIndex})`, `finish() -> outputPath`, `cancel()`.

## Verification Commands
```bash
flutter analyze
flutter test
```
