import 'dart:convert';

import 'package:handwritten_letter/core/theme/app_palette.dart';

/// Paper ruling / grid style (all rendered with flat solid lines).
enum PaperStyle {
  lined,
  grid,
  vertical,
  dot,
}

/// Optional red cinnabar seal stamped at the end of a letter.
class LetterSeal {
  const LetterSeal({
    this.enabled = false,
    this.text = '信',
    this.colorValue = 0xFFB83B32,
    this.isRound = false,
  });

  final bool enabled;
  final String text;
  final int colorValue;
  final bool isRound;

  LetterSeal copyWith({
    bool? enabled,
    String? text,
    int? colorValue,
    bool? isRound,
  }) {
    return LetterSeal(
      enabled: enabled ?? this.enabled,
      text: text ?? this.text,
      colorValue: colorValue ?? this.colorValue,
      isRound: isRound ?? this.isRound,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'text': text,
        'color': colorValue,
        'round': isRound,
      };

  factory LetterSeal.fromJson(Map<String, dynamic> json) {
    return LetterSeal(
      enabled: json['enabled'] as bool? ?? false,
      text: (json['text'] as String? ?? '信').trim(),
      colorValue: (json['color'] as num?)?.toInt() ?? 0xFFB83B32,
      isRound: json['round'] as bool? ?? false,
    );
  }
}

/// A single sampled point inside a normalized glyph box [0..1] x [0..1].
class StrokePoint {
  const StrokePoint({
    required this.x,
    required this.y,
    required this.tMs,
    this.w = 1.0,
  });

  final double x;
  final double y;

  /// Relative timestamp in milliseconds from the start of the glyph.
  final int tMs;

  /// Calligraphic width multiplier derived from pen velocity (0.45..1.45).
  final double w;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'x': double.parse(x.toStringAsFixed(4)),
        'y': double.parse(y.toStringAsFixed(4)),
        't': tMs,
        if ((w - 1.0).abs() > 0.01) 'w': double.parse(w.toStringAsFixed(3)),
      };

