import '../../habits/domain/habit.dart';
import '../../context/domain/context_rules.dart';
import '../../sessions/domain/focus_session.dart';

/// Intent-only workspace: v1/v2/v3-compatible reader and v4 writer; no recovery imports.
class IntentWorkspace {
  IntentWorkspace({
    Iterable<IntentGoal> goals = const [],
    Iterable<FocusProfile> profiles = const [],
    Iterable<FocusSession> sessions = const [],
    this.revision = 0,
    Iterable<HabitPlan> habits = const [],
    Iterable<HabitCheckIn> checkIns = const [],
    Iterable<ScheduleRule> schedules = const [],
    Iterable<SavedPlace> places = const [],
    this.placeSuggestionsEnabled = false,
  }) : habits = List.unmodifiable(habits),
       checkIns = List.unmodifiable(checkIns),
       goals = List.unmodifiable(goals),
       profiles = List.unmodifiable(profiles),
       sessions = List.unmodifiable(sessions),
       schedules = List.unmodifiable(schedules),
       places = List.unmodifiable(places) {
    if (this.habits.length > 100 ||
        this.habits.map((h) => h.id).toSet().length != this.habits.length ||
        this.habits.any(
          (h) => h.versions.any(
            (v) => v.goalId != null && !this.goals.any((g) => g.id == v.goalId),
          ),
        ) ||
        this.checkIns.map((c) => c.id).toSet().length != this.checkIns.length ||
        this.checkIns.map((c) => '${c.habitId}/${c.date}').toSet().length !=
            this.checkIns.length ||
        this.checkIns.any((c) {
          final habit = this.habits.where((h) => h.id == c.habitId).firstOrNull;
          return habit == null ||
              !habit.dueOn(c.date) ||
              habit.versionOn(c.date)?.revision != c.planRevision;
        })) {
      throw const FormatException('Invalid habit references.');
    }
    if (this.schedules.length > 20 ||
        this.places.length > 20 ||
        this.schedules.map((rule) => rule.id).toSet().length !=
            this.schedules.length ||
        this.places.map((place) => place.id).toSet().length !=
            this.places.length ||
        this.schedules.any(
          (rule) => !this.goals.any((goal) => goal.id == rule.goalId),
        ) ||
        this.places.any(
          (place) => !this.goals.any((goal) => goal.id == place.goalId),
        )) {
      throw const FormatException('Invalid context references.');
    }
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

  static const schemaVersion = 4;
  final List<HabitPlan> habits;
  final List<HabitCheckIn> checkIns;
  final List<ScheduleRule> schedules;
  final List<SavedPlace> places;
  final bool placeSuggestionsEnabled;
  bool get schedulesArmed =>
      schedules.any((rule) => rule.enabled && rule.apps.isNotEmpty);
  final int revision;
  final List<FocusSession> sessions;
  FocusSession? get activeSession =>
      sessions.where((session) => session.isActive).firstOrNull;

  IntentWorkspace copyWith({
    List<IntentGoal>? goals,
    List<HabitPlan>? habits,
    List<HabitCheckIn>? checkIns,
    List<FocusProfile>? profiles,
    List<FocusSession>? sessions,
    int? revision,
    List<ScheduleRule>? schedules,
    List<SavedPlace>? places,
    bool? placeSuggestionsEnabled,
  }) => IntentWorkspace(
    habits: habits ?? this.habits,
    checkIns: checkIns ?? this.checkIns,
    goals: goals ?? this.goals,
    profiles: profiles ?? this.profiles,
    sessions: sessions ?? this.sessions,
    revision: revision ?? this.revision,
    schedules: schedules ?? this.schedules,
    places: places ?? this.places,
    placeSuggestionsEnabled:
        placeSuggestionsEnabled ?? this.placeSuggestionsEnabled,
  );
  final List<IntentGoal> goals;
  final List<FocusProfile> profiles;

  Map<String, Object?> toJson() => {
    'habits': habits.map((h) => h.toJson()).toList(),
    'checkIns': checkIns.map((c) => c.toJson()).toList(),
    'product': 'intent',
    'version': schemaVersion,
    'revision': revision,
    'schedules': schedules.map((rule) => rule.toJson()).toList(),
    'places': places.map((place) => place.toJson()).toList(),
    'placeSuggestionsEnabled': placeSuggestionsEnabled,
    'sessions': sessions.map((session) => session.toJson()).toList(),
    'goals': goals.map((goal) => goal.toJson()).toList(),
    'profiles': profiles.map((profile) => profile.toJson()).toList(),
  };

  factory IntentWorkspace.fromJson(Map<String, dynamic> json) {
    if (json['product'] != 'intent') {
      throw const FormatException('This is not an Intent workspace.');
    }
    if (![1, 2, 3, schemaVersion].contains(json['version'])) {
      throw const UnsupportedWorkspaceVersion();
    }
    if ((json['version'] as int) >= 3 &&
        json['placeSuggestionsEnabled'] is! bool) {
      throw const FormatException('Invalid place preference.');
    }
    return IntentWorkspace(
      habits: json['version'] == 4
          ? _records(json, 'habits').map(HabitPlan.fromJson)
          : const [],
      checkIns: json['version'] == 4
          ? _records(json, 'checkIns').map(HabitCheckIn.fromJson)
          : const [],
      schedules: (json['version'] as int) >= 3
          ? _records(json, 'schedules').map(ScheduleRule.fromJson)
          : const [],
      places: (json['version'] as int) >= 3
          ? _records(json, 'places').map(SavedPlace.fromJson)
          : const [],
      placeSuggestionsEnabled:
          (json['version'] as int) >= 3 &&
          json['placeSuggestionsEnabled'] == true,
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
