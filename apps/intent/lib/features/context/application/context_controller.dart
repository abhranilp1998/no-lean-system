import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../domain/context_rules.dart';

final contextRulesProvider = Provider<ContextRulesController>(
  (ref) => ContextRulesController(
    ref.read(workspaceProvider),
    ref.read(sessionProvider),
  ),
);

class ContextRulesController {
  ContextRulesController(this.workspace, this.sessions);
  final WorkspaceController workspace;
  final SessionController sessions;
  Future<void> saveSchedule(ScheduleRule rule) async {
    await sessions.refresh();
    if (rule.enabled &&
        rule.apps.isNotEmpty &&
        sessions.device?.permissionsReady != true) {
      throw StateError(
        'Enable restriction access first, or save this schedule disabled.',
      );
    }
    await workspace.update(
      (current) => current.copyWith(
        schedules: [
          for (final item in current.schedules)
            if (item.id != rule.id) item,
          rule,
        ],
      ),
    );
    await sessions.sync();
  }

  Future<void> enableSchedule(ScheduleRule rule, bool enabled) =>
      saveSchedule(rule.change(enabled: enabled));
  Future<void> skipOccurrence(ScheduleRule rule) async {
    await sessions.refresh();
    final occurrence = rule.occurrence(sessions.localMoment);
    if (occurrence == null) {
      throw StateError('This occurrence is no longer active.');
    }
    await saveSchedule(rule.change(skippedDate: occurrence));
  }

  Future<void> deleteSchedule(String id) async {
    await workspace.update(
      (current) => current.copyWith(
        schedules: current.schedules.where((rule) => rule.id != id).toList(),
      ),
    );
    await sessions.sync();
  }

  Future<void> savePlace(SavedPlace place) => workspace.update(
    (current) => current.copyWith(
      places: [
        for (final item in current.places)
          if (item.id != place.id) item,
        place,
      ],
    ),
  );
  Future<void> deletePlace(String id) => workspace.update(
    (current) => current.copyWith(
      places: current.places.where((place) => place.id != id).toList(),
    ),
  );
  Future<void> setPlacesEnabled(bool enabled) => workspace.update(
    (current) => current.copyWith(placeSuggestionsEnabled: enabled),
  );
  String newId() => const Uuid().v4();
}
