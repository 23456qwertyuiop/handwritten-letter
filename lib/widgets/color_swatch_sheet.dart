import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/keys.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/models/letter_project.dart';

/// Callback with full stationery style updates from [ColorSwatchSheet].
typedef StationeryStyleChanged = void Function({
  required Color paperColor,
  required Color inkColor,
  required bool applyInkToWholeLetter,
  required PaperStyle paperStyle,
  required double strokeWidth,
  required double lineSpacingScale,
});

/// Flat bottom sheet for customizing solid ink color (whole letter or per-char),
/// solid paper color, paper ruling style, pen thickness, and line spacing.
/// Strictly zero gradients, zero hint texts, zero secondary labels.
class ColorSwatchSheet extends StatefulWidget {
  const ColorSwatchSheet({
    super.key,
    required this.initialPaperColor,
    required this.initialInkColor,
    required this.initialApplyInkToWholeLetter,
    required this.initialPaperStyle,
    required this.initialStrokeWidth,
    required this.initialLineSpacingScale,
    required this.onChanged,
  });

  final Color initialPaperColor;
  final Color initialInkColor;
  final bool initialApplyInkToWholeLetter;
  final PaperStyle initialPaperStyle;
  final double initialStrokeWidth;
  final double initialLineSpacingScale;
  final StationeryStyleChanged onChanged;

  static const List<double> strokeWidthPresets = <double>[1.8, 2.6, 3.6];
  static const List<double> lineSpacingPresets = <double>[0.85, 1.0, 1.22];

  @override
  State<ColorSwatchSheet> createState() => _ColorSwatchSheetState();
}

enum _ColorTarget { ink, paper }

class _ColorSwatchSheetState extends State<ColorSwatchSheet> {
  late Color _paperColor;
  late Color _inkColor;
  late bool _applyInkToWholeLetter;
  late PaperStyle _paperStyle;
  late double _strokeWidth;
  late double _lineSpacingScale;
  _ColorTarget _target = _ColorTarget.ink;

  @override
  void initState() {
    super.initState();
    _paperColor = widget.initialPaperColor;
    _inkColor = widget.initialInkColor;
    _applyInkToWholeLetter = widget.initialApplyInkToWholeLetter;
    _paperStyle = widget.initialPaperStyle;
    _strokeWidth = widget.initialStrokeWidth;
    _lineSpacingScale = widget.initialLineSpacingScale;
  }

  Color get _activeColor =>
      _target == _ColorTarget.ink ? _inkColor : _paperColor;

  void _emit() {
    widget.onChanged(
      paperColor: _paperColor,
      inkColor: _inkColor,
      applyInkToWholeLetter: _applyInkToWholeLetter,
      paperStyle: _paperStyle,
      strokeWidth: _strokeWidth,
      lineSpacingScale: _lineSpacingScale,
    );
  }

