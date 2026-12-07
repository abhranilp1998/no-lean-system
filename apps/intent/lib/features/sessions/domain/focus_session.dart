class ClockPoint {
  const ClockPoint({
    required this.utcMs,
    required this.elapsedMs,
    required this.bootId,
  });
  final int utcMs;
  final int elapsedMs;
  final String bootId;
}

class SelectedApp {
  const SelectedApp(this.packageName, this.label);
  final String packageName;
  final String label;
  Map<String, Object?> toJson() => {'package': packageName, 'label': label};
  factory SelectedApp.fromJson(Map<String, dynamic> json) {
    final package = text(json, 'package');
    final label = text(json, 'label');
    if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)+$')
            .hasMatch(package) ||
        label.isEmpty ||
        label.length > 200) {
      throw const FormatException('Invalid app.');
    }
    return SelectedApp(package, label);
  }
}

bool isEssentialPackage(String package) =>
    package == 'dev.abhranilpaul.intent' ||
    package == 'com.nolean.no_lean' ||
    package.startsWith('com.nolean.no_lean.') ||
    const {
      'com.android.settings',
      'com.android.systemui',
      'com.android.phone',
      'com.android.emergency',
      'com.android.permissioncontroller',
      'com.google.android.permissioncontroller',
      'com.android.packageinstaller',
      'com.google.android.packageinstaller',
    }.contains(package);

List<SelectedApp> parseApps(Object? value) {
  if (value is! List || value.length > 50) {
    throw const FormatException('Invalid app list.');
  }
  final apps = value
      .map((entry) => SelectedApp.fromJson(object(entry)))
      .toList();
  if (apps.map((app) => app.packageName).toSet().length != apps.length ||
      apps.any((app) => isEssentialPackage(app.packageName))) {
    throw const FormatException('Duplicate or essential app.');
  }
  return List.unmodifiable(apps);
}

enum FocusState { running, paused, ended, cancelled, interrupted }

class AppBreak {
  AppBreak({
    required this.packageName,
    required this.reason,
    required this.startedUtcMs,
    required this.startElapsedMs,
    required this.endElapsedMs,
    required this.bootId,
  }) {
    if (reason.trim().isEmpty ||
        reason.length > 120 ||
        endElapsedMs < startElapsedMs ||
        endElapsedMs - startElapsedMs > 5 * 60 * 1000 ||
        bootId.isEmpty) {
      throw const FormatException('Invalid temporary break.');
    }
  }
  final String packageName;
  final String reason;
  final int startedUtcMs;
  final int startElapsedMs;
  final int endElapsedMs;
  final String bootId;
  bool activeAt(ClockPoint now) =>
      now.bootId == bootId &&
      now.elapsedMs >= startElapsedMs &&
      now.elapsedMs < endElapsedMs;
  Map<String, Object?> toJson() => {
    'package': packageName,
    'reason': reason,
    'startedUtcMs': startedUtcMs,
    'startElapsedMs': startElapsedMs,
    'endElapsedMs': endElapsedMs,
    'bootId': bootId,
  };
  factory AppBreak.fromJson(Map<String, dynamic> json) => AppBreak(
    packageName: text(json, 'package'),
    reason: text(json, 'reason'),
    startedUtcMs: number(json, 'startedUtcMs'),
    startElapsedMs: number(json, 'startElapsedMs'),
    endElapsedMs: number(json, 'endElapsedMs'),
    bootId: text(json, 'bootId'),
  );
}

class SessionReflection {
  SessionReflection({required this.note, required this.helpfulness}) {
    if (note.length > 1000 ||
        !const [
          'helpful',
          'mixed',
          'unhelpful',
          'unsure',
        ].contains(helpfulness)) {
      throw const FormatException('Invalid reflection.');
    }
  }
  final String note;
  final String helpfulness;
  Map<String, Object?> toJson() => {'note': note, 'helpfulness': helpfulness};
  factory SessionReflection.fromJson(Map<String, dynamic> json) =>
      SessionReflection(
        note: text(json, 'note'),
        helpfulness: text(json, 'helpfulness'),
      );
}

