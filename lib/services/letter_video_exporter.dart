import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/services/pen_audio_synthesizer.dart';
import 'package:handwritten_letter/services/video_encoder_channel.dart';
import 'package:handwritten_letter/widgets/lined_paper_painter.dart';
import 'package:path_provider/path_provider.dart';

/// Supported H.264-friendly export aspect ratios (all even pixel dimensions).
enum ExportAspectRatio {
  portrait9x16(width: 720, height: 1280, ratio: 9 / 16, label: '9:16'),
  card3x4(width: 720, height: 960, ratio: 3 / 4, label: '3:4'),
  square1x1(width: 720, height: 720, ratio: 1.0, label: '1:1');

  const ExportAspectRatio({
    required this.width,
    required this.height,
    required this.ratio,
    required this.label,
  });

  final int width;
  final int height;
  final double ratio;
  final String label;
}

/// Exports a pure stationery-paper MP4 video showing stroke-by-stroke handwriting
/// playback (real pen rhythm or uniform), seal stamping, camera follow, and
/// optional synthesized pen-on-paper audio.
class LetterVideoExporter {
  LetterVideoExporter({VideoFrameEncoder? encoder})
      : _encoder = encoder ?? const NativeVideoEncoderChannel();

  final VideoFrameEncoder _encoder;

  static const int defaultFps = 30;

  Future<String> export({
    required LetterProject project,
    ExportAspectRatio aspectRatio = ExportAspectRatio.portrait9x16,
    double speed = 1.0,
    bool realRhythm = true,
    bool includeAudio = true,
    int fps = defaultFps,
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
    String? customOutputPath,
  }) async {
    final int width = aspectRatio.width;
    final int height = aspectRatio.height;
    final PlaybackTimeline timeline = PaperLayoutEngine.buildTimeline(
      entries: project.entries,
      realRhythm: realRhythm,
      speed: speed,
      hasSeal: project.seal.enabled,
    );
    final int totalFrames =
        math.max(1, (timeline.totalDurationSec * fps).ceil());

    final String outputPath =
        customOutputPath ?? await _buildOutputPath(project.id);

    String? tempAudioPath;
    if (includeAudio) {
      tempAudioPath = await _writeTempAudio(project.id, timeline);
    }

    // Layout at logical 360px width scaled 2x into 720px output for crisp strokes.
    const double logicalWidth = 360.0;
    final double scale = width / logicalWidth;
    final double logicalHeight = height / scale;

    final PaperMetrics metrics = PaperMetrics.forWidth(
      logicalWidth,
      style: project.paperStyle,
      lineSpacingScale: project.lineSpacingScale,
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
      audioPath: tempAudioPath,
    );

    try {
      for (int frame = 0; frame < totalFrames; frame++) {
        if (isCancelled?.call() == true) {
          await _encoder.cancel();
          throw StateError('Export cancelled');
        }

        final double timeSec = (frame + 1) / fps;
        final double unitLimit = timeline.unitLimitAt(timeSec);
        final double sealProgress = timeline.sealProgressAt(timeSec);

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
          seal: project.seal,
          sealProgress: sealProgress,
          playbackUnitLimit: unitLimit,
          showCursor: false,
          scrollOffsetY: cameraScrollY,
        );

        if (activePenY != null && maxScrollY > 0) {
          final double targetScroll =
              (activePenY - logicalHeight * 0.68).clamp(0.0, maxScrollY);
          cameraScrollY += (targetScroll - cameraScrollY) * 0.14;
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
    } finally {
      if (tempAudioPath != null) {
        try {
          final File f = File(tempAudioPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  Future<String> _buildOutputPath(String projectId) async {
    final Directory dir = await getTemporaryDirectory();
    final int ts = DateTime.now().millisecondsSinceEpoch;
    return '${dir.path}/letter_${projectId}_$ts.mp4';
  }

  Future<String> _writeTempAudio(
    String projectId,
    PlaybackTimeline timeline,
  ) async {
    final Directory dir = await getTemporaryDirectory();
    final int ts = DateTime.now().millisecondsSinceEpoch;
    final File file = File('${dir.path}/pen_${projectId}_$ts.wav');
    final Uint8List wav = PenAudioSynthesizer.synthesizeWav(timeline);
    await file.writeAsBytes(wav, flush: true);
    return file.path;
  }
}
