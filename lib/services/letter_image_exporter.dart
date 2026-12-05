import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/widgets/lined_paper_painter.dart';
import 'package:path_provider/path_provider.dart';

/// Exports the full letter as a crisp, lossless high-resolution PNG long image.
abstract final class LetterImageExporter {
  static Future<Uint8List> renderPngBytes({
    required LetterProject project,
    double logicalWidth = 360.0,
    double pixelRatio = 3.0,
  }) async {
    final PaperMetrics metrics = PaperMetrics.forWidth(
      logicalWidth,
      style: project.paperStyle,
      lineSpacingScale: project.lineSpacingScale,
      minLines: 8,
    );
    final PaperLayoutResult layout = PaperLayoutEngine.layout(
      entries: project.entries,
      metrics: metrics,
    );

    final double logicalHeight = math.max(logicalWidth * 1.25, layout.totalHeight);
    final int outW = (logicalWidth * pixelRatio).round();
    final int outH = (logicalHeight * pixelRatio).round();

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
    );
    canvas.scale(pixelRatio, pixelRatio);

    LinedPaperPainter.paintPaper(
      canvas: canvas,
      size: Size(logicalWidth, logicalHeight),
      layout: layout,
      paperColor: Color(project.paperColorValue),
      inkColor: Color(project.inkColorValue),
      strokeWidth: project.strokeWidth,
      seal: project.seal,
      sealProgress: 1.0,
      showCursor: false,
    );

    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(outW, outH);
    final ByteData? pngData =
        await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();

    if (pngData == null) {
      throw StateError('Failed to encode PNG image');
    }
    return pngData.buffer.asUint8List(
      pngData.offsetInBytes,
      pngData.lengthInBytes,
    );
  }

  static Future<String> exportToFile({
    required LetterProject project,
    String? customOutputPath,
  }) async {
    final Uint8List bytes = await renderPngBytes(project: project);
    final String path = customOutputPath ?? await _buildOutputPath(project.id);
    final File file = File(path);
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Future<String> _buildOutputPath(String projectId) async {
    final Directory dir = await getTemporaryDirectory();
    final int ts = DateTime.now().millisecondsSinceEpoch;
    return '${dir.path}/letter_${projectId}_$ts.png';
  }
}
