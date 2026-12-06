import '../../sessions/domain/focus_session.dart';

/// Local clock membership, supplied by Android to avoid isolate timezone caches.
class LocalMoment {
  const LocalMoment({
    required this.dateKey,
    required this.previousDateKey,
    required this.weekday,
    required this.minute,
    required this.zone,
  });
  final String dateKey, previousDateKey, zone;
  final int weekday, minute;
  factory LocalMoment.fromDate(DateTime date) {
    final previous = DateTime(date.year, date.month, date.day - 1);
    return LocalMoment(
      dateKey: dateKeyFor(date),
      previousDateKey: dateKeyFor(previous),
      weekday: date.weekday,
      minute: date.hour * 60 + date.minute,
      zone: date.timeZoneName,
    );
  }
}

String dateKeyFor(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String clockLabel(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

class ScheduleRule {
  ScheduleRule({
    required this.id,
    required this.name,
    required this.goalId,
    required Iterable<int> weekdays,
    required this.startMinute,
    required this.endMinute,
    required this.enabled,
    Iterable<SelectedApp> apps = const [],
    this.skippedDate,
  }) : weekdays = Set.unmodifiable(weekdays),
       apps = List.unmodifiable(apps) {
    if (id.isEmpty ||
        name.trim().isEmpty ||
        name.length > 80 ||
        goalId.isEmpty ||
        this.weekdays.isEmpty ||
        this.weekdays.any((day) => day < 1 || day > 7) ||
        startMinute < 0 ||
        startMinute > 1439 ||
        endMinute < 0 ||
        endMinute > 1439 ||
        startMinute == endMinute ||
        (skippedDate != null &&
            !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(skippedDate!))) {
      throw const FormatException('Invalid recurring schedule.');
    }
    parseApps(this.apps.map((app) => app.toJson()).toList());
  }
  final String id, name, goalId;
  final Set<int> weekdays;
  final int startMinute, endMinute;
  final bool enabled;
  final List<SelectedApp> apps;
  final String? skippedDate;
  String? occurrence(LocalMoment local, {bool includeSkipped = false}) {
    if (!enabled) return null;
    String? key;
    if (startMinute < endMinute) {
      if (weekdays.contains(local.weekday) &&
          local.minute >= startMinute &&
          local.minute < endMinute) {
        key = local.dateKey;
      }
    } else if (local.minute >= startMinute &&
        weekdays.contains(local.weekday)) {
      key = local.dateKey;
    } else if (local.minute < endMinute &&
        weekdays.contains(local.weekday == 1 ? 7 : local.weekday - 1)) {
      key = local.previousDateKey;
    }
    return !includeSkipped && key == skippedDate ? null : key;
  }

  ScheduleRule change({
    bool? enabled,
    String? skippedDate,
    bool clearSkip = false,
  }) => ScheduleRule(
    id: id,
    name: name,
    goalId: goalId,
    weekdays: weekdays,
    startMinute: startMinute,
    endMinute: endMinute,
    enabled: enabled ?? this.enabled,
    apps: apps,
    skippedDate: clearSkip ? null : skippedDate ?? this.skippedDate,
  );
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'goalId': goalId,
    'weekdays': weekdays.toList()..sort(),
    'startMinute': startMinute,
    'endMinute': endMinute,
    'enabled': enabled,
    'apps': apps.map((app) => app.toJson()).toList(),
    'skippedDate': skippedDate,
  };
  factory ScheduleRule.fromJson(Map<String, dynamic> json) {
    if (json['weekdays'] is! List ||
        !(json['weekdays'] as List).every((day) => day is int) ||
        json['enabled'] is! bool) {
      throw const FormatException('Invalid schedule fields.');
    }
    return ScheduleRule(
      id: text(json, 'id'),
      name: text(json, 'name'),
      goalId: text(json, 'goalId'),
      weekdays: (json['weekdays'] as List).cast<int>(),
      startMinute: number(json, 'startMinute'),
      endMinute: number(json, 'endMinute'),
      enabled: json['enabled'] as bool,
      apps: parseApps(json['apps']),
      skippedDate: json['skippedDate'] == null
          ? null
          : text(json, 'skippedDate'),
    );
  }
  Map<String, Object?> toPolicy() => {
    ...toJson()..remove('apps'),
    'packages': apps.map((app) => app.packageName).toList(),
  };
}

class RestrictionOwner {
  const RestrictionOwner(this.id, this.name, this.packages);
  final String id, name;
  final Set<String> packages;
}

List<RestrictionOwner> matchingOwners({
  required List<ScheduleRule> schedules,
  required LocalMoment local,
  FocusSession? session,
  required ClockPoint clock,
}) {
  final result = <RestrictionOwner>[];
  if (session != null &&
      session.state == FocusState.running &&
      session.clockValid(clock) &&
      session.remainingAt(clock) > 0) {
    final grants = session.breaks
        .where((item) => item.activeAt(clock))
        .map((item) => item.packageName)
        .toSet();
    final packages = session.apps
        .map((app) => app.packageName)
        .where((pkg) => !grants.contains(pkg))
        .toSet();
    if (packages.isNotEmpty) {
      result.add(
        RestrictionOwner('session:${session.id}', session.title, packages),
      );
    }
  }
  for (final rule in schedules) {
    if (rule.occurrence(local) != null && rule.apps.isNotEmpty) {
      result.add(
        RestrictionOwner(
          'schedule:${rule.id}',
          rule.name,
          rule.apps.map((app) => app.packageName).toSet(),
        ),
      );
    }
  }
  result.sort((a, b) => a.id.compareTo(b.id));
  return result;
}

class SavedPlace {
  SavedPlace({
    required this.id,
    required this.name,
    required this.goalId,
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
  }) {
    if (id.isEmpty ||
        name.trim().isEmpty ||
        name.length > 80 ||
        goalId.isEmpty ||
        !latitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        !longitude.isFinite ||
        longitude < -180 ||
        longitude > 180 ||
        !radiusMeters.isFinite ||
        radiusMeters < 100 ||
        radiusMeters > 2000) {
      throw const FormatException('Invalid place.');
    }
  }
  final String id, name, goalId;
  final double latitude, longitude, radiusMeters;
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'goalId': goalId,
    'latitude': latitude,
    'longitude': longitude,
    'radiusMeters': radiusMeters,
  };
  factory SavedPlace.fromJson(Map<String, dynamic> json) {
    for (final key in ['latitude', 'longitude', 'radiusMeters']) {
      if (json[key] is! num) {
        throw const FormatException('Invalid place coordinates.');
      }
    }
    return SavedPlace(
      id: text(json, 'id'),
      name: text(json, 'name'),
      goalId: text(json, 'goalId'),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      radiusMeters: (json['radiusMeters'] as num).toDouble(),
    );
  }
}
