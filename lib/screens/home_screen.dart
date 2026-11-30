import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/keys.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/engine/paper_layout_engine.dart';
import 'package:handwritten_letter/models/letter_project.dart';
import 'package:handwritten_letter/screens/editor_screen.dart';
import 'package:handwritten_letter/services/project_repository.dart';
import 'package:handwritten_letter/widgets/lined_paper_painter.dart';
import 'package:handwritten_letter/widgets/project_card.dart';

/// Home screen: choose an existing letter project or create a new one.
/// Zero taglines, zero hint texts, zero secondary labels.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repository,
  });

  final ProjectRepository repository;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<LetterProject> _projects = <LetterProject>[];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadProjects();
  }

  Future<void> _loadProjects() async {
    final List<LetterProject> list = await widget.repository.loadAll();
    if (!mounted) return;
    setState(() {
      _projects = list;
      _loaded = true;
    });
  }

  Future<void> _createProject() async {
    final String id = DateTime.now().microsecondsSinceEpoch.toString();
    final LetterProject project = LetterProject.create(
      id: id,
      title: '信 ${_projects.length + 1}',
    );
    await widget.repository.save(project);
    if (!mounted) return;
    await _openEditor(project);
  }

  Future<void> _openEditor(LetterProject project) async {
    await Navigator.of(context).push<LetterProject>(
      MaterialPageRoute<LetterProject>(
        builder: (_) => EditorScreen(
          initialProject: project,
          repository: widget.repository,
        ),
      ),
    );
    await _loadProjects();
  }

  Future<void> _deleteProject(LetterProject project) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppPalette.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppPalette.border),
          ),
          title: Text(
            project.title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppPalette.iconPrimary,
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(
                '取消',
                style: TextStyle(color: AppPalette.iconMuted),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(
                '删除',
                style: TextStyle(
                  color: AppPalette.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await widget.repository.delete(project.id);
      await _loadProjects();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.appBackground,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset(
                'assets/images/logo.png',
                width: 28,
                height: 28,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              '手写信',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        top: false,
        child: !_loaded
            ? const SizedBox.shrink()
            : GridView.builder(
                key: AppKeys.homeProjectGrid,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: 0.72,
                ),
                itemCount: _projects.length + 1,
                itemBuilder: (BuildContext context, int index) {
                  if (index == 0) {
                    return _CreateLetterCard(onTap: _createProject);
                  }
                  final LetterProject project = _projects[index - 1];
                  return ProjectCard(
                    project: project,
                    onTap: () => _openEditor(project),
                    onDelete: () => _deleteProject(project),
                  );
                },
              ),
      ),
    );
  }
}

/// Self-evident "+" card shaped like a blank lined sheet. Zero hint text.
class _CreateLetterCard extends StatelessWidget {
  const _CreateLetterCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const Color blankPaper = Color(AppPalette.defaultPaperColorValue);

    return Semantics(
      button: true,
      label: '新建手写信',
      child: GestureDetector(
        key: AppKeys.homeCreateCard,
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: blankPaper,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppPalette.border, width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints box) {
                  final PaperMetrics metrics = PaperMetrics.forWidth(
                    box.maxWidth,
                    minLines: 8,
                  );
                  final PaperLayoutResult layout = PaperLayoutEngine.layout(
                    entries: const <LetterEntry>[],
                    metrics: metrics,
                  );
                  return CustomPaint(
                    painter: LinedPaperPainter(
                      layout: layout,
                      paperColor: blankPaper,
                      inkColor: const Color(AppPalette.defaultInkColorValue),
                      strokeWidth: 1.6,
                    ),
                  );
                },
              ),
              Center(
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppPalette.accent,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.add,
                    size: 28,
                    color: AppPalette.surface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