  void _updateActiveColor(Color color) {
    setState(() {
      if (_target == _ColorTarget.ink) {
        _inkColor = color;
      } else {
        _paperColor = color;
      }
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final List<Color> presets = _target == _ColorTarget.ink
        ? AppPalette.inkPresets
        : AppPalette.paperPresets;
    final int r = (_activeColor.r * 255).round();
    final int g = (_activeColor.g * 255).round();
    final int b = (_activeColor.b * 255).round();

    return SafeArea(
      key: AppKeys.colorSheet,
      top: false,
      child: Container(
        color: AppPalette.surface,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // Top mode switcher: Ink vs Paper + Whole/Single-glyph ink scope + Mini preview.
            Row(
              children: <Widget>[
                _TargetToggle(
                  selected: _target == _ColorTarget.ink,
                  icon: Icons.edit,
                  swatchColor: _inkColor,
                  semanticLabel: '文字颜色',
                  onTap: () => setState(() => _target = _ColorTarget.ink),
                ),
                const SizedBox(width: 8),
                _TargetToggle(
                  selected: _target == _ColorTarget.paper,
                  icon: Icons.notes,
                  swatchColor: _paperColor,
                  semanticLabel: '纸张颜色',
                  onTap: () => setState(() => _target = _ColorTarget.paper),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: _applyInkToWholeLetter ? '整信同色' : '单字独立笔色',
                  child: GestureDetector(
                    key: AppKeys.colorScopeToggle,
                    onTap: () {
                      setState(
                        () => _applyInkToWholeLetter = !_applyInkToWholeLetter,
                      );
                      _emit();
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: !_applyInkToWholeLetter
                            ? AppPalette.accent
                            : AppPalette.appBackground,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: !_applyInkToWholeLetter
                              ? AppPalette.accent
                              : AppPalette.border,
                        ),
                      ),
                      child: Icon(
                        _applyInkToWholeLetter
                            ? Icons.format_color_fill
                            : Icons.brush,
                        size: 18,
                        color: !_applyInkToWholeLetter
                            ? AppPalette.surface
                            : AppPalette.iconPrimary,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                _MiniStationeryPreview(
                  paperColor: _paperColor,
                  inkColor: _inkColor,
                  paperStyle: _paperStyle,
                  strokeWidth: _strokeWidth,
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Curated flat solid color presets.
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: presets.map((Color c) {
                final bool selected = c.toARGB32() == _activeColor.toARGB32();
                return GestureDetector(
                  key: _target == _ColorTarget.ink
                      ? AppKeys.inkSwatch(c.toARGB32())
                      : AppKeys.paperSwatch(c.toARGB32()),
                  onTap: () => _updateActiveColor(c),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? AppPalette.iconPrimary
                            : AppPalette.border,
                        width: selected ? 2.5 : 1.0,
                      ),
                    ),
                    child: selected
                        ? Icon(
                            Icons.check,
                            size: 15,
                            color: AppPalette.foregroundFor(c),
                          )
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),

            // Flat RGB sliders.
            _FlatChannelSlider(
              label: 'R',
              value: r,
              activeColor: const Color(0xFFB83B32),
              onChanged: (int v) =>
                  _updateActiveColor(Color.fromARGB(255, v, g, b)),
            ),
            _FlatChannelSlider(
              label: 'G',
              value: g,
              activeColor: const Color(0xFF2D6A4F),
              onChanged: (int v) =>
                  _updateActiveColor(Color.fromARGB(255, r, v, b)),
            ),
            _FlatChannelSlider(
              label: 'B',
              value: b,
              activeColor: const Color(0xFF2B59C3),
              onChanged: (int v) =>
                  _updateActiveColor(Color.fromARGB(255, r, g, v)),
            ),
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 12),

            // Paper ruling style (4) + Pen width (3) + Line spacing (3).
            Row(
              children: <Widget>[
                // 4 Paper Styles.
                for (final PaperStyle style in PaperStyle.values) ...<Widget>[
                  _PaperStyleButton(
                    key: AppKeys.paperStyleOption(style.name),
                    style: style,
                    selected: _paperStyle == style,
                    onTap: () {
                      setState(() => _paperStyle = style);
                      _emit();
                    },
                  ),
                  const SizedBox(width: 6),
                ],
                const Spacer(),
                // 3 Pen Thickness Dots.
                for (int i = 0;
                    i < ColorSwatchSheet.strokeWidthPresets.length;
                    i++) ...<Widget>[
                  _DotSizeButton(
                    key: AppKeys.strokeWidthOption(i),
                    dotRadius: 3.0 + i * 2.2,
                    selected: (_strokeWidth -
                                ColorSwatchSheet.strokeWidthPresets[i])
                            .abs() <
                        0.2,
                    semanticLabel: '笔粗细${i + 1}',
                    onTap: () {
                      setState(
                        () => _strokeWidth =
                            ColorSwatchSheet.strokeWidthPresets[i],
                      );
                      _emit();
                    },
                  ),
                  const SizedBox(width: 4),
                ],
                const SizedBox(width: 6),
                // 3 Line Spacing Icons.
                for (int i = 0;
                    i < ColorSwatchSheet.lineSpacingPresets.length;
                    i++) ...<Widget>[
                  _SpacingButton(
                    key: AppKeys.lineSpacingOption(i),
                    gap: 2.2 + i * 2.0,
                    selected: (_lineSpacingScale -
                                ColorSwatchSheet.lineSpacingPresets[i])
                            .abs() <
                        0.05,
                    semanticLabel: '行距${i + 1}',
                    onTap: () {
                      setState(
                        () => _lineSpacingScale =
                            ColorSwatchSheet.lineSpacingPresets[i],
                      );
                      _emit();
                    },
                  ),
                  if (i < ColorSwatchSheet.lineSpacingPresets.length - 1)
                    const SizedBox(width: 4),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PaperStyleButton extends StatelessWidget {
  const _PaperStyleButton({
    super.key,
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final PaperStyle style;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon => switch (style) {
        PaperStyle.lined => Icons.view_headline,
        PaperStyle.grid => Icons.grid_on,
        PaperStyle.vertical => Icons.view_week_outlined,
        PaperStyle.dot => Icons.apps,
      };

  String get _label => switch (style) {
        PaperStyle.lined => '横格纸',
        PaperStyle.grid => '方格稿纸',
        PaperStyle.vertical => '竖排信笺',
        PaperStyle.dot => '点阵纸',
      };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: _label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: selected ? AppPalette.accent : AppPalette.appBackground,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? AppPalette.accent : AppPalette.border,
            ),
          ),
          child: Icon(
            _icon,
            size: 17,
            color: selected ? AppPalette.surface : AppPalette.iconPrimary,
          ),
        ),
      ),
    );
  }
}

class _DotSizeButton extends StatelessWidget {
  const _DotSizeButton({
    super.key,
    required this.dotRadius,
    required this.selected,
    required this.semanticLabel,
    required this.onTap,
  });

  final double dotRadius;
  final bool selected;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 30,
          height: 34,
          decoration: BoxDecoration(
            color: selected ? AppPalette.appBackground : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? AppPalette.iconPrimary : AppPalette.border,
            ),
          ),
          alignment: Alignment.center,
          child: Container(
            width: dotRadius * 2,
            height: dotRadius * 2,
            decoration: const BoxDecoration(
              color: AppPalette.iconPrimary,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _SpacingButton extends StatelessWidget {
  const _SpacingButton({
    super.key,
    required this.gap,
    required this.selected,
    required this.semanticLabel,
    required this.onTap,
  });

  final double gap;
  final bool selected;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 28,
          height: 34,
          decoration: BoxDecoration(
            color: selected ? AppPalette.appBackground : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? AppPalette.iconPrimary : AppPalette.border,
            ),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(width: 14, height: 1.5, color: AppPalette.iconPrimary),
              SizedBox(height: gap),
              Container(width: 14, height: 1.5, color: AppPalette.iconPrimary),
              SizedBox(height: gap),
              Container(width: 14, height: 1.5, color: AppPalette.iconPrimary),
            ],
          ),
        ),
      ),
    );
  }
}

class _TargetToggle extends StatelessWidget {
  const _TargetToggle({
    required this.selected,
    required this.icon,
    required this.swatchColor,
    required this.semanticLabel,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final Color swatchColor;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? AppPalette.appBackground : AppPalette.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AppPalette.iconPrimary : AppPalette.border,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 17, color: AppPalette.iconPrimary),
              const SizedBox(width: 7),
              Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  color: swatchColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppPalette.border),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStationeryPreview extends StatelessWidget {
  const _MiniStationeryPreview({
    required this.paperColor,
    required this.inkColor,
    required this.paperStyle,
    required this.strokeWidth,
  });

  final Color paperColor;
  final Color inkColor;
  final PaperStyle paperStyle;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 78,
      height: 40,
      decoration: BoxDecoration(
        color: paperColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppPalette.border),
      ),
      child: CustomPaint(
        painter: _MiniSwatchPainter(
          paperColor: paperColor,
          inkColor: inkColor,
          paperStyle: paperStyle,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}

class _MiniSwatchPainter extends CustomPainter {
  const _MiniSwatchPainter({
    required this.paperColor,
    required this.inkColor,
    required this.paperStyle,
    required this.strokeWidth,
  });

  final Color paperColor;
  final Color inkColor;
  final PaperStyle paperStyle;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint line = Paint()
      ..color = AppPalette.ruledLineColor(paperColor)
      ..strokeWidth = 1.0;

    switch (paperStyle) {
      case PaperStyle.lined:
        canvas.drawLine(
          Offset(0, size.height * 0.36),
          Offset(size.width, size.height * 0.36),
          line,
        );
        canvas.drawLine(
          Offset(0, size.height * 0.72),
          Offset(size.width, size.height * 0.72),
          line,
        );
        break;
      case PaperStyle.grid:
        for (int i = 1; i <= 3; i++) {
          final double x = size.width * (i / 4);
          canvas.drawLine(Offset(x, 4), Offset(x, size.height - 4), line);
        }
        canvas.drawLine(
          Offset(4, size.height * 0.5),
          Offset(size.width - 4, size.height * 0.5),
          line,
        );
        break;
      case PaperStyle.vertical:
        for (int i = 1; i <= 3; i++) {
          final double x = size.width * (i / 4);
          canvas.drawLine(Offset(x, 2), Offset(x, size.height - 2), line);
        }
        break;
      case PaperStyle.dot:
        final Paint dot = Paint()..color = AppPalette.ruledLineColor(paperColor);
        for (double y = 10; y < size.height; y += 10) {
          for (double x = 10; x < size.width; x += 12) {
            canvas.drawCircle(Offset(x, y), 1.0, dot);
          }
        }
        break;
    }

    final Paint ink = Paint()
      ..color = inkColor
      ..strokeWidth = (strokeWidth * 0.85).clamp(1.4, 3.4)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final Path wave = Path()
      ..moveTo(14, size.height * 0.62)
      ..quadraticBezierTo(26, size.height * 0.28, 38, size.height * 0.58)
      ..quadraticBezierTo(50, size.height * 0.80, 64, size.height * 0.42);
    canvas.drawPath(wave, ink);
  }

  @override
  bool shouldRepaint(covariant _MiniSwatchPainter oldDelegate) =>
      oldDelegate.paperColor != paperColor ||
      oldDelegate.inkColor != inkColor ||
      oldDelegate.paperStyle != paperStyle ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _FlatChannelSlider extends StatelessWidget {
  const _FlatChannelSlider({
    required this.label,
    required this.value,
    required this.activeColor,
    required this.onChanged,
  });

  final String label;
  final int value;
  final Color activeColor;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 18,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppPalette.iconMuted,
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 3,
                activeTrackColor: activeColor,
                inactiveTrackColor: AppPalette.border,
                thumbColor: activeColor,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              ),
              child: Slider(
                min: 0,
                max: 255,
                value: value.toDouble(),
                onChanged: (double v) => onChanged(v.round()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
