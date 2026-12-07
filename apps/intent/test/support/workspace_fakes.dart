import 'package:intent/features/planning/data/workspace_repository.dart';
import 'package:intent/features/planning/domain/workspace.dart';

class MemoryWorkspaceRepository implements WorkspaceRepository {
  IntentWorkspace? saved;
  Object? readError;
  Object? writeError;
  int writes = 0;

  @override
  Future<IntentWorkspace?> read() async {
    if (readError case final error?) throw error;
    return saved;
  }

  @override
  Future<void> write(IntentWorkspace workspace) async {
    writes++;
    if (writeError case final error?) throw error;
    saved = workspace;
  }
}
