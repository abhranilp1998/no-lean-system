import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../domain/workspace.dart';

abstract interface class WorkspaceRepository {
  Future<IntentWorkspace?> read();
  Future<void> write(IntentWorkspace workspace);
}

/// Owned exclusively by Intent's Android sandbox. Reads never create files.
class FileWorkspaceRepository implements WorkspaceRepository {
  FileWorkspaceRepository({Future<Directory> Function()? supportDirectory})
    : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _supportDirectory;

  Future<File> _file(String name) async {
    final support = await _supportDirectory();
    return File('${support.path}/intent/$name');
  }

  @override
  Future<IntentWorkspace?> read() async {
    final current = await _file('workspace.json');
    if (!await current.exists()) return null;
    final decoded = jsonDecode(await current.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid workspace.');
    }
    // Damaged/future files remain untouched. Never fall back to stale state.
    return IntentWorkspace.fromJson(decoded);
  }

  Future<void> _replace(File target, String value) async {
    final staging = File('${target.path}.${const Uuid().v4()}.tmp');
    try {
      await staging.writeAsString(value, flush: true);
      if (await staging.readAsString() != value) {
        throw const FileSystemException('Workspace write verification failed.');
      }
      await staging.rename(target.path);
    } finally {
      if (await staging.exists()) await staging.delete();
    }
  }

  @override
  Future<void> write(IntentWorkspace workspace) async {
    final current = await _file('workspace.json');
    await current.parent.create(recursive: true);
    if (await current.exists()) {
      final original = await current.readAsString();
      final decoded = jsonDecode(original);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid current workspace.');
      }
      IntentWorkspace.fromJson(decoded);
      if ((decoded['version'] as int) < IntentWorkspace.schemaVersion) {
        final source = await _file(
          'legacy-v${decoded['version']}-${const Uuid().v5(Namespace.url.value, original)}.json',
        );
        if (!await source.exists()) await _replace(source, original);
      }
      await _replace(await _file('previous.json'), original);
    }
    await _replace(current, jsonEncode(workspace.toJson()));
  }
}
