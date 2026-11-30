import 'dart:io';

import 'package:handwritten_letter/models/letter_project.dart';
import 'package:path_provider/path_provider.dart';

/// Persistence contract for letter projects.
abstract interface class ProjectRepository {
  Future<List<LetterProject>> loadAll();
  Future<void> save(LetterProject project);
  Future<void> delete(String id);
}

/// Local JSON file storage under `<ApplicationDocuments>/letters/`.
class FileProjectRepository implements ProjectRepository {
  FileProjectRepository({this.rootDirectory});

  final Directory? rootDirectory;

  Future<Directory> _lettersDir() async {
    final Directory base =
        rootDirectory ?? await getApplicationDocumentsDirectory();
    final Directory dir = Directory('${base.path}/letters');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  @override
  Future<List<LetterProject>> loadAll() async {
    final Directory dir = await _lettersDir();
    final List<LetterProject> projects = <LetterProject>[];
    await for (final FileSystemEntity entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final String raw = await entity.readAsString();
        projects.add(LetterProject.fromJsonString(raw));
      } catch (_) {
        // Ignore corrupted or partial files rather than crashing startup.
      }
    }
    projects.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return projects;
  }

  @override
  Future<void> save(LetterProject project) async {
    final Directory dir = await _lettersDir();
    final File target = File('${dir.path}/${project.id}.json');
    final File temp = File('${dir.path}/${project.id}.tmp');
    await temp.writeAsString(project.toJsonString(), flush: true);
    await temp.rename(target.path);
  }

  @override
  Future<void> delete(String id) async {
    final Directory dir = await _lettersDir();
    final File target = File('${dir.path}/$id.json');
    if (await target.exists()) {
      await target.delete();
    }
  }
}

/// In-memory repository for deterministic unit and widget testing.
class InMemoryProjectRepository implements ProjectRepository {
  InMemoryProjectRepository([List<LetterProject>? initial]) {
    if (initial != null) {
      for (final LetterProject project in initial) {
        _store[project.id] = project;
      }
    }
  }

  final Map<String, LetterProject> _store = <String, LetterProject>{};

  @override
  Future<List<LetterProject>> loadAll() async {
    final List<LetterProject> list = _store.values.toList()
      ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return list;
  }

  @override
  Future<void> save(LetterProject project) async {
    _store[project.id] = project;
  }

  @override
  Future<void> delete(String id) async {
    _store.remove(id);
  }
}
