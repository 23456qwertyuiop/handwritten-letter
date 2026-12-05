import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/keys.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/services/letter_image_exporter.dart';
import 'package:handwritten_letter/services/letter_video_exporter.dart';
import 'package:handwritten_letter/widgets/lined_paper_painter.dart';
import 'package:share_plus/share_plus.dart';

/// Pure stationery-paper playback preview, HD PNG export, and MP4 export screen.
/// Zero gradients, zero taglines, zero hint texts.
class ExportPreviewScreen extends StatefulWidget {
  const ExportPreviewScreen({
    super.key,
    required this.project,
    this.exporter,
  });

  final LetterProject project;
  final LetterVideoExporter? exporter;

  @override
  State<ExportPreviewScreen> createState() => _ExportPreviewScreenState();
}

class _ExportPreviewScreenState extends State<ExportPreviewScreen>
    with SingleTickerProviderStateMixin {
  static const List<double> _speeds = <double>[1.0, 2.0, 3.0];

  late final AnimationController _playController;
  late final LetterVideoExporter _exporter;
  late PlaybackTimeline _timeline;

  int _speedIndex = 0;
  int _aspectIndex = 0;
  bool _realRhythm = true;
  bool _includeAudio = true;

  double _cameraScrollY = 0.0;
  bool _isExporting = false;
  bool _cancelled = false;
  double _exportProgress = 0.0;
  String? _exportedPath;

  double get _speed => _speeds[_speedIndex];
  ExportAspectRatio get _aspect => ExportAspectRatio.values[_aspectIndex];

  @override
  void initState() {
    super.initState();
    _exporter = widget.exporter ?? LetterVideoExporter();
    _timeline = _buildTimeline();
    _playController = AnimationController(
      vsync: this,
      duration: _playbackDuration(),
    )..forward();
  }

  PlaybackTimeline _buildTimeline() {
    return PaperLayoutEngine.buildTimeline(
      entries: widget.project.entries,
      realRhythm: _realRhythm,
      speed: _speed,
      hasSeal: widget.project.seal.enabled,
    );
  }

  Duration _playbackDuration() {
    return Duration(
      milliseconds: math.max(500, (_timeline.totalDurationSec * 1000).round()),
    );
  }

  void _rebuildTimelineAndRestart() {
    final bool wasPlaying = _playController.isAnimating;
    final double val = _playController.value;
    _timeline = _buildTimeline();
    _playController.duration = _playbackDuration();
    if (wasPlaying) {
      _playController.forward(from: val >= 0.999 ? 0.0 : val);
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    _playController.dispose();
    super.dispose();
  }

  void _togglePlay() {
    if (_playController.isAnimating) {
      _playController.stop();
    } else {
      if (_playController.value >= 0.999) {
        _cameraScrollY = 0.0;
        _playController.forward(from: 0.0);
      } else {
        _playController.forward();
      }
    }
    setState(() {});
  }

  void _cycleSpeed() {
    setState(() => _speedIndex = (_speedIndex + 1) % _speeds.length);
    _rebuildTimelineAndRestart();
  }

  void _cycleAspect() {
    setState(() {
      _aspectIndex = (_aspectIndex + 1) % ExportAspectRatio.values.length;
      _cameraScrollY = 0.0;
    });
  }

  void _toggleRhythm() {
    setState(() => _realRhythm = !_realRhythm);
    _rebuildTimelineAndRestart();
  }

  void _toggleSound() {
    setState(() => _includeAudio = !_includeAudio);
  }

  Future<void> _exportPng() async {
    if (_isExporting) return;
    setState(() {
      _isExporting = true;
      _exportProgress = 0.5;
    });
    try {
      final String path =
          await LetterImageExporter.exportToFile(project: widget.project);
      if (!mounted) return;
      setState(() => _isExporting = false);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(path, mimeType: 'image/png')],
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isExporting = false);
    }
  }

  Future<void> _startVideoExport() async {
    if (_isExporting) return;
    _playController.stop();
    setState(() {
      _isExporting = true;
      _cancelled = false;
      _exportProgress = 0.0;
    });

    try {
      final String path = await _exporter.export(
        project: widget.project,
        aspectRatio: _aspect,
        speed: _speed,
        realRhythm: _realRhythm,
        includeAudio: _includeAudio,
        onProgress: (double p) {
          if (!mounted) return;
          setState(() => _exportProgress = p);
        },
        isCancelled: () => _cancelled,
      );
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _exportedPath = path;
      });
      await _shareVideo(path);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isExporting = false);
    }
  }

  Future<void> _shareVideo(String path) async {
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(path, mimeType: 'video/mp4')],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color paperColor = Color(widget.project.paperColorValue);
    final Color inkColor = Color(widget.project.inkColorValue);

    return Scaffold(
      backgroundColor: AppPalette.appBackground,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: '返回',
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: <Widget>[
          // Aspect ratio toggle (9:16 / 3:4 / 1:1).
          TextButton(
            key: AppKeys.exportAspectToggle,
            onPressed: _isExporting ? null : _cycleAspect,
            child: Text(
              _aspect.label,
              style: const TextStyle(
                color: AppPalette.iconPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),

          // Real pen rhythm vs uniform playback toggle.
          IconButton(
            key: AppKeys.exportRhythmToggle,
            onPressed: _isExporting ? null : _toggleRhythm,
            icon: Icon(
              _realRhythm ? Icons.waves : Icons.linear_scale,
              size: 20,
              color: _realRhythm ? AppPalette.iconPrimary : AppPalette.iconMuted,
            ),
            tooltip: _realRhythm ? '真实节奏' : '匀速回放',
          ),

          // Pen scratch audio toggle.
          IconButton(
            key: AppKeys.exportSoundToggle,
            onPressed: _isExporting ? null : _toggleSound,
            icon: Icon(
              _includeAudio ? Icons.volume_up_outlined : Icons.volume_off_outlined,
              size: 20,
              color: _includeAudio ? AppPalette.iconPrimary : AppPalette.iconMuted,
            ),
            tooltip: _includeAudio ? '纸笔音效开' : '静音',
          ),

          // Playback speed toggle (1x / 2x / 3x).
          TextButton(
            key: AppKeys.exportSpeedToggle,
            onPressed: _isExporting ? null : _cycleSpeed,
            child: Text(
              '${_speed.toInt()}x',
              style: const TextStyle(
                color: AppPalette.iconPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: AspectRatio(
                    aspectRatio: _aspect.ratio,
                    child: GestureDetector(
                      onTap: _isExporting ? null : _togglePlay,
                      child: Container(
                        decoration: BoxDecoration(
                          color: paperColor,
                          border: Border.all(
                            color: AppPalette.border,
                            width: 1.2,
                          ),
                        ),
                        clipBehavior: Clip.hardEdge,
                        child: LayoutBuilder(
                          builder: (BuildContext context, BoxConstraints box) {
                            final PaperMetrics metrics = PaperMetrics.forWidth(
                              box.maxWidth,
                              style: widget.project.paperStyle,
                              lineSpacingScale: widget.project.lineSpacingScale,
                              minLines: (box.maxHeight / 34.0).ceil() + 1,
                            );
                            final PaperLayoutResult layout =
                                PaperLayoutEngine.layout(
                              entries: widget.project.entries,
                              metrics: metrics,
                            );
                            final double maxScroll = math.max(
                              0.0,
                              layout.totalHeight - box.maxHeight,
                            );

                            return AnimatedBuilder(
                              animation: _playController,
                              builder: (BuildContext context, Widget? _) {
                                final double timeSec =
                                    _timeline.totalDurationSec *
                                    _playController.value;
                                final double unitLimit =
                                    _timeline.unitLimitAt(timeSec);
                                final double sealProgress =
                                    _timeline.sealProgressAt(timeSec);

                                if (_playController.value < 0.01) {
                                  _cameraScrollY = 0.0;
                                }
                                final double? activeY = _estimateActiveY(
                                  layout,
                                  unitLimit,
                                );
                                if (activeY != null && maxScroll > 0) {
                                  final double target =
                                      (activeY - box.maxHeight * 0.68)
                                          .clamp(0.0, maxScroll);
                                  _cameraScrollY +=
                                      (target - _cameraScrollY) * 0.15;
                                }

                                return CustomPaint(
                                  size: Size(box.maxWidth, box.maxHeight),
                                  painter: LinedPaperPainter(
                                    layout: layout,
                                    paperColor: paperColor,
                                    inkColor: inkColor,
                                    strokeWidth: widget.project.strokeWidth *
                                        (box.maxWidth / 360.0),
                                    seal: widget.project.seal,
                                    sealProgress: sealProgress,
                                    playbackUnitLimit: unitLimit,
                                    showCursor: false,
                                    scrollOffsetY: _cameraScrollY,
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            SizedBox(
              height: 3,
              child: _isExporting
                  ? LinearProgressIndicator(
                      value: _exportProgress,
                      backgroundColor: AppPalette.border,
                      color: AppPalette.accent,
                    )
                  : const SizedBox.shrink(),
            ),

            // Bottom flat bar: Play/Pause + PNG + MP4 (+ Share).
            Container(
              height: 68,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: const BoxDecoration(
                color: AppPalette.surface,
                border: Border(top: BorderSide(color: AppPalette.border)),
              ),
              child: Row(
                children: <Widget>[
                  IconButton(
                    key: AppKeys.exportPlayToggle,
                    onPressed: _isExporting ? null : _togglePlay,
                    icon: AnimatedBuilder(
                      animation: _playController,
                      builder: (BuildContext context, Widget? _) {
                        return Icon(
                          _playController.isAnimating
                              ? Icons.pause
                              : Icons.play_arrow,
                          size: 28,
                          color: AppPalette.iconPrimary,
                        );
                      },
                    ),
                    tooltip: _playController.isAnimating ? '暂停' : '播放',
                  ),
                  const Spacer(),
                  if (_exportedPath != null && !_isExporting)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: IconButton(
                        key: AppKeys.exportShareButton,
                        onPressed: () => _shareVideo(_exportedPath!),
                        icon: const Icon(
                          Icons.ios_share,
                          color: AppPalette.iconPrimary,
                        ),
                        tooltip: '分享视频',
                      ),
                    ),
                  SizedBox(
                    height: 42,
                    child: OutlinedButton.icon(
                      key: AppKeys.exportPngButton,
                      onPressed: _isExporting ? null : _exportPng,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppPalette.iconPrimary,
                        side: const BorderSide(color: AppPalette.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: const Text(
                        'PNG',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 42,
                    child: FilledButton.icon(
                      key: AppKeys.exportRenderButton,
                      onPressed: _isExporting ? null : _startVideoExport,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppPalette.accent,
                        foregroundColor: AppPalette.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 0,
                      ),
                      icon: _isExporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppPalette.surface,
                              ),
                            )
                          : const Icon(Icons.movie_creation_outlined, size: 18),
                      label: Text(
                        _isExporting
                            ? '${(_exportProgress * 100).round()}%'
                            : 'MP4',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  double? _estimateActiveY(PaperLayoutResult layout, double unitLimit) {
    double rem = unitLimit;
    for (final PlacedEntry placed in layout.placedEntries) {
      if (placed.entry.type != LetterEntryType.glyph) continue;
      for (final GlyphStroke stroke in placed.entry.strokes) {
        final int units = math.max(1, stroke.points.length - 1);
        if (rem <= units) {
          return placed.rect.center.dy;
        }
        rem -= units;
      }
    }
    return layout.placedEntries.isEmpty
        ? null
        : layout.placedEntries.last.rect.center.dy;
  }
}