  factory StrokePoint.fromJson(Map<String, dynamic> json) {
    return StrokePoint(
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      tMs: (json['t'] as num?)?.toInt() ?? 0,
      w: (json['w'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

/// A continuous pen-down stroke within a single handwritten character.
class GlyphStroke {
  const GlyphStroke({required this.points});

  final List<StrokePoint> points;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'points': points.map((p) => p.toJson()).toList(),
      };

  factory GlyphStroke.fromJson(Map<String, dynamic> json) {
    final List<dynamic> raw = json['points'] as List<dynamic>? ?? const [];
    return GlyphStroke(
      points: raw
          .map((e) => StrokePoint.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

enum LetterEntryType { glyph, space, newline }

/// A single unit on the paper: a handwritten character, space, or newline.
class LetterEntry {
  const LetterEntry({
    required this.id,
    required this.type,
    this.strokes = const <GlyphStroke>[],
    this.widthRatio = 1.0,
    this.heightRatio = 1.0,
    this.verticalOffsetRatio = 0.0,
    this.inkColorValue,
  });

  final String id;
  final LetterEntryType type;

  /// Normalized strokes in [0..1] x [0..1] within the glyph's own box.
  final List<GlyphStroke> strokes;

  /// Advance width relative to the standard square glyph cell (e.g. 0.45..1.15).
  final double widthRatio;

  /// Visual height relative to the standard glyph cell (e.g. 0.25..1.0).
  final double heightRatio;

  /// Vertical position ratio inside the line cell (0 = top, 1 = bottom).
  final double verticalOffsetRatio;

  /// Optional per-glyph ink color override (null inherits project.inkColorValue).
  final int? inkColorValue;

  factory LetterEntry.space(String id) => LetterEntry(
        id: id,
        type: LetterEntryType.space,
        widthRatio: 0.55,
      );

  factory LetterEntry.newline(String id) => LetterEntry(
        id: id,
        type: LetterEntryType.newline,
        widthRatio: 0.0,
      );

  LetterEntry copyWith({
    int? inkColorValue,
    bool clearInkColor = false,
  }) {
    return LetterEntry(
      id: id,
      type: type,
      strokes: strokes,
      widthRatio: widthRatio,
      heightRatio: heightRatio,
      verticalOffsetRatio: verticalOffsetRatio,
      inkColorValue: clearInkColor ? null : (inkColorValue ?? this.inkColorValue),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type.name,
        if (strokes.isNotEmpty)
          'strokes': strokes.map((s) => s.toJson()).toList(),
        'w': double.parse(widthRatio.toStringAsFixed(4)),
        'h': double.parse(heightRatio.toStringAsFixed(4)),
        'vy': double.parse(verticalOffsetRatio.toStringAsFixed(4)),
        if (inkColorValue != null) 'ink': inkColorValue,
      };

  factory LetterEntry.fromJson(Map<String, dynamic> json) {
    final String typeName = json['type'] as String? ?? 'glyph';
    final LetterEntryType parsedType = LetterEntryType.values.firstWhere(
      (e) => e.name == typeName,
      orElse: () => LetterEntryType.glyph,
    );
    final List<dynamic> rawStrokes =
        json['strokes'] as List<dynamic>? ?? const [];
    return LetterEntry(
      id: json['id'] as String,
      type: parsedType,
      strokes: rawStrokes
          .map((e) => GlyphStroke.fromJson(e as Map<String, dynamic>))
          .toList(),
      widthRatio: (json['w'] as num?)?.toDouble() ?? 1.0,
      heightRatio: (json['h'] as num?)?.toDouble() ?? 1.0,
      verticalOffsetRatio: (json['vy'] as num?)?.toDouble() ?? 0.0,
      inkColorValue: (json['ink'] as num?)?.toInt(),
    );
  }
}

/// Persisted handwritten letter project (schemaVersion 2, backward compatible with v1).
class LetterProject {
  const LetterProject({
    required this.id,
    required this.title,
    required this.paperColorValue,
    required this.inkColorValue,
    required this.entries,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.strokeWidth = 2.6,
    this.lineSpacingScale = 1.0,
    this.paperStyle = PaperStyle.lined,
    this.seal = const LetterSeal(),
  });

  final String id;
  final String title;
  final int paperColorValue;
  final int inkColorValue;
  final List<LetterEntry> entries;
  final int createdAtMs;
  final int updatedAtMs;
  final double strokeWidth;
  final double lineSpacingScale;
  final PaperStyle paperStyle;
  final LetterSeal seal;

  factory LetterProject.create({
    required String id,
    required String title,
    int? nowMs,
  }) {
    final int ts = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return LetterProject(
      id: id,
      title: title,
      paperColorValue: AppPalette.defaultPaperColorValue,
      inkColorValue: AppPalette.defaultInkColorValue,
      entries: const <LetterEntry>[],
      createdAtMs: ts,
      updatedAtMs: ts,
    );
  }

  LetterProject copyWith({
    String? id,
    String? title,
    int? paperColorValue,
    int? inkColorValue,
    List<LetterEntry>? entries,
    int? updatedAtMs,
    double? strokeWidth,
    double? lineSpacingScale,
    PaperStyle? paperStyle,
    LetterSeal? seal,
  }) {
    return LetterProject(
      id: id ?? this.id,
      title: title ?? this.title,
      paperColorValue: paperColorValue ?? this.paperColorValue,
      inkColorValue: inkColorValue ?? this.inkColorValue,
      entries: entries ?? this.entries,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      lineSpacingScale: lineSpacingScale ?? this.lineSpacingScale,
      paperStyle: paperStyle ?? this.paperStyle,
      seal: seal ?? this.seal,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': 2,
        'id': id,
        'title': title,
        'paperColor': paperColorValue,
        'inkColor': inkColorValue,
        'strokeWidth': strokeWidth,
        'lineSpacingScale': lineSpacingScale,
        'paperStyle': paperStyle.name,
        'seal': seal.toJson(),
        'createdAtMs': createdAtMs,
        'updatedAtMs': updatedAtMs,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  String toJsonString() => jsonEncode(toJson());

  factory LetterProject.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawEntries =
        json['entries'] as List<dynamic>? ?? const [];
    final String styleName = json['paperStyle'] as String? ?? 'lined';
    final PaperStyle parsedStyle = PaperStyle.values.firstWhere(
      (s) => s.name == styleName,
      orElse: () => PaperStyle.lined,
    );
    final Map<String, dynamic>? sealJson =
        json['seal'] as Map<String, dynamic>?;

    return LetterProject(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      paperColorValue:
          (json['paperColor'] as num?)?.toInt() ??
          AppPalette.defaultPaperColorValue,
      inkColorValue:
          (json['inkColor'] as num?)?.toInt() ??
          AppPalette.defaultInkColorValue,
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.6,
      lineSpacingScale:
          (json['lineSpacingScale'] as num?)?.toDouble() ?? 1.0,
      paperStyle: parsedStyle,
      seal: sealJson != null ? LetterSeal.fromJson(sealJson) : const LetterSeal(),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      entries: rawEntries
          .map((e) => LetterEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  factory LetterProject.fromJsonString(String raw) =>
      LetterProject.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
