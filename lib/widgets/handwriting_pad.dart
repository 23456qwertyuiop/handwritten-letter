import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/models/letter_project.dart';

/// Callback fired when a completed character is ready to fly to the lined paper.
typedef GlyphCommittedCallback = void Function(
  List<GlyphStroke> rawStrokes,
  Rect padGuideBox,
  Rect globalPadBounds,
);

/// Controller allowing the editor toolbar to commit or clear active strokes.
class HandwritingPadController extends ChangeNotifier {
  VoidCallback? _commitHandler;
  VoidCallback? _clearHandler;
  bool _hasStrokes = false;

  bool get hasStrokes => _hasStrokes;

  void _attach({
    required VoidCallback onCommit,
    required VoidCallback onClear,
  }) {
    _commitHandler = onCommit;
    _clearHandler = onClear;
  }

  void _setHasStrokes(bool value) {
    if (_hasStrokes == value) return;
    _hasStrokes = value;
    notifyListeners();
  }

  void commitNow() => _commitHandler?.call();

  void clear() => _clearHandler?.call();
}

/// Lower-half single-character handwriting area.
/// Zero hint text: self-evident square calligraphy guide + auto-commit bar.
class HandwritingPad extends StatefulWidget {
  const HandwritingPad({
    super.key,
    required this.paperColor,
    required this.inkColor,
    required this.strokeWidth,
    required this.onGlyphCommitted,
    this.controller,
    this.autoCommitDuration = const Duration(milliseconds: 800),
  });

  final Color paperColor;
  final Color inkColor;
  final double strokeWidth;
  final GlyphCommittedCallback onGlyphCommitted;
  final HandwritingPadController? controller;
  final Duration autoCommitDuration;

  @override
  State<HandwritingPad> createState() => _HandwritingPadState();
}

