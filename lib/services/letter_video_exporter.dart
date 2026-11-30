import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/services/video_encoder_channel.dart';
import 'package:handwritten_letter/widgets/lined_paper_painter.dart';
import 'package:path_provider/path_provider.dart';

/// Exports a pure lined-paper MP4 video showing stroke-by-stroke handwriting
/// playback with smooth vertical camera follow for long letters.
class LetterVideoExporter {
  LetterVideoExporter({VideoFrameEncoder? encoder})
      : _encoder = encoder ?? const NativeVideoEncoderChannel();

  final VideoFrameEncoder _encoder;

  static const int defaultWidth = 720;
  static const int defaultHeight = 1280;
  static const int defaultFps = 30;

  /// Computes a comfortable playback duration in seconds for [totalUnits] at [speed].
  static double computeDurationSeconds(int totalUnits, {double speed = 1.0}) {
    if (totalUnits <= 0) return 1.5;
    // ~42 polyline segments per second at 1x feels natural and rhythmic.
    final double baseSeconds = (totalUnits / 42.0).clamp(1.8, 45.0);
    return (baseSeconds / speed).clamp(1.2, 45.0);
  }

  Future<String> export({
    required LetterProject project,
    double speed = 1.0,
    int width = defaultWidth,
    int height = defaultHeight,
    int fps = defaultFps,
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
    String? customOutputPath,
  }) async {
    final int totalUnits = PaperLayoutEngine.totalDrawableUnits(project.entries);
    final double writeSeconds =
        computeDurationSeconds(totalUnits, speed: speed);
    final int writeFrames = math.max(1, (writeSeconds * fps).round());
    final int holdFrames = (0.8 * fps).round();
    final int totalFrames = writeFrames + holdFrames;

    final String outputPath = customOutputPath ?? await _buildOutputPath(project.id);

    // Layout at logical 360px width scaled 2x into 720x1280 for crisp strokes.
    const double logicalWidth = 360.0;
    final double scale = width / logicalWidth;
    final double logicalHeight = height / scale;

    final PaperMetrics metrics = PaperMetrics.forWidth(
      logicalWidth,
      minLines: (logicalHeight / 42.0).ceil() + 1,
    );
    final PaperLayoutResult layout = PaperLayoutEngine.layout(
      entries: project.entries,
      metrics: metrics,
    );

    final Color paperColor = Color(project.paperColorValue);
    final Color inkColor = Color(project.inkColorValue);
    final double maxScrollY = math.max(0.0, layout.totalHeight - logicalHeight);
    double cameraScrollY = 0.0;

    await _encoder.start(
      width: width,
      height: height,
      fps: fps,
      outputPath: outputPath,
    );

    try {
      for (int frame = 0; frame < totalFrames; frame++) {
        if (isCancelled?.call() == true) {
          await _encoder.cancel();
          throw StateError('Export cancelled');
        }

        final double? unitLimit = frame < writeFrames
            ? (totalUnits * ((frame + 1) / writeFrames))
            : null;

        final ui.PictureRecorder recorder = ui.PictureRecorder();
        final Canvas canvas = Canvas(
          recorder,
          Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        );
        canvas.scale(scale, scale);

        final double? activePenY = LinedPaperPainter.paintPaper(
          canvas: canvas,
          size: Size(logicalWidth, logicalHeight),
          layout: layout,
          paperColor: paperColor,
          inkColor: inkColor,
          strokeWidth: project.strokeWidth,
          playbackUnitLimit: unitLimit,
          showCursor: false,
          scrollOffsetY: cameraScrollY,
        );

        // Smooth camera follow so long letters scroll naturally as strokes progress.
        if (activePenY != null && maxScrollY > 0) {
          final double targetScroll =
              (activePenY - logicalHeight * 0.68).clamp(0.0, maxScrollY);
          cameraScrollY += (targetScroll - cameraScrollY) * 0.12;
        }

        final ui.Picture picture = recorder.endRecording();
        final ui.Image image = await picture.toImage(width, height);
        final ByteData? byteData =
            await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        picture.dispose();

        if (byteData == null) {
          throw StateError('Failed to rasterize video frame $frame');
        }

        await _encoder.appendFrame(
          rgba: byteData.buffer.asUint8List(
            byteData.offsetInBytes,
            byteData.lengthInBytes,
          ),
          frameIndex: frame,
        );

        onProgress?.call((frame + 1) / totalFrames);
      }

      return await _encoder.finish();
    } catch (e) {
      await _encoder.cancel();
      rethrow;
    }
  }

  Future<String> _buildOutputPath(String projectId) async {
    final dir = await getTemporaryDirectory();
    final int ts = DateTime.now().millisecondsSinceEpoch;
    return '${dir.path}/letter_${projectId}_$ts.mp4';
  }
}
