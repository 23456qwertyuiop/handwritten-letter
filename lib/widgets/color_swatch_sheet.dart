import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/keys.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';

/// Flat bottom sheet for customizing solid ink color & solid lined-paper color.
/// Strictly zero gradients, zero hint texts, zero secondary labels.
class ColorSwatchSheet extends StatefulWidget {
  const ColorSwatchSheet({
    super.key,
    required this.initialPaperColor,
    required this.initialInkColor,
    required this.onChanged,
  });

  final Color initialPaperColor;
  final Color initialInkColor;
  final void Function(Color paperColor, Color inkColor) onChanged;

  @override
  State<ColorSwatchSheet> createState() => _ColorSwatchSheetState();
}

enum _ColorTarget { ink, paper }

class _ColorSwatchSheetState extends State<ColorSwatchSheet> {
  late Color _paperColor;
  late Color _inkColor;
  _ColorTarget _target = _ColorTarget.ink;

  @override
  void initState() {
    super.initState();
    _paperColor = widget.initialPaperColor;
    _inkColor = widget.initialInkColor;
  }

  Color get _activeColor =>
      _target == _ColorTarget.ink ? _inkColor : _paperColor;

  void _updateActiveColor(Color color) {
    setState(() {
      if (_target == _ColorTarget.ink) {
        _inkColor = color;
      } else {
        _paperColor = color;
      }
    });
    widget.onChanged(_paperColor, _inkColor);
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
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // Top mode switcher: Ink vs Paper + Live miniature lined-paper swatch.
            Row(
              children: <Widget>[
                _TargetToggle(
                  selected: _target == _ColorTarget.ink,
                  icon: Icons.edit,
                  swatchColor: _inkColor,
                  semanticLabel: '文字颜色',
                  onTap: () => setState(() => _target = _ColorTarget.ink),
                ),
                const SizedBox(width: 10),
                _TargetToggle(
                  selected: _target == _ColorTarget.paper,
                  icon: Icons.notes,
                  swatchColor: _paperColor,
                  semanticLabel: '横格纸颜色',
                  onTap: () => setState(() => _target = _ColorTarget.paper),
                ),
                const Spacer(),
                _MiniStationeryPreview(
                  paperColor: _paperColor,
                  inkColor: _inkColor,
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Curated flat solid presets.
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: presets.map((Color c) {
                final bool selected = c.toARGB32() == _activeColor.toARGB32();
                return GestureDetector(
                  key: _target == _ColorTarget.ink
                      ? AppKeys.inkSwatch(c.toARGB32())
                      : AppKeys.paperSwatch(c.toARGB32()),
                  onTap: () => _updateActiveColor(c),
                  child: Container(
                    width: 34,
                    height: 34,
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
                            size: 16,
                            color: AppPalette.foregroundFor(c),
                          )
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            // Flat RGB sliders for arbitrary solid color customization.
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
          ],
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
          padding: const EdgeInsets.symmetric(horizontal: 12),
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
              Icon(icon, size: 18, color: AppPalette.iconPrimary),
              const SizedBox(width: 8),
              Container(
                width: 16,
                height: 16,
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
  });

  final Color paperColor;
  final Color inkColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 84,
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
        ),
      ),
    );
  }
}

class _MiniSwatchPainter extends CustomPainter {
  const _MiniSwatchPainter({
    required this.paperColor,
    required this.inkColor,
  });

  final Color paperColor;
  final Color inkColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint line = Paint()
      ..color = AppPalette.ruledLineColor(paperColor)
      ..strokeWidth = 1.0;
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

    final Paint ink = Paint()
      ..color = inkColor
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final Path wave = Path()
      ..moveTo(16, size.height * 0.62)
      ..quadraticBezierTo(28, size.height * 0.28, 40, size.height * 0.58)
      ..quadraticBezierTo(52, size.height * 0.80, 66, size.height * 0.42);
    canvas.drawPath(wave, ink);
  }

  @override
  bool shouldRepaint(covariant _MiniSwatchPainter oldDelegate) =>
      oldDelegate.paperColor != paperColor || oldDelegate.inkColor != inkColor;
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
      height: 36,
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
