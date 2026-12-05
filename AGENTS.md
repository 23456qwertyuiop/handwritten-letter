# 手写信 (Handwritten Letter) — Architecture & Agent Guide

Flutter iOS & Android app for writing single-character handwritten letters that fly onto aligned stationery paper and export as stroke-by-stroke MP4 videos (with pen audio) or HD PNG long images.

## Core Design Invariants (UX / DX / AX)
1. **No gradients**: All surfaces, paper, ink, borders, seals, and controls use flat solid colors (`lib/core/theme/app_palette.dart`).
2. **No taglines, hint texts, or secondary labels**: Layouts must be self-evident through visual structure.
3. **Pure-Dart geometry & audio**: `lib/engine/paper_layout_engine.dart` and `lib/services/pen_audio_synthesizer.dart` have zero Flutter widget dependencies and drive live UI, PNG export, and MP4 export deterministically.
4. **Deterministic keys & semantics**: All interactive controls declare `ValueKey`s in `lib/core/keys.dart` and semantic labels for AX & automated testing.

## Directory Map
- `lib/core/theme/app_palette.dart` — Flat solid presets, luminance-based ruled-line derivation, zero-gradient `ThemeData`.
- `lib/core/keys.dart` — Deterministic `ValueKey` registry.
- `lib/models/letter_project.dart` — Schema v2 (backward compatible with v1): `PaperStyle` (`lined`/`grid`/`vertical`/`dot`), `LetterSeal`, `StrokePoint` (with velocity width `w`), per-glyph `inkColorValue`, `lineSpacingScale`.
- `lib/engine/paper_layout_engine.dart` — Stroke normalization, 4-style stationery layout, tap hit-testing (`hitTestCursorIndex`), and `PlaybackTimeline` (real pen rhythm & uniform).
- `lib/services/project_repository.dart` — Atomic local JSON storage (`FileProjectRepository`) + `InMemoryProjectRepository`.
- `lib/services/pen_audio_synthesizer.dart` — Deterministic 44.1kHz mono 16-bit WAV synthesizer for pen-on-paper friction & seal stamp thump.
- `lib/services/letter_image_exporter.dart` — Full-length 3x lossless PNG long-image renderer.
- `lib/services/video_encoder_channel.dart` — Platform channel `com.handwrittenletter/video_encoder`.
- `lib/services/letter_video_exporter.dart` — Offscreen `PictureRecorder` frame renderer (`9:16`, `3:4`, `1:1`) with camera follow, seal stamping, and optional WAV audio track.
- `lib/widgets/` — `lined_paper_painter.dart`, `handwriting_pad.dart` (velocity calligraphy), `flying_glyph_overlay.dart`, `color_swatch_sheet.dart`, `seal_sheet.dart`, `project_card.dart`.
- `lib/screens/` — `home_screen.dart` (with JSON import), `editor_screen.dart` (tap-to-move cursor, multi-color ink, seal, JSON export), `export_preview_screen.dart`.

## Native Video + Audio Muxing Contract (`com.handwrittenletter/video_encoder`)
- **iOS**: `ios/Runner/AppDelegate.swift` (`AVAssetWriter` H.264 + `AVMutableComposition` WAV->AAC muxing).
- **Android**: `android/app/src/main/kotlin/com/handwrittenletter/handwritten_letter/VideoEncoderHandler.kt` (`MediaCodec` H.264 + `MediaCodec` AAC + `MediaMuxer`).
- Methods: `start({width, height, fps, outputPath, audioPath?})`, `appendFrame({rgba, frameIndex})`, `finish() -> outputPath`, `cancel()`.

## Verification Commands
```bash
flutter analyze
flutter test
```
