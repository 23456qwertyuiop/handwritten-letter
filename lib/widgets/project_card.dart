import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/keys.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/widgets/lined_paper_painter.dart';

/// Miniature stationery thumbnail card for the project grid.
/// Zero secondary labels, zero counts, zero dates.
class ProjectCard extends StatelessWidget {
  const ProjectCard({
    super.key,
    required this.project,
    required this.onTap,
    required this.onDelete,
  });

  final LetterProject project;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final Color paperColor = Color(project.paperColorValue);
    final Color inkColor = Color(project.inkColorValue);

    return GestureDetector(
      key: AppKeys.projectCard(project.id),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppPalette.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppPalette.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints box) {
                      final PaperMetrics metrics = PaperMetrics.forWidth(
                        box.maxWidth,
                        style: project.paperStyle,
                        lineSpacingScale: project.lineSpacingScale,
                        minLines: 7,
                      );
                      final PaperLayoutResult layout = PaperLayoutEngine.layout(
                        entries: project.entries,
                        metrics: metrics,
                      );
                      return ClipRect(
                        child: CustomPaint(
                          painter: LinedPaperPainter(
                            layout: layout,
                            paperColor: paperColor,
                            inkColor: inkColor,
                            strokeWidth: (project.strokeWidth * 0.55)
                                .clamp(1.0, 2.2),
                            seal: project.seal,
                          ),
                        ),
                      );
                    },
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Semantics(
                      button: true,
                      label: '删除${project.title}',
                      child: GestureDetector(
                        key: AppKeys.projectDeleteButton(project.id),
                        onTap: onDelete,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: paperColor.withValues(alpha: 0.88),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppPalette.ruledLineColor(paperColor),
                            ),
                          ),
                          child: Icon(
                            Icons.close,
                            size: 14,
                            color: AppPalette.foregroundFor(paperColor),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: const BoxDecoration(
                color: AppPalette.surface,
                border: Border(top: BorderSide(color: AppPalette.border)),
              ),
              alignment: Alignment.centerLeft,
              child: Text(
                project.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppPalette.iconPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
