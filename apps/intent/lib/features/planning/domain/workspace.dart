import '../../sessions/domain/focus_session.dart';

/// Intent-only workspace: v1-compatible reader and v2 writer; no recovery imports.
class IntentWorkspace {
  IntentWorkspace({
    Iterable<IntentGoal> goals = const [],
    Iterable<FocusProfile> profiles = const [],
    Iterable<FocusSession> sessions = const [],
    this.revision = 0,
  }) : goals = List.unmodifiable(goals),
       profiles = List.unmodifiable(profiles),
       sessions = List.unmodifiable(sessions) {
    if (revision < 0 ||
        this.sessions.where((session) => session.isActive).length > 1 ||
        this.sessions.map((session) => session.id).toSet().length !=
            this.sessions.length ||
        this.sessions.any(
          (session) => !this.goals.any((goal) => goal.id == session.goalId),
        )) {
      throw const FormatException('Invalid session references.');
    }
    final goalIds = this.goals.map((goal) => goal.id).toSet();
    final profileIds = this.profiles.map((profile) => profile.id).toSet();
    if (goalIds.length != this.goals.length ||
        profileIds.length != this.profiles.length ||
        this.goals.any((goal) => !profileIds.contains(goal.profileId))) {
      throw const FormatException('Invalid or duplicate plan references.');
    }
  }

  static const schemaVersion = 2;
  final int revision;
  final List<FocusSession> sessions;
  FocusSession? get activeSession =>
      sessions.where((session) => session.isActive).firstOrNull;

  IntentWorkspace copyWith({
    List<IntentGoal>? goals,
    List<FocusProfile>? profiles,
    List<FocusSession>? sessions,
    int? revision,
  }) => IntentWorkspace(
    goals: goals ?? this.goals,
    profiles: profiles ?? this.profiles,
    sessions: sessions ?? this.sessions,
    revision: revision ?? this.revision,
  );
  final List<IntentGoal> goals;
  final List<FocusProfile> profiles;

  Map<String, Object?> toJson() => {
    'product': 'intent',
    'version': schemaVersion,
    'revision': revision,
    'sessions': sessions.map((session) => session.toJson()).toList(),
    'goals': goals.map((goal) => goal.toJson()).toList(),
    'profiles': profiles.map((profile) => profile.toJson()).toList(),
  };

  factory IntentWorkspace.fromJson(Map<String, dynamic> json) {
    if (json['product'] != 'intent') {
      throw const FormatException('This is not an Intent workspace.');
    }
    if (json['version'] != 1 && json['version'] != schemaVersion) {
      throw const UnsupportedWorkspaceVersion();
    }
    return IntentWorkspace(
      goals: _records(json, 'goals').map(IntentGoal.fromJson),
      profiles: _records(json, 'profiles').map(FocusProfile.fromJson),
      sessions: json['version'] == 1
          ? const []
          : _records(json, 'sessions').map(FocusSession.fromJson),
      revision: json['version'] == 1 ? 0 : number(json, 'revision'),
    );
  }

  static Iterable<Map<String, dynamic>> _records(
    Map<String, dynamic> json,
    String key,
  ) sync* {
    final records = json[key];
    if (records is! List) throw FormatException('Missing $key.');
    for (final record in records) {
      if (record is! Map<String, dynamic>) {
        throw FormatException('Invalid $key record.');
      }
      yield record;
    }
  }
}

class UnsupportedWorkspaceVersion implements Exception {
  const UnsupportedWorkspaceVersion();
}

class IntentGoal {
  IntentGoal({
    required this.id,
    required this.title,
    required this.reason,
    required this.profileId,
    required this.sessionsPerWeek,
  }) {
    if (id.trim().isEmpty ||
        title.trim().isEmpty ||
        title.length > 80 ||
        reason.length > 500 ||
        profileId.trim().isEmpty ||
        sessionsPerWeek < 1 ||
        sessionsPerWeek > 14) {
      throw const FormatException('Invalid intention.');
    }
  }

  final String id;
  final String title;
  final String reason;
  final String profileId;
  final int sessionsPerWeek;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'reason': reason,
    'profileId': profileId,
    'sessionsPerWeek': sessionsPerWeek,
  };

  factory IntentGoal.fromJson(Map<String, dynamic> json) => IntentGoal(
    id: _string(json, 'id'),
    title: _string(json, 'title'),
    reason: _string(json, 'reason'),
    profileId: _string(json, 'profileId'),
    sessionsPerWeek: _integer(json, 'sessionsPerWeek'),
  );
}

class FocusProfile {
  FocusProfile({
    required this.id,
    required this.name,
    required this.durationMinutes,
    Iterable<SelectedApp> apps = const [],
  }) : apps = List.unmodifiable(apps) {
    parseApps(this.apps.map((app) => app.toJson()).toList());
    if (id.trim().isEmpty ||
        name.trim().isEmpty ||
        name.length > 80 ||
        durationMinutes < 5 ||
        durationMinutes > 180) {
      throw const FormatException('Invalid focus profile.');
    }
  }

  final String id;
  final String name;
  final int durationMinutes;
  final List<SelectedApp> apps;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'durationMinutes': durationMinutes,
    'apps': apps.map((app) => app.toJson()).toList(),
  };

  factory FocusProfile.fromJson(Map<String, dynamic> json) => FocusProfile(
    id: _string(json, 'id'),
    name: _string(json, 'name'),
    durationMinutes: _integer(json, 'durationMinutes'),
    apps: json.containsKey('apps') ? parseApps(json['apps']) : const [],
  );
}

String _string(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String) throw FormatException('Invalid $key.');
  return value;
}

int _integer(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int) throw FormatException('Invalid $key.');
  return value;
}
