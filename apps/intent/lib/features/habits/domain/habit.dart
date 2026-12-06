import '../../sessions/domain/focus_session.dart';

/// Calendar arithmetic uses UTC date-only values, never 24-hour local durations.
DateTime calendarDate(String key) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key)) {
    throw const FormatException('Invalid calendar date.');
  }
  final date = DateTime.tryParse('${key}T00:00:00Z');
  if (date == null || dayKey(date) != key) {
    throw const FormatException('Invalid calendar date.');
  }
  return date;
}

String dayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String shiftDay(String key, int days) =>
    dayKey(calendarDate(key).add(Duration(days: days)));
const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class HabitVersion {
  HabitVersion({
    required this.revision,
    required this.effectiveFrom,
    required this.title,
    required Iterable<int> weekdays,
    this.goalId,
  }) : weekdays = Set.unmodifiable(weekdays) {
    calendarDate(effectiveFrom);
    if (revision < 1 ||
        title.trim().isEmpty ||
        title.length > 80 ||
        this.weekdays.isEmpty ||
        this.weekdays.any((day) => day < 1 || day > 7) ||
        goalId == '') {
      throw const FormatException('Invalid habit version.');
    }
  }
  final int revision;
  final String effectiveFrom, title;
  final Set<int> weekdays;
  final String? goalId;
  Map<String, Object?> toJson() => {
    'revision': revision,
    'effectiveFrom': effectiveFrom,
    'title': title,
    'weekdays': weekdays.toList()..sort(),
    'goalId': goalId,
  };
  factory HabitVersion.fromJson(Map<String, dynamic> json) {
    final days = json['weekdays'];
    if (days is! List || !days.every((item) => item is int)) {
      throw const FormatException('Invalid habit days.');
    }
    return HabitVersion(
      revision: number(json, 'revision'),
      effectiveFrom: text(json, 'effectiveFrom'),
      title: text(json, 'title'),
      weekdays: days.cast<int>(),
      goalId: json['goalId'] == null ? null : text(json, 'goalId'),
    );
  }
}

class HabitPlan {
  HabitPlan({
    required this.id,
    required Iterable<HabitVersion> versions,
    this.archivedFrom,
  }) : versions = List.unmodifiable(versions) {
    if (id.isEmpty || this.versions.isEmpty) {
      throw const FormatException('Invalid habit.');
    }
    for (var i = 0; i < this.versions.length; i++) {
      if (this.versions[i].revision != i + 1 ||
          (i > 0 &&
              this.versions[i].effectiveFrom.compareTo(
                    this.versions[i - 1].effectiveFrom,
                  ) <
                  0)) {
        throw const FormatException('Invalid habit version sequence.');
      }
    }
    if (archivedFrom != null) {
      calendarDate(archivedFrom!);
      if (archivedFrom!.compareTo(this.versions.first.effectiveFrom) < 0) {
        throw const FormatException('Invalid archive date.');
      }
    }
  }
  final String id;
  final List<HabitVersion> versions;
  final String? archivedFrom;
  HabitVersion? versionOn(String date) {
    calendarDate(date);
    return versions
        .where((v) => v.effectiveFrom.compareTo(date) <= 0)
        .lastOrNull;
  }

  bool dueOn(String date) =>
      (archivedFrom == null || date.compareTo(archivedFrom!) < 0) &&
      (versionOn(date)?.weekdays.contains(calendarDate(date).weekday) ?? false);
  Map<String, Object?> toJson() => {
    'id': id,
    'versions': versions.map((v) => v.toJson()).toList(),
    'archivedFrom': archivedFrom,
  };
  factory HabitPlan.fromJson(Map<String, dynamic> json) {
    if (json['versions'] is! List) {
      throw const FormatException('Missing habit versions.');
    }
    return HabitPlan(
      id: text(json, 'id'),
      versions: (json['versions'] as List).map(
        (v) => HabitVersion.fromJson(object(v)),
      ),
      archivedFrom: json['archivedFrom'] == null
          ? null
          : text(json, 'archivedFrom'),
    );
  }
}

enum CheckInOutcome { done, partial, skipped }

String outcomeLabel(CheckInOutcome value) => switch (value) {
  CheckInOutcome.done => 'Done',
  CheckInOutcome.partial => 'Partly',
  CheckInOutcome.skipped => 'Skipped',
};

class HabitCheckIn {
  HabitCheckIn({
    required this.id,
    required this.habitId,
    required this.planRevision,
    required this.date,
    required this.recordedUtcMs,
    required this.zone,
    required this.outcome,
    required this.note,
  }) {
    calendarDate(date);
    if (id.isEmpty ||
        habitId.isEmpty ||
        planRevision < 1 ||
        recordedUtcMs < 0 ||
        zone.isEmpty ||
        note.length > 500) {
      throw const FormatException('Invalid habit check-in.');
    }
  }
  final String id, habitId, date, zone, note;
  final int planRevision, recordedUtcMs;
  final CheckInOutcome outcome;
  Map<String, Object?> toJson() => {
    'id': id,
    'habitId': habitId,
    'planRevision': planRevision,
    'date': date,
    'recordedUtcMs': recordedUtcMs,
    'zone': zone,
    'outcome': outcome.name,
    'note': note,
  };
  factory HabitCheckIn.fromJson(Map<String, dynamic> json) {
    final outcomes = CheckInOutcome.values.where(
      (v) => v.name == json['outcome'],
    );
    if (outcomes.isEmpty) {
      throw const FormatException('Invalid check-in outcome.');
    }
    return HabitCheckIn(
      id: text(json, 'id'),
      habitId: text(json, 'habitId'),
      planRevision: number(json, 'planRevision'),
      date: text(json, 'date'),
      recordedUtcMs: number(json, 'recordedUtcMs'),
      zone: text(json, 'zone'),
      outcome: outcomes.single,
      note: text(json, 'note'),
    );
  }
}