class FocusSession {
  FocusSession({
    required this.id,
    required this.goalId,
    required this.title,
    required this.reason,
    required this.plannedMs,
    required this.startedUtcMs,
    required this.bootId,
    required this.state,
    required this.accumulatedMs,
    required this.runStartedElapsedMs,
    Iterable<SelectedApp> apps = const [],
    Iterable<AppBreak> breaks = const [],
    this.endedUtcMs,
    this.endReason,
    this.reflection,
  }) : apps = List.unmodifiable(apps),
       breaks = List.unmodifiable(breaks) {
    if (id.isEmpty ||
        goalId.isEmpty ||
        title.isEmpty ||
        title.length > 80 ||
        reason.length > 500 ||
        bootId.isEmpty ||
        plannedMs < 300000 ||
        plannedMs > 10800000 ||
        accumulatedMs < 0 ||
        accumulatedMs > plannedMs ||
        runStartedElapsedMs < 0 ||
        (isActive
            ? endedUtcMs != null || endReason != null || reflection != null
            : endedUtcMs == null || endReason == null) ||
        (endReason != null &&
            !const [
              'timerElapsed',
              'finishedEarly',
              'cancelled',
              'deviceRestart',
            ].contains(endReason)) ||
        this.breaks.any(
          (item) =>
              !this.apps.any((app) => app.packageName == item.packageName),
        )) {
      throw const FormatException('Invalid focus session.');
    }
    parseApps(this.apps.map((app) => app.toJson()).toList());
  }
  final String id, goalId, title, reason, bootId;
  final int plannedMs, startedUtcMs, accumulatedMs, runStartedElapsedMs;
  final FocusState state;
  final List<SelectedApp> apps;
  final List<AppBreak> breaks;
  final int? endedUtcMs;
  final String? endReason;
  final SessionReflection? reflection;
  bool get isActive =>
      state == FocusState.running || state == FocusState.paused;
  bool clockValid(ClockPoint now) =>
      now.bootId == bootId && now.elapsedMs >= runStartedElapsedMs;
  int elapsedAt(ClockPoint now) =>
      (accumulatedMs +
              (state == FocusState.running && clockValid(now)
                  ? now.elapsedMs - runStartedElapsedMs
                  : 0))
          .clamp(0, plannedMs);
  int remainingAt(ClockPoint now) => plannedMs - elapsedAt(now);
  FocusSession change({
    FocusState? state,
    int? accumulatedMs,
    int? runStartedElapsedMs,
    List<AppBreak>? breaks,
    int? endedUtcMs,
    String? endReason,
    SessionReflection? reflection,
  }) => FocusSession(
    id: id,
    goalId: goalId,
    title: title,
    reason: reason,
    plannedMs: plannedMs,
    startedUtcMs: startedUtcMs,
    bootId: bootId,
    state: state ?? this.state,
    accumulatedMs: accumulatedMs ?? this.accumulatedMs,
    runStartedElapsedMs: runStartedElapsedMs ?? this.runStartedElapsedMs,
    apps: apps,
    breaks: breaks ?? this.breaks,
    endedUtcMs: endedUtcMs ?? this.endedUtcMs,
    endReason: endReason ?? this.endReason,
    reflection: reflection ?? this.reflection,
  );
  Map<String, Object?> toJson() => {
    'id': id,
    'goalId': goalId,
    'title': title,
    'reason': reason,
    'plannedMs': plannedMs,
    'startedUtcMs': startedUtcMs,
    'bootId': bootId,
    'state': state.name,
    'accumulatedMs': accumulatedMs,
    'runStartedElapsedMs': runStartedElapsedMs,
    'apps': apps.map((app) => app.toJson()).toList(),
    'breaks': breaks.map((item) => item.toJson()).toList(),
    'endedUtcMs': endedUtcMs,
    'endReason': endReason,
    'reflection': reflection?.toJson(),
  };
  factory FocusSession.fromJson(Map<String, dynamic> json) {
    final states = FocusState.values.where(
      (state) => state.name == json['state'],
    );
    if (states.isEmpty || json['breaks'] is! List) {
      throw const FormatException('Invalid session state.');
    }
    return FocusSession(
      id: text(json, 'id'),
      goalId: text(json, 'goalId'),
      title: text(json, 'title'),
      reason: text(json, 'reason'),
      plannedMs: number(json, 'plannedMs'),
      startedUtcMs: number(json, 'startedUtcMs'),
      bootId: text(json, 'bootId'),
      state: states.single,
      accumulatedMs: number(json, 'accumulatedMs'),
      runStartedElapsedMs: number(json, 'runStartedElapsedMs'),
      apps: parseApps(json['apps']),
      breaks: (json['breaks'] as List).map(
        (item) => AppBreak.fromJson(object(item)),
      ),
      endedUtcMs: json['endedUtcMs'] == null
          ? null
          : number(json, 'endedUtcMs'),
      endReason: json['endReason'] == null ? null : text(json, 'endReason'),
      reflection: json['reflection'] == null
          ? null
          : SessionReflection.fromJson(object(json['reflection'])),
    );
  }
}

Map<String, dynamic> object(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Invalid record.');
  }
  return value;
}

String text(Map<String, dynamic> json, String key) {
  if (json[key] case final String value) return value;
  throw FormatException('Invalid $key.');
}

int number(Map<String, dynamic> json, String key) {
  if (json[key] case final int value) return value;
  throw FormatException('Invalid $key.');
}
