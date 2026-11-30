import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:handwritten_letter/core/theme/app_palette.dart';
import 'package:handwritten_letter/screens/home_screen.dart';
import 'package:handwritten_letter/services/project_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]);
  }
  final ProjectRepository repository =
      kIsWeb ? InMemoryProjectRepository() : FileProjectRepository();
  runApp(HandwrittenLetterApp(repository: repository));
}

class HandwrittenLetterApp extends StatelessWidget {
  const HandwrittenLetterApp({
    super.key,
    required this.repository,
  });

  final ProjectRepository repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '手写信',
      debugShowCheckedModeBanner: false,
      theme: AppPalette.buildTheme(),
      home: HomeScreen(repository: repository),
    );
  }
}
