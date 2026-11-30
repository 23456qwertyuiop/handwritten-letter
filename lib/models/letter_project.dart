import 'dart:convert';

import 'package:handwritten_letter/core/theme/app_palette.dart';

/// A single sampled point inside a normalized glyph box [0..1] x [0..1].
class StrokePoint {
  const StrokePoint({
    required this.x,
    required this.y,
    required this.tMs,
  });

  final double x;
  final double y;

  /// Relative timestamp in milliseconds from the start of the glyph.
  final int tMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'x': double.parse(x.toStringAsFixed(4)),
        'y': double.parse(y.toStringAsFixed(4)),
        't': tMs,
      };

  factory StrokePoint.fromJson(Map<String, dynamic> json) {
    return StrokePoint(
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      tMs: (json['t'] as num?)?.toInt() ?? 0,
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

/// A single unit on the lined paper: a handwritten character, space, or newline.
class LetterEntry {
  const LetterEntry({
    required this.id,
    required this.type,
    this.strokes = const <GlyphStroke>[],
    this.widthRatio = 1.0,
    this.heightRatio = 1.0,
    this.verticalOffsetRatio = 0.0,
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

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type.name,
        if (strokes.isNotEmpty)
          'strokes': strokes.map((s) => s.toJson()).toList(),
        'w': double.parse(widthRatio.toStringAsFixed(4)),
        'h': double.parse(heightRatio.toStringAsFixed(4)),
        'vy': double.parse(verticalOffsetRatio.toStringAsFixed(4)),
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
    );
  }
}

/// Persisted handwritten letter project.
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
  });

  final String id;
  final String title;
  final int paperColorValue;
  final int inkColorValue;
  final List<LetterEntry> entries;
  final int createdAtMs;
  final int updatedAtMs;
  final double strokeWidth;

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
    String? title,
    int? paperColorValue,
    int? inkColorValue,
    List<LetterEntry>? entries,
    int? updatedAtMs,
    double? strokeWidth,
  }) {
    return LetterProject(
      id: id,
      title: title ?? this.title,
      paperColorValue: paperColorValue ?? this.paperColorValue,
      inkColorValue: inkColorValue ?? this.inkColorValue,
      entries: entries ?? this.entries,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      strokeWidth: strokeWidth ?? this.strokeWidth,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': 1,
        'id': id,
        'title': title,
        'paperColor': paperColorValue,
        'inkColor': inkColorValue,
        'strokeWidth': strokeWidth,
        'createdAtMs': createdAtMs,
        'updatedAtMs': updatedAtMs,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  String toJsonString() => jsonEncode(toJson());

  factory LetterProject.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawEntries =
        json['entries'] as List<dynamic>? ?? const [];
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
