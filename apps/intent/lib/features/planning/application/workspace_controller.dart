import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../demo/demo_workspace.dart';
import '../data/workspace_repository.dart';
import '../domain/workspace.dart';

final workspaceRepositoryProvider = Provider<WorkspaceRepository>(
  (ref) => FileWorkspaceRepository(),
);

final workspaceProvider = ChangeNotifierProvider<WorkspaceController>((ref) {
  return WorkspaceController(ref.watch(workspaceRepositoryProvider))..load();
});

enum WorkspaceStatus { loading, ready, unreadable, incompatible }

class WorkspaceController extends ChangeNotifier {
  WorkspaceController(this._repository, {String Function()? newId})
    : _newId = newId ?? const Uuid().v4;

  final WorkspaceRepository _repository;
  final String Function() _newId;
  IntentWorkspace _workspace = IntentWorkspace();
  final IntentWorkspace _demo = DemoWorkspace.create();
  WorkspaceStatus status = WorkspaceStatus.loading;
  bool _demoEnabled = false;
  bool get demoEnabled => _demoEnabled;
  IntentWorkspace get workspace => _demoEnabled ? _demo : _workspace;
  int _pendingWrites = 0;
  bool get isSaving => _pendingWrites > 0;
  Future<void> _writes = Future.value();
  bool _disposed = false;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    status = WorkspaceStatus.loading;
    _changed();
    try {
      _workspace = await _repository.read() ?? IntentWorkspace();
      status = WorkspaceStatus.ready;
    } on UnsupportedWorkspaceVersion {
      status = WorkspaceStatus.incompatible;
    } catch (_) {
      status = WorkspaceStatus.unreadable;
    }
    _changed();
  }

  void setDemo(bool enabled) {
    if (status != WorkspaceStatus.ready ||
        isSaving ||
        _workspace.activeSession != null ||
        _workspace.schedulesArmed) {
      return;
    }
    _demoEnabled = enabled;
    _changed();
  }

  Future<void> addIntention({
    required String title,
    required String reason,
    required int durationMinutes,
    required int sessionsPerWeek,
  }) {
    if (status != WorkspaceStatus.ready || _demoEnabled) {
      return Future.error(StateError('Your workspace is not editable.'));
    }
    return update((current) {
      final profile = FocusProfile(
        id: _newId(),
        name: title.trim(),
        durationMinutes: durationMinutes,
      );
      final goal = IntentGoal(
        id: _newId(),
        title: title.trim(),
        reason: reason.trim(),
        profileId: profile.id,
        sessionsPerWeek: sessionsPerWeek,
      );
      return current.copyWith(
        goals: [...current.goals, goal],
        profiles: [...current.profiles, profile],
      );
    });
  }

  Future<void> update(IntentWorkspace Function(IntentWorkspace) change) {
    if (status != WorkspaceStatus.ready || _demoEnabled) {
      return Future.error(StateError('Your workspace is not editable.'));
    }
    _pendingWrites++;
    _changed();
    final operation = _writes
        .then((_) async {
          final next = change(_workspace)
              .copyWith(revision: _workspace.revision + 1);
          await _repository.write(next);
          // Commit UI state only after persistence succeeds.
          _workspace = next;
        })
        .whenComplete(() {
          _pendingWrites--;
          _changed();
        });
    // A failed operation must not prevent subsequent retries.
    _writes = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
