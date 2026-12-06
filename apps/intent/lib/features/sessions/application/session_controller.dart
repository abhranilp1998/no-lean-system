import '../../context/domain/context_rules.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../planning/application/workspace_controller.dart';
import '../../planning/domain/workspace.dart';
import '../../restrictions/services/restriction_gateway.dart';
import '../domain/focus_session.dart';

final sessionProvider = ChangeNotifierProvider<SessionController>(
  (ref) => SessionController(
    ref.read(workspaceProvider),
    ref.read(restrictionGatewayProvider),
  ),
);

class SessionController extends ChangeNotifier {
  SessionController(this.workspace, this.gateway);
  final WorkspaceController workspace;
  final RestrictionGateway gateway;
  RestrictionStatus? device;
  String? protectionError;
  bool _refreshing = false;
  bool _disposed = false;
  Future<void> _syncs = Future.value();
  int _sentRevision = -1;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  ClockPoint? get now => device?.clock;
  FocusSession? get active => workspace.workspace.activeSession;
  LocalMoment get localMoment =>
      device?.local ??
      LocalMoment.fromDate(
        DateTime.fromMillisecondsSinceEpoch(
          device?.clock.utcMs ?? DateTime.now().millisecondsSinceEpoch,
        ),
      );
  bool get schedulesArmed => workspace.workspace.schedulesArmed;
  List<RestrictionOwner> get owners => device == null
      ? []
      : matchingOwners(
          schedules: workspace.workspace.schedules,
          local: localMoment,
          session: active,
          clock: device!.clock,
        );
  List<ScheduleRule> schedulesFor(String package) => workspace
      .workspace
      .schedules
      .where(
        (rule) =>
            rule.occurrence(localMoment) != null &&
            rule.apps.any((app) => app.packageName == package),
      )
      .toList();
  String get protectionLabel {
    if (owners.isEmpty && !schedulesArmed) {
      return 'Restrictions off';
    }
    if (device?.permissionsReady != true) {
      return 'Access needed · restrictions unavailable';
    }
    if (protectionError != null) return protectionError!;
    if (device?.healthy != true ||
        device!.revision != workspace.workspace.revision) {
      return 'Restrictions need attention';
    }
    return 'Restriction service responding';
  }

  Future<ClockPoint> _clock() async {
    device = await gateway.status();
    return device!.clock;
  }

  Future<void> refresh() async {
    if (_refreshing || workspace.status != WorkspaceStatus.ready) return;
    _refreshing = true;
    try {
      final clock = await _clock();
      final session = active;
      if (!workspace.demoEnabled &&
          session != null &&
          (!session.clockValid(clock) ||
              (session.state == FocusState.running &&
                  session.remainingAt(clock) == 0))) {
        await workspace.update((current) {
          final latest = current.activeSession;
          if (latest == null || latest.id != session.id) return current;
          final interrupted = !latest.clockValid(clock);
          return _replace(
            current,
            latest.change(
              state: interrupted ? FocusState.interrupted : FocusState.ended,
              accumulatedMs: interrupted
                  ? latest.accumulatedMs
                  : latest.elapsedAt(clock),
              endedUtcMs: clock.utcMs,
              endReason: interrupted ? 'deviceRestart' : 'timerElapsed',
            ),
          );
        });
      }
      if (!workspace.demoEnabled &&
          (_sentRevision != workspace.workspace.revision ||
              ((schedulesArmed ||
                      (active?.state == FocusState.running &&
                          active!.apps.isNotEmpty)) &&
                  device?.healthy != true))) {
        await sync();
      }
    } catch (_) {
      protectionError = 'Could not refresh protection · retry in Intent';
    } finally {
      _refreshing = false;
      _notify();
    }
  }

  Future<void> sync() {
    final operation = _syncs.then((_) async {
      if (workspace.demoEnabled || workspace.status != WorkspaceStatus.ready) {
        return;
      }
      final clock = await _clock();
      if (!device!.supported) return;
      final current = workspace.workspace;
      final session = current.activeSession;
      final enabled =
          session != null &&
          session.state == FocusState.running &&
          session.clockValid(clock) &&
          session.remainingAt(clock) > 0 &&
          session.apps.isNotEmpty;
      try {
        await gateway.apply({
          'version': 2,
          'schedules': current.schedules
              .map((rule) => rule.toPolicy())
              .toList(),
          'revision': current.revision,
          'enabled': enabled,
          'sessionId': session?.id ?? '',
          'title': session?.title ?? '',
          'bootId': clock.bootId,
          'deadlineElapsedMs': enabled
              ? session.runStartedElapsedMs +
                    session.plannedMs -
                    session.accumulatedMs
              : 0,
          'packages': enabled
              ? session.apps.map((app) => app.packageName).toList()
              : <String>[],
          'grants': enabled
              ? {
                  for (final item in session.breaks.where(
                    (item) => item.activeAt(clock),
                  ))
                    item.packageName: item.endElapsedMs,
                }
              : <String, int>{},
        });
        _sentRevision = current.revision;
        protectionError = null;
        device = await gateway.status();
      } catch (_) {
        protectionError = 'Protection update failed · retry';
      }
      _notify();
    });
    _syncs = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }

  Future<void> setApps(String profileId, List<SelectedApp> apps) async {
    await workspace.update(
      (current) => current.copyWith(
        profiles: [
          for (final profile in current.profiles)
            if (profile.id == profileId)
              FocusProfile(
                id: profile.id,
                name: profile.name,
                durationMinutes: profile.durationMinutes,
                apps: apps,
              )
            else
              profile,
        ],
      ),
    );
    await sync();
  }

