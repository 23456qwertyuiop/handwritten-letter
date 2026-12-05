import 'package:flutter/foundation.dart';

/// Deterministic widget keys for AX (Agent Experience) and automated tests.
abstract final class AppKeys {
  // Home screen
  static const homeCreateCard = ValueKey<String>('home_create_card');
  static const homeProjectGrid = ValueKey<String>('home_project_grid');
  static const homeImportButton = ValueKey<String>('home_import_button');
  static ValueKey<String> projectCard(String id) =>
      ValueKey<String>('project_card_$id');
  static ValueKey<String> projectDeleteButton(String id) =>
      ValueKey<String>('project_delete_$id');

  // Editor screen
  static const editorBackButton = ValueKey<String>('editor_back_button');
  static const editorTitleField = ValueKey<String>('editor_title_field');
  static const editorColorButton = ValueKey<String>('editor_color_button');
  static const editorSealButton = ValueKey<String>('editor_seal_button');
  static const editorShareJsonButton =
      ValueKey<String>('editor_share_json_button');
  static const editorExportButton = ValueKey<String>('editor_export_button');
  static const editorLinedPaper = ValueKey<String>('editor_lined_paper');
  static const editorHandwritingPad =
      ValueKey<String>('editor_handwriting_pad');

  // Editor action bar
  static const actionClearPad = ValueKey<String>('action_clear_pad');
  static const actionSpace = ValueKey<String>('action_space');
  static const actionNewline = ValueKey<String>('action_newline');
  static const actionBackspace = ValueKey<String>('action_backspace');
  static const actionCommit = ValueKey<String>('action_commit');

  // Color & style customizer
  static const colorSheet = ValueKey<String>('color_sheet');
  static const colorScopeToggle = ValueKey<String>('color_scope_toggle');
  static ValueKey<String> inkSwatch(int argb) =>
      ValueKey<String>('ink_swatch_$argb');
  static ValueKey<String> paperSwatch(int argb) =>
      ValueKey<String>('paper_swatch_$argb');
  static ValueKey<String> paperStyleOption(String name) =>
      ValueKey<String>('paper_style_$name');
  static ValueKey<String> strokeWidthOption(int index) =>
      ValueKey<String>('stroke_width_$index');
  static ValueKey<String> lineSpacingOption(int index) =>
      ValueKey<String>('line_spacing_$index');

  // Seal sheet
  static const sealSheet = ValueKey<String>('seal_sheet');
  static const sealToggle = ValueKey<String>('seal_toggle');
  static const sealTextField = ValueKey<String>('seal_text_field');
  static const sealShapeToggle = ValueKey<String>('seal_shape_toggle');

  // Export screen
  static const exportPlayToggle = ValueKey<String>('export_play_toggle');
  static const exportSpeedToggle = ValueKey<String>('export_speed_toggle');
  static const exportRhythmToggle = ValueKey<String>('export_rhythm_toggle');
  static const exportAspectToggle = ValueKey<String>('export_aspect_toggle');
  static const exportSoundToggle = ValueKey<String>('export_sound_toggle');
  static const exportPngButton = ValueKey<String>('export_png_button');
  static const exportRenderButton = ValueKey<String>('export_render_button');
  static const exportShareButton = ValueKey<String>('export_share_button');
}
