import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import 'own_words.dart' show CustomAlertLike;

/// Work schedule, custom alerts and custom milestones. Optional, local,
/// stored inside `reflection.life` (sealed with it while a PIN is set).

String _s(Object? v, int max) {
  if (v is! String) return '';
  final t = v.trim();
  return t.length > max ? t.substring(0, max) : t;
}

DateTime? _t(Object? v) => DateTime.tryParse(v?.toString() ?? '');
Set<int> _weekdays(Object? v) => v is List
    ? {
        for (final d in v.whereType<int>())
          if (d >= 1 && d <= 7) d,
      }
    : <int>{};
String dayKeyOf(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String _hm(int m) =>
    '${(m ~/ 60 % 24).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// A shift on one day; [end] may fall on the next day (night shift).
typedef Shift = ({DateTime start, DateTime end});

class WorkSchedule {
  const WorkSchedule({
    this.enabled = false,
    this.workdays = const {1, 2, 3, 4, 5, 6},
    this.startMinutes = 10 * 60,
    this.endMinutes = 19 * 60,
    this.commuteMinutes = 0,
    this.paydayOfMonth,
    this.overrides = const {},
  });

  final bool enabled;

  /// DateTime.weekday values (1 = Monday).
  final Set<int> workdays;
  final int startMinutes;

  /// At or before [startMinutes] means the shift ends the next day.
  final int endMinutes;
  final int commuteMinutes;

  /// Day of the month salary usually lands (1–31), for payday receipts.
  final int? paydayOfMonth;

  /// `yyyy-MM-dd` → true (workday) / false (off day).
  final Map<String, bool> overrides;

  bool get nightShift => endMinutes <= startMinutes;
  String get label =>
      '${_hm(startMinutes)}–${_hm(endMinutes)}${nightShift ? ' (night)' : ''}';

  bool isWorkday(DateTime day) {
    final o = overrides[dayKeyOf(day)];
    if (o != null) return o;
    return enabled && workdays.contains(day.weekday);
  }

  /// The shift that starts on [day], or null on an off day.
  Shift? shiftOn(DateTime day) {
    if (!isWorkday(day)) return null;
    final start = DateTime(
      day.year,
      day.month,
      day.day,
      startMinutes ~/ 60,
      startMinutes % 60,
    );
    final len = nightShift
        ? endMinutes + 1440 - startMinutes
        : endMinutes - startMinutes;
    return (start: start, end: start.add(Duration(minutes: len)));
  }

  /// True if [from]–[to] overlaps any shift (today's or last night's).
  bool busy(DateTime from, DateTime to) {
    for (final offset in [-1, 0, 1]) {
      final d = DateTime(from.year, from.month, from.day + offset);
      final s = shiftOn(d);
      if (s == null) continue;
      final commute = Duration(minutes: commuteMinutes);
      if (from.isBefore(s.end.add(commute)) &&
          to.isAfter(s.start.subtract(commute))) {
        return true;
      }
    }
    return false;
  }

  bool isPayday(DateTime day) {
    final p = paydayOfMonth;
    if (p == null) return false;
    final last = DateTime(day.year, day.month + 1, 0).day;
    return day.day == (p > last ? last : p);
  }

  WorkSchedule copyWith({
    bool? enabled,
    Set<int>? workdays,
    int? startMinutes,
    int? endMinutes,
    int? commuteMinutes,
    int? paydayOfMonth,
    bool clearPayday = false,
    Map<String, bool>? overrides,
  }) => WorkSchedule(
    enabled: enabled ?? this.enabled,
    workdays: workdays ?? this.workdays,
    startMinutes: startMinutes ?? this.startMinutes,
    endMinutes: endMinutes ?? this.endMinutes,
    commuteMinutes: commuteMinutes ?? this.commuteMinutes,
    paydayOfMonth: clearPayday ? null : (paydayOfMonth ?? this.paydayOfMonth),
    overrides: overrides ?? this.overrides,
  );

  WorkSchedule overrideDay(DateTime day, bool? work) {
    final next = Map<String, bool>.of(overrides);
    if (work == null) {
      next.remove(dayKeyOf(day));
    } else {
      next[dayKeyOf(day)] = work;
    }
    // Keep the newest 120 overrides.
    final keys = next.keys.toList()..sort();
    while (keys.length > 120) {
      next.remove(keys.removeAt(0));
    }
    return copyWith(overrides: next);
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'workdays': (workdays.toList()..sort()),
    'start': startMinutes,
    'end': endMinutes,
    if (commuteMinutes > 0) 'commute': commuteMinutes,
    'payday': ?paydayOfMonth,
    if (overrides.isNotEmpty) 'overrides': overrides,
  };

  factory WorkSchedule.fromJson(Object? raw) {
    if (raw is! Map) return const WorkSchedule();
    int minutes(Object? v, int fallback) =>
        v is int && v >= 0 && v < 1440 ? v : fallback;
    final payday = raw['payday'];
    final commute = raw['commute'];
    final overrides = <String, bool>{};
    if (raw['overrides'] is Map) {
      for (final e in (raw['overrides'] as Map).entries) {
        if (e.key is String &&
            RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(e.key as String) &&
            e.value is bool) {
          overrides[e.key as String] = e.value as bool;
        }
      }
    }
    return WorkSchedule(
      enabled: raw['enabled'] == true,
      workdays: raw['workdays'] is List
          ? _weekdays(raw['workdays'])
          : const {1, 2, 3, 4, 5, 6},
      startMinutes: minutes(raw['start'], 10 * 60),
      endMinutes: minutes(raw['end'], 19 * 60),
      commuteMinutes: commute is int && commute >= 0 && commute <= 240
          ? commute
          : 0,
      paydayOfMonth: payday is int && payday >= 1 && payday <= 31
          ? payday
          : null,
      overrides: overrides,
    );
  }
}

enum AlertLink { none, planBlock, goal }

/// A reminder he writes himself. Posted through the private-wording filter.
class CustomAlert implements CustomAlertLike {
  const CustomAlert({
    required this.id,
    required this.title,
    required this.message,
    required this.minutes,
    required this.days,
    this.enabled = true,
    this.link = AlertLink.none,
    this.linkId,
  });

  factory CustomAlert.create({
    required String title,
    required String message,
    required int minutes,
    required Set<int> days,
    AlertLink link = AlertLink.none,
    String? linkId,
  }) {
    final t = title.trim();
    if (t.isEmpty) throw const FormatException('Give the alert a title.');
    if (days.isEmpty) throw const FormatException('Pick at least one day.');
    return CustomAlert(
      id: const Uuid().v4(),
      title: _s(t, 60),
      message: _s(message, 240),
      minutes: minutes % 1440,
      days: {
        for (final d in days)
          if (d >= 1 && d <= 7) d,
      },
      link: link,
      linkId: link == AlertLink.none ? null : linkId,
    );
  }

  static const maxAlerts = 12;

  final String id;
  @override
  final String title;
  @override
  final String message;
  @override
  final int minutes;
  @override
  final Set<int> days;
  @override
  final bool enabled;
  final AlertLink link;
  final String? linkId;

  String get timeLabel => _hm(minutes);

  CustomAlert copyWith({
    String? title,
    String? message,
    int? minutes,
    Set<int>? days,
    bool? enabled,
    AlertLink? link,
    String? linkId,
  }) => CustomAlert(
    id: id,
    title: title == null ? this.title : _s(title, 60),
    message: message == null ? this.message : _s(message, 240),
    minutes: minutes ?? this.minutes,
    days: days ?? this.days,
    enabled: enabled ?? this.enabled,
    link: link ?? this.link,
    linkId: (link ?? this.link) == AlertLink.none
        ? null
        : (linkId ?? this.linkId),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'message': message,
    'minutes': minutes,
    'days': (days.toList()..sort()),
    'enabled': enabled,
    if (link != AlertLink.none) 'link': link.name,
    'linkId': ?linkId,
  };

  static CustomAlert? tryFromJson(Map raw) {
    final id = _s(raw['id'], 80);
    final title = _s(raw['title'], 60);
    final minutes = raw['minutes'];
    final days = _weekdays(raw['days']);
    if (id.isEmpty ||
        title.isEmpty ||
        minutes is! int ||
        minutes < 0 ||
        minutes >= 1440 ||
        days.isEmpty) {
      return null;
    }
    final link = AlertLink.values.firstWhere(
      (l) => l.name == raw['link'],
      orElse: () => AlertLink.none,
    );
    final linkId = _s(raw['linkId'], 80);
    return CustomAlert(
      id: id,
      title: title,
      message: _s(raw['message'], 240),
      minutes: minutes,
      days: days,
      enabled: raw['enabled'] != false,
      link: link,
      linkId: link == AlertLink.none || linkId.isEmpty ? null : linkId,
    );
  }
}

/// What a custom milestone counts.
enum MilestoneMetric {
  leanCleanDays('Days clean from lean (same timer as the counter)'),
  cleanPaydays('Paydays with no lean slip'),
  moves('Move entries (any)'),
  gymSessions('Gym sessions'),
  reflections('Nightly reflections done'),
  planBlocksDone('Plan blocks done'),
  promisesKept('Promises kept'),
  hobbyDays('Hobby challenge days done');

  const MilestoneMetric(this.label);
  final String label;
}

class CustomMilestone {
  const CustomMilestone({
    required this.id,
    required this.title,
    required this.metric,
    required this.target,
    required this.createdAt,
    this.achievedAt,
    this.celebrated = false,
  });

  factory CustomMilestone.create(
    String title, {
    required MilestoneMetric metric,
    required int target,
    required DateTime at,
  }) {
    final t = title.trim();
    if (t.isEmpty) throw const FormatException('Name the milestone.');
    if (target < 1 || target > 10000) {
      throw const FormatException('Target must be 1–10000.');
    }
    return CustomMilestone(
      id: const Uuid().v4(),
      title: _s(t, 80),
      metric: metric,
      target: target,
      createdAt: at,
    );
  }

  static const maxMilestones = 30;

  final String id;
  final String title;
  final MilestoneMetric metric;
  final int target;
  final DateTime createdAt;

  /// First time progress reached [target]. Never cleared, so a later slip
  /// does not un-earn it (the lean timer itself is unchanged).
  final DateTime? achievedAt;
  final bool celebrated;

  CustomMilestone achieve(DateTime at) => CustomMilestone(
    id: id,
    title: title,
    metric: metric,
    target: target,
    createdAt: createdAt,
    achievedAt: at,
  );
  CustomMilestone markCelebrated() => CustomMilestone(
    id: id,
    title: title,
    metric: metric,
    target: target,
    createdAt: createdAt,
    achievedAt: achievedAt,
    celebrated: true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'metric': metric.name,
    'target': target,
    'createdAt': createdAt.toIso8601String(),
    'achievedAt': ?achievedAt?.toIso8601String(),
    if (celebrated) 'celebrated': true,
  };

  static CustomMilestone? tryFromJson(Map raw) {
    final id = _s(raw['id'], 80);
    final title = _s(raw['title'], 80);
    final metric = MilestoneMetric.values
        .where((m) => m.name == raw['metric'])
        .firstOrNull;
    final target = raw['target'];
    final created = _t(raw['createdAt']);
    if (id.isEmpty ||
        title.isEmpty ||
        metric == null ||
        target is! int ||
        target < 1 ||
        created == null) {
      return null;
    }
    return CustomMilestone(
      id: id,
      title: title,
      metric: metric,
      target: target,
      createdAt: created,
      achievedAt: _t(raw['achievedAt']),
      celebrated: raw['celebrated'] == true,
    );
  }
}