  Future<void> start(String goalId) async {
    final clock = await _clock();
    await workspace.update((current) {
      if (current.activeSession != null) {
        throw StateError('Finish the current session first.');
      }
      final goal = current.goals.firstWhere((goal) => goal.id == goalId);
      final profile = current.profiles.firstWhere(
        (profile) => profile.id == goal.profileId,
      );
      if (profile.apps.isNotEmpty && !device!.permissionsReady) {
        throw StateError(
          'Enable the restriction permissions first, or choose no apps for a timer-only session.',
        );
      }
      final session = FocusSession(
        id: const Uuid().v4(),
        goalId: goal.id,
        title: goal.title,
        reason: goal.reason,
        plannedMs: profile.durationMinutes * 60000,
        startedUtcMs: clock.utcMs,
        bootId: clock.bootId,
        state: FocusState.running,
        accumulatedMs: 0,
        runStartedElapsedMs: clock.elapsedMs,
        apps: profile.apps,
      );
      return current.copyWith(sessions: [...current.sessions, session]);
    });
    await sync();
    _notify();
  }

  Future<void> pause() async {
    final clock = await _clock();
    await workspace.update((current) {
      final session = _requireActive(current, FocusState.running);
      if (!session.clockValid(clock)) {
        throw StateError('Refresh the interrupted session first.');
      }
      final breaks = session.breaks
          .map(
            (item) => item.activeAt(clock)
                ? AppBreak(
                    packageName: item.packageName,
                    reason: item.reason,
                    startedUtcMs: item.startedUtcMs,
                    startElapsedMs: item.startElapsedMs,
                    endElapsedMs: clock.elapsedMs,
                    bootId: item.bootId,
                  )
                : item,
          )
          .toList();
      return _replace(
        current,
        session.change(
          state: FocusState.paused,
          accumulatedMs: session.elapsedAt(clock),
          breaks: breaks,
        ),
      );
    });
    await sync();
  }

  Future<void> resume() async {
    final clock = await _clock();
    await workspace.update((current) {
      final session = _requireActive(current, FocusState.paused);
      if (!session.clockValid(clock)) {
        throw StateError('This session was interrupted by a device restart.');
      }
      return _replace(
        current,
        session.change(
          state: FocusState.running,
          runStartedElapsedMs: clock.elapsedMs,
        ),
      );
    });
    await sync();
  }

  Future<void> end({bool cancel = false}) async {
    final clock = await _clock();
    await workspace.update((current) {
      final session = current.activeSession;
      if (session == null) throw StateError('There is no active session.');
      return _replace(
        current,
        session.change(
          state: cancel ? FocusState.cancelled : FocusState.ended,
          accumulatedMs: session.elapsedAt(clock),
          endedUtcMs: clock.utcMs,
          endReason: cancel
              ? 'cancelled'
              : session.remainingAt(clock) == 0
              ? 'timerElapsed'
              : 'finishedEarly',
        ),
      );
    });
    await sync();
  }

  Future<void> takeBreak(
    String package,
    String reason, {
    int minutes = 5,
  }) async {
    if (minutes < 1 || minutes > 5) {
      throw ArgumentError('Choose one to five minutes.');
    }
    final clock = await _clock();
    await workspace.update((current) {
      final session = _requireActive(current, FocusState.running);
      if (!session.clockValid(clock) ||
          session.remainingAt(clock) <= 0 ||
          !session.apps.any((app) => app.packageName == package) ||
          session.breaks.any((item) => item.activeAt(clock))) {
        throw StateError('A break is unavailable or already active.');
      }
      if (schedulesFor(package).isNotEmpty) {
        throw StateError(
          'This app is also protected by a schedule. Skip its current occurrence in Context rules first.',
        );
      }
      final item = AppBreak(
        packageName: package,
        reason: reason.trim(),
        startedUtcMs: clock.utcMs,
        startElapsedMs: clock.elapsedMs,
        endElapsedMs: clock.elapsedMs + minutes * 60000,
        bootId: clock.bootId,
      );
      return _replace(
        current,
        session.change(breaks: [...session.breaks, item]),
      );
    });
    await sync();
  }

  Future<void> endBreak() async {
    final clock = await _clock();
    await workspace.update((current) {
      final session = _requireActive(current, FocusState.running);
      return _replace(
        current,
        session.change(
          breaks: [
            for (final item in session.breaks)
              if (item.activeAt(clock))
                AppBreak(
                  packageName: item.packageName,
                  reason: item.reason,
                  startedUtcMs: item.startedUtcMs,
                  startElapsedMs: item.startElapsedMs,
                  endElapsedMs: clock.elapsedMs,
                  bootId: item.bootId,
                )
              else
                item,
          ],
        ),
      );
    });
    await sync();
  }

  Future<void> reflect(String id, SessionReflection reflection) async {
    await workspace.update((current) {
      final session = current.sessions.firstWhere(
        (session) => session.id == id,
      );
      if (session.isActive) {
        throw StateError('Finish the session before reflecting.');
      }
      return _replace(current, session.change(reflection: reflection));
    });
    await sync();
  }

  FocusSession _requireActive(IntentWorkspace current, FocusState state) {
    final session = current.activeSession;
    if (session == null || session.state != state) {
      throw StateError('The session changed. Refresh and try again.');
    }
    return session;
  }

  IntentWorkspace _replace(IntentWorkspace current, FocusSession session) =>
      current.copyWith(
        sessions: [
          for (final item in current.sessions)
            if (item.id == session.id) session else item,
        ],
      );

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
