import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handwritten_letter/core/keys.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/main.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/services/project_repository.dart';

void main() {
  testWidgets(
      'create project, handwrite glyph, switch paper style, enable seal, open export',
      (WidgetTester tester) async {
    final InMemoryProjectRepository repo = InMemoryProjectRepository();
    await tester.pumpWidget(HandwrittenLetterApp(repository: repo));
    await tester.pumpAndSettle();

    // 1. Home screen displays "+" create card and JSON import button.
    expect(find.byKey(AppKeys.homeCreateCard), findsOneWidget);
    expect(find.byKey(AppKeys.homeImportButton), findsOneWidget);

    // 2. Tap "+" to create a new letter project and open EditorScreen.
    await tester.tap(find.byKey(AppKeys.homeCreateCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(AppKeys.editorLinedPaper), findsOneWidget);
    expect(find.byKey(AppKeys.editorHandwritingPad), findsOneWidget);

    // 3. Draw a stroke on the lower handwriting pad and commit immediately.
    final Finder padFinder = find.byKey(AppKeys.editorHandwritingPad);
    final Offset padCenter = tester.getCenter(padFinder);
    final TestGesture gesture =
        await tester.startGesture(padCenter - const Offset(30, 30));
    await gesture.moveTo(padCenter + const Offset(30, 30));
    await gesture.up();
    await tester.pump();

    await tester.tap(find.byKey(AppKeys.actionCommit));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 400));

    final List<LetterProject> saved = await repo.loadAll();
    expect(saved.length, 1);
    expect(saved.first.entries.length, 1);

    // 4. Open color/style sheet, pick ink color & switch to grid paper.
    await tester.tap(find.byKey(AppKeys.editorColorButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(AppKeys.colorSheet), findsOneWidget);

    final Color targetInk = AppPalette.inkPresets[4]; // 朱砂红
    await tester.tap(find.byKey(AppKeys.inkSwatch(targetInk.toARGB32())));
    await tester.tap(find.byKey(AppKeys.paperStyleOption(PaperStyle.grid.name)));
    await tester.pump();

    final List<LetterProject> afterStyle = await repo.loadAll();
    expect(afterStyle.first.inkColorValue, targetInk.toARGB32());
    expect(afterStyle.first.paperStyle, PaperStyle.grid);

    // Dismiss bottom sheet.
    Navigator.of(tester.element(find.byKey(AppKeys.colorSheet))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 5. Open seal sheet and enable red seal.
    await tester.tap(find.byKey(AppKeys.editorSealButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(AppKeys.sealSheet), findsOneWidget);

    await tester.tap(find.byKey(AppKeys.sealToggle));
    await tester.pump();

    final List<LetterProject> afterSeal = await repo.loadAll();
    expect(afterSeal.first.seal.enabled, isTrue);

    Navigator.of(tester.element(find.byKey(AppKeys.sealSheet))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 6. Open ExportPreviewScreen and verify aspect/rhythm/sound/PNG/MP4 controls.
    await tester.tap(find.byKey(AppKeys.editorExportButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(AppKeys.exportAspectToggle), findsOneWidget);
    expect(find.byKey(AppKeys.exportRhythmToggle), findsOneWidget);
    expect(find.byKey(AppKeys.exportSoundToggle), findsOneWidget);
    expect(find.byKey(AppKeys.exportPngButton), findsOneWidget);
    expect(find.byKey(AppKeys.exportRenderButton), findsOneWidget);
  });
}
