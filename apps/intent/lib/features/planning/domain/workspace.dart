/// Intent's independent v1 format. No recovery-state readers or migrations.
class IntentWorkspace {
  IntentWorkspace({
    Iterable<IntentGoal> goals = const [],
    Iterable<FocusProfile> profiles = const [],
  }) : goals = List.unmodifiable(goals),
       profiles = List.unmodifiable(profiles) {
    final goalIds = this.goals.map((goal) => goal.id).toSet();
    final profileIds = this.profiles.map((profile) => profile.id).toSet();
    if (goalIds.length != this.goals.length ||
        profileIds.length != this.profiles.length ||
        this.goals.any((goal) => !profileIds.contains(goal.profileId))) {
      throw const FormatException('Invalid or duplicate plan references.');
    }
  }

  static const schemaVersion = 1;
  final List<IntentGoal> goals;
  final List<FocusProfile> profiles;

  Map<String, Object?> toJson() => {
    'product': 'intent',
    'version': schemaVersion,
    'goals': goals.map((goal) => goal.toJson()).toList(),
    'profiles': profiles.map((profile) => profile.toJson()).toList(),
  };

  factory IntentWorkspace.fromJson(Map<String, dynamic> json) {
    if (json['product'] != 'intent') {
      throw const FormatException('This is not an Intent workspace.');
    }
    if (json['version'] != schemaVersion) {
      throw const UnsupportedWorkspaceVersion();
    }
    return IntentWorkspace(
      goals: _records(json, 'goals').map(IntentGoal.fromJson),
      profiles: _records(json, 'profiles').map(FocusProfile.fromJson),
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
  }) {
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

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'durationMinutes': durationMinutes,
  };

  factory FocusProfile.fromJson(Map<String, dynamic> json) => FocusProfile(
    id: _string(json, 'id'),
    name: _string(json, 'name'),
    durationMinutes: _integer(json, 'durationMinutes'),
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
