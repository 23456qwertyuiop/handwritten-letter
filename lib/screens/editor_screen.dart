import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/keys.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/screens/export_preview_screen.dart';
import 'package:handwritten_letter/services/project_repository.dart';
import 'package:handwritten_letter/widgets/color_swatch_sheet.dart';
import 'package:handwritten_letter/widgets/flying_glyph_overlay.dart';
import 'package:handwritten_letter/widgets/handwriting_pad.dart';
import 'package:handwritten_letter/widgets/lined_paper_painter.dart';
import 'package:handwritten_letter/widgets/seal_sheet.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Main letter-writing screen:
/// - Upper half: scrollable stationery paper (tap anywhere to move cursor).
/// - Lower half: single-character handwriting pad with calligraphy strokes & flight.
/// Zero gradients, zero hint texts, zero secondary labels.
class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.initialProject,
    required this.repository,
  });

  final LetterProject initialProject;
  final ProjectRepository repository;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen>
    with SingleTickerProviderStateMixin {
  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey _paperViewportKey = GlobalKey();
  final ScrollController _paperScrollController = ScrollController();
  final HandwritingPadController _padController = HandwritingPadController();
  late final TextEditingController _titleController;
  late final AnimationController _cursorBlinkController;

  late LetterProject _project;
  late int _cursorIndex;
  bool _applyInkToWholeLetter = true;
  Color? _activePenColor;

  double _paperWidth = 360.0;
  int _entryCounter = 0;

  FlyingGlyphSpec? _activeFlight;
  String? _hiddenEntryId;

  @override
  void initState() {
    super.initState();
    _project = widget.initialProject;
    _cursorIndex = _project.entries.length;
    _entryCounter = _project.entries.length;
    _titleController = TextEditingController(text: _project.title);
    _cursorBlinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    _padController.addListener(_onPadStateChanged);
  }

  @override
  void dispose() {
    _padController.removeListener(_onPadStateChanged);
    _padController.dispose();
    _paperScrollController.dispose();
    _titleController.dispose();
    _cursorBlinkController.dispose();
    super.dispose();
  }

  Color get _effectivePadInkColor =>
      _activePenColor ?? Color(_project.inkColorValue);

  void _onPadStateChanged() {
    if (mounted) setState(() {});
  }

  String _nextEntryId() {
    _entryCounter += 1;
    return '${DateTime.now().microsecondsSinceEpoch}_$_entryCounter';
  }

  Future<void> _saveProject(LetterProject updated) async {
    setState(() {
      _project = updated;
      _cursorIndex = _cursorIndex.clamp(0, updated.entries.length);
    });
    await widget.repository.save(updated);
  }

  void _onTitleChanged(String value) {
    _saveProject(_project.copyWith(title: value));
  }

  PaperMetrics _buildMetrics(double width, {int minLines = 10}) {
    return PaperMetrics.forWidth(
      width,
      style: _project.paperStyle,
      lineSpacingScale: _project.lineSpacingScale,
      minLines: minLines,
    );
  }

  void _onPaperTapUp(TapUpDetails details, PaperLayoutResult layout) {
    final int hitIndex =
        PaperLayoutEngine.hitTestCursorIndex(details.localPosition, layout);
    setState(() {
      _cursorIndex = hitIndex.clamp(0, _project.entries.length);
    });
  }

  void _onGlyphCommitted(
    List<GlyphStroke> rawStrokes,
    Rect padGuideBox,
    Rect globalPadBounds,
  ) {
    final String id = _nextEntryId();
    final int? entryInkOverride =
        !_applyInkToWholeLetter && _activePenColor != null
            ? _activePenColor!.toARGB32()
            : null;

    final NormalizedGlyphResult? normalized =
        PaperLayoutEngine.normalizeRawStrokes(
      id: id,
      rawStrokes: rawStrokes,
      padBox: padGuideBox,
      inkColorValue: entryInkOverride,
    );
    if (normalized == null) return;

    final int insertAt = _cursorIndex.clamp(0, _project.entries.length);
    final List<LetterEntry> nextEntries = List<LetterEntry>.from(_project.entries)
      ..insert(insertAt, normalized.entry);
    final int nextCursor = insertAt + 1;
    final LetterProject updated = _project.copyWith(entries: nextEntries);

    final PaperMetrics metrics = _buildMetrics(_paperWidth);
    final PaperLayoutResult nextLayout = PaperLayoutEngine.layout(
      entries: nextEntries,
      metrics: metrics,
      cursorIndex: nextCursor,
    );
    final PlacedEntry? placed = nextLayout.findById(id);

    final RenderBox? stackBox =
        _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final RenderBox? paperBox =
        _paperViewportKey.currentContext?.findRenderObject() as RenderBox?;

    if (placed != null && stackBox != null && paperBox != null) {
      final double viewportH = paperBox.size.height;
      double scrollOffset =
          _paperScrollController.hasClients ? _paperScrollController.offset : 0.0;
      final double maxScroll =
          math.max(0.0, nextLayout.totalHeight - viewportH);
      if (placed.rect.bottom + metrics.lineHeight * 0.5 >
          scrollOffset + viewportH) {
        scrollOffset = (placed.rect.bottom - viewportH + metrics.lineHeight)
            .clamp(0.0, maxScroll);
        if (_paperScrollController.hasClients) {
          _paperScrollController.animateTo(
            scrollOffset,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      } else if (placed.rect.top < scrollOffset) {
        scrollOffset =
            (placed.rect.top - metrics.lineHeight * 0.5).clamp(0.0, maxScroll);
        if (_paperScrollController.hasClients) {
          _paperScrollController.animateTo(
            scrollOffset,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      }

      final Offset globalSourceTopLeft =
          globalPadBounds.topLeft + normalized.rawBounds.topLeft;
      final Offset stackSourceTopLeft =
          stackBox.globalToLocal(globalSourceTopLeft);
      final Rect sourceRect =
          stackSourceTopLeft & normalized.rawBounds.size;

      final Offset globalPaperTopLeft = paperBox.localToGlobal(Offset.zero);
      final Offset stackPaperTopLeft =
          stackBox.globalToLocal(globalPaperTopLeft);
      final Rect targetRect = placed.rect.shift(
        Offset(stackPaperTopLeft.dx, stackPaperTopLeft.dy - scrollOffset),
      );

      setState(() {
        _project = updated;
        _cursorIndex = nextCursor;
        _hiddenEntryId = id;
        _activeFlight = FlyingGlyphSpec(
          entry: normalized.entry,
          sourceRect: sourceRect,
          targetRect: targetRect,
          inkColor: _effectivePadInkColor,
          startStrokeWidth: updated.strokeWidth * 2.1,
          endStrokeWidth: updated.strokeWidth,
        );
      });
      widget.repository.save(updated);
    } else {
      _cursorIndex = nextCursor;
      _saveProject(updated);
    }
  }

  void _onFlightComplete() {
    if (!mounted) return;
    setState(() {
      _activeFlight = null;
      _hiddenEntryId = null;
    });
  }

  void _insertSpace() {
    _padController.commitNow();
    final int insertAt = _cursorIndex.clamp(0, _project.entries.length);
    final List<LetterEntry> next = List<LetterEntry>.from(_project.entries)
      ..insert(insertAt, LetterEntry.space(_nextEntryId()));
    _cursorIndex = insertAt + 1;
    _saveProject(_project.copyWith(entries: next));
    _scrollToCursor(next);
  }

  void _insertNewline() {
    _padController.commitNow();
    final int insertAt = _cursorIndex.clamp(0, _project.entries.length);
    final List<LetterEntry> next = List<LetterEntry>.from(_project.entries)
      ..insert(insertAt, LetterEntry.newline(_nextEntryId()));
    _cursorIndex = insertAt + 1;
    _saveProject(_project.copyWith(entries: next));
    _scrollToCursor(next);
  }

  void _backspace() {
    if (_padController.hasStrokes) {
      _padController.clear();
      return;
    }
    if (_cursorIndex <= 0 || _project.entries.isEmpty) return;
    final int removeAt = (_cursorIndex - 1).clamp(0, _project.entries.length - 1);
    final List<LetterEntry> next = List<LetterEntry>.from(_project.entries)
      ..removeAt(removeAt);
    _cursorIndex = removeAt;
    _saveProject(_project.copyWith(entries: next));
  }

  void _scrollToCursor(List<LetterEntry> entries) {
    final RenderBox? paperBox =
        _paperViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (paperBox == null || !_paperScrollController.hasClients) return;
    final PaperMetrics metrics = _buildMetrics(_paperWidth);
    final PaperLayoutResult layout = PaperLayoutEngine.layout(
      entries: entries,
      metrics: metrics,
      cursorIndex: _cursorIndex,
    );
    final double viewportH = paperBox.size.height;
    final double targetBottom = layout.cursorPosition.dy + metrics.lineHeight;
    if (targetBottom > _paperScrollController.offset + viewportH) {
      final double maxScroll = math.max(0.0, layout.totalHeight - viewportH);
      _paperScrollController.animateTo(
        (targetBottom - viewportH + metrics.lineHeight * 0.5)
            .clamp(0.0, maxScroll),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  void _openColorSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppPalette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (BuildContext context) {
        return ColorSwatchSheet(
          initialPaperColor: Color(_project.paperColorValue),
          initialInkColor: _effectivePadInkColor,
          initialApplyInkToWholeLetter: _applyInkToWholeLetter,
          initialPaperStyle: _project.paperStyle,
          initialStrokeWidth: _project.strokeWidth,
          initialLineSpacingScale: _project.lineSpacingScale,
          onChanged: ({
            required Color paperColor,
            required Color inkColor,
            required bool applyInkToWholeLetter,
            required PaperStyle paperStyle,
            required double strokeWidth,
            required double lineSpacingScale,
          }) {
            _applyInkToWholeLetter = applyInkToWholeLetter;
            if (applyInkToWholeLetter) {
              _activePenColor = null;
              _saveProject(
                _project.copyWith(
                  paperColorValue: paperColor.toARGB32(),
                  inkColorValue: inkColor.toARGB32(),
                  paperStyle: paperStyle,
                  strokeWidth: strokeWidth,
                  lineSpacingScale: lineSpacingScale,
                ),
              );
            } else {
              _activePenColor = inkColor;
              _saveProject(
                _project.copyWith(
                  paperColorValue: paperColor.toARGB32(),
                  paperStyle: paperStyle,
                  strokeWidth: strokeWidth,
                  lineSpacingScale: lineSpacingScale,
                ),
              );
            }
          },
        );
      },
    );
  }

  void _openSealSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppPalette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (BuildContext context) {
        return SealSheet(
          initialSeal: _project.seal,
          paperColor: Color(_project.paperColorValue),
          onChanged: (LetterSeal seal) {
            _saveProject(_project.copyWith(seal: seal));
          },
        );
      },
    );
  }

  Future<void> _exportJsonBackup() async {
    _padController.commitNow();
    final String jsonText = _project.toJsonString();
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (kIsWeb) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('JSON'),
            duration: Duration(milliseconds: 900),
          ),
        );
      }
      return;
    }
    try {
      final Directory dir = await getTemporaryDirectory();
      final String safeName =
          _project.title.trim().isEmpty ? _project.id : _project.title.trim();
      final File file = File('${dir.path}/$safeName.handletter.json');
      await file.writeAsString(jsonText, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: 'application/json')],
        ),
      );
    } catch (_) {
      // Clipboard already holds the JSON fallback.
    }
  }

  void _openExportPreview() {
    _padController.commitNow();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ExportPreviewScreen(project: _project),
      ),
    );
  }

  bool get _hasAnyGlyph =>
      _project.entries.any((LetterEntry e) => e.type == LetterEntryType.glyph);

  @override
  Widget build(BuildContext context) {
    final Color paperColor = Color(_project.paperColorValue);
    final Color projectInkColor = Color(_project.inkColorValue);
    final Color padInkColor = _effectivePadInkColor;

    return Scaffold(
      backgroundColor: AppPalette.appBackground,
      appBar: AppBar(
        leading: IconButton(
          key: AppKeys.editorBackButton,
          icon: const Icon(Icons.arrow_back),
          tooltip: '返回',
          onPressed: () {
            _padController.commitNow();
            Navigator.of(context).pop(_project);
          },
        ),
        titleSpacing: 0,
        title: TextField(
          key: AppKeys.editorTitleField,
          controller: _titleController,
          onChanged: _onTitleChanged,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppPalette.iconPrimary,
          ),
          decoration: const InputDecoration(
            border: InputBorder.none,
            isDense: true,
          ),
        ),
        actions: <Widget>[
          // Color & stationery style button.
          Semantics(
            button: true,
            label: '纸张与笔色',
            child: IconButton(
              key: AppKeys.editorColorButton,
              onPressed: _openColorSheet,
              icon: SizedBox(
                width: 28,
                height: 24,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Positioned(
                      left: 0,
                      child: Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(
                          color: paperColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppPalette.iconPrimary,
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      child: Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(
                          color: padInkColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppPalette.surface,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Red seal toggle / editor.
          IconButton(
            key: AppKeys.editorSealButton,
            onPressed: _openSealSheet,
            icon: Icon(
              Icons.verified_outlined,
              size: 21,
              color: _project.seal.enabled
                  ? Color(_project.seal.colorValue)
                  : AppPalette.iconPrimary,
            ),
            tooltip: '印章',
          ),

          // JSON backup export.
          IconButton(
            key: AppKeys.editorShareJsonButton,
            onPressed: _exportJsonBackup,
            icon: const Icon(
              Icons.code,
              size: 20,
              color: AppPalette.iconPrimary,
            ),
            tooltip: '导出JSON',
          ),

          // Video & PNG export.
          IconButton(
            key: AppKeys.editorExportButton,
            onPressed: _hasAnyGlyph ? _openExportPreview : null,
            icon: Icon(
              Icons.movie_creation_outlined,
              color: _hasAnyGlyph
                  ? AppPalette.iconPrimary
                  : AppPalette.iconMuted.withValues(alpha: 0.4),
            ),
            tooltip: '导出视频与长图',
          ),
          const SizedBox(width: 2),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Stack(
          key: _stackKey,
          children: <Widget>[
            Column(
              children: <Widget>[
                // UPPER HALF: Scrollable Stationery Paper (tap to move cursor).
                Expanded(
                  flex: 54,
                  child: Container(
                    key: _paperViewportKey,
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppPalette.border),
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints box) {
                        _paperWidth = box.maxWidth;
                        final PaperMetrics metrics = _buildMetrics(
                          box.maxWidth,
                          minLines: (box.maxHeight / 38.0).ceil() + 2,
                        );
                        final PaperLayoutResult layout =
                            PaperLayoutEngine.layout(
                          entries: _project.entries,
                          metrics: metrics,
                          cursorIndex: _cursorIndex,
                        );
                        final double canvasHeight = math.max(
                          box.maxHeight,
                          layout.totalHeight,
                        );

                        return SingleChildScrollView(
                          key: AppKeys.editorLinedPaper,
                          controller: _paperScrollController,
                          physics: const ClampingScrollPhysics(),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (TapUpDetails d) =>
                                _onPaperTapUp(d, layout),
                            child: AnimatedBuilder(
                              animation: _cursorBlinkController,
                              builder: (BuildContext context, Widget? _) {
                                return CustomPaint(
                                  size: Size(box.maxWidth, canvasHeight),
                                  painter: LinedPaperPainter(
                                    layout: layout,
                                    paperColor: paperColor,
                                    inkColor: projectInkColor,
                                    strokeWidth: _project.strokeWidth,
                                    seal: _project.seal,
                                    hiddenEntryId: _hiddenEntryId,
                                    showCursor: true,
                                    cursorOpacity: _cursorBlinkController.value,
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                // COMPACT ICON-ONLY ACTION BAR.
                Container(
                  height: 44,
                  decoration: const BoxDecoration(
                    color: AppPalette.surface,
                    border: Border.symmetric(
                      horizontal: BorderSide(color: AppPalette.border),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: <Widget>[
                      _ActionIconButton(
                        key: AppKeys.actionClearPad,
                        icon: Icons.close,
                        semanticLabel: '重写当前字',
                        enabled: _padController.hasStrokes,
                        onTap: _padController.clear,
                      ),
                      _ActionIconButton(
                        key: AppKeys.actionSpace,
                        icon: Icons.space_bar,
                        semanticLabel: '空格',
                        onTap: _insertSpace,
                      ),
                      _ActionIconButton(
                        key: AppKeys.actionNewline,
                        icon: Icons.keyboard_return,
                        semanticLabel: '换行',
                        onTap: _insertNewline,
                      ),
                      _ActionIconButton(
                        key: AppKeys.actionBackspace,
                        icon: Icons.backspace_outlined,
                        semanticLabel: '退格',
                        enabled: _padController.hasStrokes || _cursorIndex > 0,
                        onTap: _backspace,
                      ),
                      _ActionIconButton(
                        key: AppKeys.actionCommit,
                        icon: Icons.north,
                        semanticLabel: '落纸',
                        enabled: _padController.hasStrokes,
                        onTap: _padController.commitNow,
                      ),
                    ],
                  ),
                ),

                // LOWER HALF: Single-character Handwriting Pad.
                Expanded(
                  flex: 46,
                  child: HandwritingPad(
                    key: AppKeys.editorHandwritingPad,
                    paperColor: paperColor,
                    inkColor: padInkColor,
                    strokeWidth: _project.strokeWidth,
                    controller: _padController,
                    onGlyphCommitted: _onGlyphCommitted,
                  ),
                ),
              ],
            ),

            // FLYING GLYPH ANIMATION OVERLAY.
            if (_activeFlight != null)
              Positioned.fill(
                child: FlyingGlyphOverlay(
                  key: ValueKey<String>(_activeFlight!.entry.id),
                  spec: _activeFlight!,
                  onComplete: _onFlightComplete,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionIconButton extends StatelessWidget {
  const _ActionIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: IconButton(
        onPressed: enabled ? onTap : null,
        icon: Icon(
          icon,
          size: 20,
          color: enabled
              ? AppPalette.iconPrimary
              : AppPalette.iconMuted.withValues(alpha: 0.35),
        ),
        splashRadius: 20,
      ),
    );
  }
}