class _HandwritingPadState extends State<HandwritingPad>
    with SingleTickerProviderStateMixin {
  final GlobalKey _padKey = GlobalKey();
  final List<List<StrokePoint>> _strokes = <List<StrokePoint>>[];
  List<StrokePoint>? _activeStroke;
  int? _activePointerId;
  int _glyphStartMs = 0;

  late final AnimationController _countdownController;
  Timer? _commitTimer;
  Rect _lastGuideBox = Rect.zero;

  @override
  void initState() {
    super.initState();
    _countdownController = AnimationController(
      vsync: this,
      duration: widget.autoCommitDuration,
    );
    _attachController();
  }

  @override
  void didUpdateWidget(covariant HandwritingPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _attachController();
    }
    if (oldWidget.autoCommitDuration != widget.autoCommitDuration) {
      _countdownController.duration = widget.autoCommitDuration;
    }
  }

  void _attachController() {
    widget.controller?._attach(
      onCommit: _commitCurrentGlyph,
      onClear: _clearStrokes,
    );
  }

  @override
  void dispose() {
    _commitTimer?.cancel();
    _countdownController.dispose();
    super.dispose();
  }

  void _cancelAutoCommit() {
    _commitTimer?.cancel();
    _commitTimer = null;
    _countdownController.stop();
    _countdownController.value = 0;
  }

  void _scheduleAutoCommit() {
    _cancelAutoCommit();
    if (_strokes.isEmpty) return;
    _countdownController.forward(from: 0);
    _commitTimer = Timer(widget.autoCommitDuration, _commitCurrentGlyph);
  }

  void _clearStrokes() {
    _cancelAutoCommit();
    setState(() {
      _strokes.clear();
      _activeStroke = null;
      _activePointerId = null;
    });
    widget.controller?._setHasStrokes(false);
  }

  void _commitCurrentGlyph() {
    _cancelAutoCommit();
    if (_strokes.isEmpty) return;

    final List<GlyphStroke> snapshot = _strokes
        .where((s) => s.isNotEmpty)
        .map((s) => GlyphStroke(points: List<StrokePoint>.from(s)))
        .toList();

    final RenderBox? box =
        _padKey.currentContext?.findRenderObject() as RenderBox?;
    final Rect globalBounds = box != null
        ? (box.localToGlobal(Offset.zero) & box.size)
        : Rect.zero;

    setState(() {
      _strokes.clear();
      _activeStroke = null;
      _activePointerId = null;
    });
    widget.controller?._setHasStrokes(false);

    if (snapshot.isNotEmpty) {
      widget.onGlyphCommitted(snapshot, _lastGuideBox, globalBounds);
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_activePointerId != null) return;
    _cancelAutoCommit();
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (_strokes.isEmpty) {
      _glyphStartMs = now;
    }
    final List<StrokePoint> newStroke = <StrokePoint>[
      StrokePoint(
        x: event.localPosition.dx,
        y: event.localPosition.dy,
        tMs: math.max(0, now - _glyphStartMs),
      ),
    ];
    setState(() {
      _activePointerId = event.pointer;
      _activeStroke = newStroke;
      _strokes.add(newStroke);
    });
    widget.controller?._setHasStrokes(true);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_activePointerId != event.pointer || _activeStroke == null) return;
    final StrokePoint prev = _activeStroke!.last;
    final double dx = event.localPosition.dx - prev.x;
    final double dy = event.localPosition.dy - prev.y;
    if (dx * dx + dy * dy < 2.25) return; // Filter sub-1.5px jitter.

    final int now = DateTime.now().millisecondsSinceEpoch;
    setState(() {
      _activeStroke!.add(
        StrokePoint(
          x: event.localPosition.dx,
          y: event.localPosition.dy,
          tMs: math.max(0, now - _glyphStartMs),
        ),
      );
    });
  }

  void _onPointerUp(PointerEvent event) {
    if (_activePointerId != event.pointer) return;
    _activePointerId = null;
    _activeStroke = null;
    _scheduleAutoCommit();
  }

  @override
  Widget build(BuildContext context) {
    final Color guideColor = AppPalette.ruledLineColor(widget.paperColor);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double side = math.max(
          80.0,
          math.min(constraints.maxWidth - 28, constraints.maxHeight - 24),
        );
        _lastGuideBox = Rect.fromCenter(
          center: Offset(constraints.maxWidth * 0.5, constraints.maxHeight * 0.5),
          width: side,
          height: side,
        );

        return Semantics(
          label: '手写输入区',
          child: Listener(
            key: _padKey,
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerUp,
            child: AnimatedBuilder(
              animation: _countdownController,
              builder: (BuildContext context, Widget? _) {
                return CustomPaint(
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                  painter: _HandwritingPadPainter(
                    paperColor: widget.paperColor,
                    guideColor: guideColor,
                    inkColor: widget.inkColor,
                    strokeWidth: widget.strokeWidth * 2.1,
                    guideBox: _lastGuideBox,
                    strokes: _strokes,
                    countdownProgress: _countdownController.value,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _HandwritingPadPainter extends CustomPainter {
  const _HandwritingPadPainter({
    required this.paperColor,
    required this.guideColor,
    required this.inkColor,
    required this.strokeWidth,
    required this.guideBox,
    required this.strokes,
    required this.countdownProgress,
  });

  final Color paperColor;
  final Color guideColor;
  final Color inkColor;
  final double strokeWidth;
  final Rect guideBox;
  final List<List<StrokePoint>> strokes;
  final double countdownProgress;

  @override
  void paint(Canvas canvas, Size size) {
    // Flat background matching paper tone slightly muted.
    final bool isDark = paperColor.computeLuminance() < 0.25;
    final Color padBg = isDark
        ? Color.lerp(paperColor, const Color(0xFF000000), 0.14)!
        : Color.lerp(paperColor, const Color(0xFF3E382F), 0.04)!;
    canvas.drawRect(Offset.zero & size, Paint()..color = padBg);

    // Square calligraphy guide box (solid flat fill matching paper + crisp frame).
    canvas.drawRect(guideBox, Paint()..color = paperColor);
    canvas.drawRect(
      guideBox,
      Paint()
        ..color = guideColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Subtle dashed center crosshair inside the square box.
    final Paint crossPaint = Paint()
      ..color = guideColor.withValues(alpha: 0.6)
      ..strokeWidth = 1.0;
    _drawDashedLine(
      canvas,
      Offset(guideBox.left, guideBox.center.dy),
      Offset(guideBox.right, guideBox.center.dy),
      crossPaint,
    );
    _drawDashedLine(
      canvas,
      Offset(guideBox.center.dx, guideBox.top),
      Offset(guideBox.center.dx, guideBox.bottom),
      crossPaint,
    );

    // Flat auto-commit progress bar on the top edge of the guide box.
    if (countdownProgress > 0.01) {
      final Paint barPaint = Paint()
        ..color = inkColor
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.butt;
      canvas.drawLine(
        guideBox.topLeft,
        Offset(
          guideBox.left + guideBox.width * countdownProgress,
          guideBox.top,
        ),
        barPaint,
      );
    }

    // Active handwritten strokes.
    final Paint inkPaint = Paint()
      ..color = inkColor
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    for (final List<StrokePoint> pts in strokes) {
      if (pts.isEmpty) continue;
      if (pts.length == 1) {
        canvas.drawCircle(
          Offset(pts.first.x, pts.first.y),
          strokeWidth * 0.5,
          Paint()..color = inkColor,
        );
        continue;
      }
      final Path path = Path()..moveTo(pts.first.x, pts.first.y);
      for (int i = 1; i < pts.length - 1; i++) {
        final StrokePoint curr = pts[i];
        final StrokePoint next = pts[i + 1];
        path.quadraticBezierTo(
          curr.x,
          curr.y,
          (curr.x + next.x) * 0.5,
          (curr.y + next.y) * 0.5,
        );
      }
      path.lineTo(pts.last.x, pts.last.y);
      canvas.drawPath(path, inkPaint);
    }
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const double dash = 5.0;
    const double gap = 5.0;
    final double total = (b - a).distance;
    if (total <= 0) return;
    final Offset dir = (b - a) / total;
    double d = 0;
    while (d < total) {
      final double end = math.min(d + dash, total);
      canvas.drawLine(a + dir * d, a + dir * end, paint);
      d += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _HandwritingPadPainter oldDelegate) => true;
}
