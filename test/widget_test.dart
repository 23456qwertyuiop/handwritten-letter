import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handwritten_letter/core/keys.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/main.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/services/project_repository.dart';

void main() {
  testWidgets('create project, handwrite glyph, fly to paper, customize colors',
      (WidgetTester tester) async {
    final InMemoryProjectRepository repo = InMemoryProjectRepository();
    await tester.pumpWidget(HandwrittenLetterApp(repository: repo));
    await tester.pumpAndSettle();

    // 1. Home screen displays "+" create card.
    expect(find.byKey(AppKeys.homeCreateCard), findsOneWidget);

    // 2. Tap "+" to create a new letter project and open EditorScreen.
    await tester.tap(find.byKey(AppKeys.homeCreateCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(AppKeys.editorLinedPaper), findsOneWidget);
    expect(find.byKey(AppKeys.editorHandwritingPad), findsOneWidget);

    // 3. Draw a stroke on the lower handwriting pad.
    final Finder padFinder = find.byKey(AppKeys.editorHandwritingPad);
    final Offset padCenter = tester.getCenter(padFinder);
    final TestGesture gesture =
        await tester.startGesture(padCenter - const Offset(30, 30));
    await gesture.moveTo(padCenter + const Offset(30, 30));
    await gesture.up();
    await tester.pump();

    // 4. Tap commit action button to fly the glyph immediately to lined paper.
    await tester.tap(find.byKey(AppKeys.actionCommit));
    await tester.pump(const Duration(milliseconds: 120));
    // Complete the 380ms flying animation.
    await tester.pump(const Duration(milliseconds: 400));

    // Verify the glyph was persisted to the repository.
    final List<LetterProject> saved = await repo.loadAll();
    expect(saved.length, 1);
    expect(saved.first.entries.length, 1);
    expect(saved.first.entries.first.type, LetterEntryType.glyph);

    // 5. Open color sheet and pick a flat ink swatch.
    await tester.tap(find.byKey(AppKeys.editorColorButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(AppKeys.colorSheet), findsOneWidget);

    final Color targetInk = AppPalette.inkPresets[4]; // 朱砂红
    await tester.tap(find.byKey(AppKeys.inkSwatch(targetInk.toARGB32())));
    await tester.pump();

    final List<LetterProject> afterColor = await repo.loadAll();
    expect(afterColor.first.inkColorValue, targetInk.toARGB32());
  });
}
