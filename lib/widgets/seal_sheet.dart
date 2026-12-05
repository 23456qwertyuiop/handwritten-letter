import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/keys.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/models/letter_project.dart';

/// Flat bottom sheet for configuring the optional end-of-letter red seal.
/// Zero gradients, zero hint texts, zero secondary labels.
class SealSheet extends StatefulWidget {
  const SealSheet({
    super.key,
    required this.initialSeal,
    required this.paperColor,
    required this.onChanged,
  });

  final LetterSeal initialSeal;
  final Color paperColor;
  final ValueChanged<LetterSeal> onChanged;

  static const List<Color> sealColorPresets = <Color>[
    Color(0xFFB83B32), // 朱砂红
    Color(0xFF8F1D1D), // 印泥深红
    Color(0xFF1F1E1C), // 墨印黑
    Color(0xFF1D3557), // 靛蓝印
  ];

  @override
  State<SealSheet> createState() => _SealSheetState();
}

class _SealSheetState extends State<SealSheet> {
  late LetterSeal _seal;
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _seal = widget.initialSeal;
    _textController = TextEditingController(text: _seal.text);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _update(LetterSeal next) {
    setState(() => _seal = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final Color sealColor = Color(_seal.colorValue);

    return SafeArea(
      key: AppKeys.sealSheet,
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          color: AppPalette.surface,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  // Live seal stamp preview.
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: widget.paperColor,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppPalette.border),
                    ),
                    alignment: Alignment.center,
                    child: Opacity(
                      opacity: _seal.enabled ? 1.0 : 0.25,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: _seal.isRound
                              ? BoxShape.circle
                              : BoxShape.rectangle,
                          borderRadius: _seal.isRound
                              ? null
                              : BorderRadius.circular(4),
                          border: Border.all(color: sealColor, width: 2),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _seal.text.isEmpty ? '信' : _seal.text,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            color: sealColor,
                            fontSize: _seal.text.length <= 1 ? 18 : 11,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // 1-4 character seal input.
                  Expanded(
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: AppPalette.appBackground,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppPalette.border),
                      ),
                      alignment: Alignment.centerLeft,
                      child: TextField(
                        key: AppKeys.sealTextField,
                        controller: _textController,
                        maxLength: 4,
                        onChanged: (String v) {
                          _update(_seal.copyWith(text: v, enabled: true));
                        },
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppPalette.iconPrimary,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          counterText: '',
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Square / Round shape toggle.
                  Semantics(
                    button: true,
                    label: _seal.isRound ? '圆印' : '方印',
                    child: GestureDetector(
                      key: AppKeys.sealShapeToggle,
                      onTap: () => _update(
                        _seal.copyWith(isRound: !_seal.isRound, enabled: true),
                      ),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppPalette.appBackground,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppPalette.border),
                        ),
                        child: Icon(
                          _seal.isRound
                              ? Icons.circle_outlined
                              : Icons.crop_square,
                          size: 20,
                          color: AppPalette.iconPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // On/Off Switch.
                  Switch(
                    key: AppKeys.sealToggle,
                    value: _seal.enabled,
                    activeThumbColor: AppPalette.surface,
                    activeTrackColor: sealColor,
                    onChanged: (bool v) => _update(_seal.copyWith(enabled: v)),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 4 flat seal color swatches.
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: SealSheet.sealColorPresets.map((Color c) {
                  final bool selected = c.toARGB32() == _seal.colorValue;
                  return Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: GestureDetector(
                      onTap: () => _update(
                        _seal.copyWith(
                          colorValue: c.toARGB32(),
                          enabled: true,
                        ),
                      ),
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
                            ? const Icon(
                                Icons.check,
                                size: 15,
                                color: Color(0xFFFAF8F4),
                              )
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
