/// Brutal self-reflection data: nightly check-ins, post-slip autopsies, the
/// promise ledger and notes from a friend. Local only. Stored in recovery
/// state v18+ under `reflection` and in backup format 13+. Every field is
/// optional on read: older states and backups load with an empty state.
library;

import 'package:uuid/uuid.dart';

import 'life_models.dart';

/// How hard the copy hits. Brutal is the default; Firm is the alternative.
/// Both aim at the drug, the excuses and the broken promises, never at the
/// person's worth.
enum ReflectionTone {
  brutal('Brutal'),
  firm('Firm');

  const ReflectionTone(this.label);
  final String label;

  static ReflectionTone fromName(Object? value) => ReflectionTone.values
      .firstWhere((t) => t.name == value, orElse: () => ReflectionTone.brutal);

  /// Picks the copy for this tone.
  String say(String brutal, String firm) =>
      this == ReflectionTone.brutal ? brutal : firm;
}

enum ReflectionKind { nightly, autopsy }

enum PromiseStatus { pending, kept, broken }

String _clip(Object? value, int max) {
  if (value is! String) return '';
  final t = value.trim();
  return t.length > max ? t.substring(0, max) : t;
}

DateTime? _date(Object? value) => DateTime.tryParse(value?.toString() ?? '');

List<Map> _maps(Object? value, int max) =>
    value is List ? value.whereType<Map>().take(max).toList() : const [];

/// One answered question.
class ReflectionAnswer {
  const ReflectionAnswer({
    required this.questionId,
    required this.question,
    required this.answer,
  });

  static const maxLength = 1000;

  final String questionId;
  final String question;
  final String answer;

  Map<String, dynamic> toJson() => {
    'q': questionId,
    'text': question,
    'a': answer,
  };

  static ReflectionAnswer? tryFromJson(Map raw) {
    final id = _clip(raw['q'], 80);
    final answer = _clip(raw['a'], maxLength);
    if (id.isEmpty || answer.isEmpty) return null;
    return ReflectionAnswer(
      questionId: id,
      question: _clip(raw['text'], 300),
      answer: answer,
    );
  }
}

/// A nightly check-in or a post-slip autopsy.
class ReflectionEntry {
  const ReflectionEntry({
    required this.id,
    required this.kind,
    required this.createdAt,
    required this.answers,
    this.relapseEventId,
    this.promiseId,
    this.sleepHours,
    this.meals,
  });

  factory ReflectionEntry.create({
    required ReflectionKind kind,
    required List<ReflectionAnswer> answers,
    required DateTime at,
    String? relapseEventId,
    String? promiseId,
    double? sleepHours,
    int? meals,
  }) => ReflectionEntry(
    id: const Uuid().v4(),
    kind: kind,
    createdAt: at,
    answers: List.unmodifiable(answers),
    relapseEventId: relapseEventId,
    promiseId: promiseId,
    sleepHours: sleepHours,
    meals: meals,
  );

  final String id;
  final ReflectionKind kind;
  final DateTime createdAt;
  final List<ReflectionAnswer> answers;

  /// The slip an autopsy is about.
  final String? relapseEventId;

  /// The promise made in this entry, if any.
  final String? promiseId;

  /// Optional basics check: hours slept last night (0–16) and meals eaten
  /// today (0–6).
  final double? sleepHours;
  final int? meals;

  String? answerTo(String questionId) =>
      answers.where((a) => a.questionId == questionId).firstOrNull?.answer;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'at': createdAt.toIso8601String(),
    'answers': [for (final a in answers) a.toJson()],
    'relapseEventId': ?relapseEventId,
    'promiseId': ?promiseId,
    'sleepHours': ?sleepHours,
    'meals': ?meals,
  };

  static ReflectionEntry? tryFromJson(Map raw) {
    final id = _clip(raw['id'], 80);
    final at = _date(raw['at']);
    final kind = ReflectionKind.values
        .where((k) => k.name == raw['kind'])
        .firstOrNull;
    if (id.isEmpty || at == null || kind == null) return null;
    final answers = [
      for (final a in _maps(raw['answers'], 12))
        ?ReflectionAnswer.tryFromJson(a),
    ];
    final relapse = _clip(raw['relapseEventId'], 120);
    final promise = _clip(raw['promiseId'], 80);
    final sleep = raw['sleepHours'];
    final meals = raw['meals'];
    return ReflectionEntry(
      id: id,
      kind: kind,
      createdAt: at,
      answers: List.unmodifiable(answers),
      relapseEventId: relapse.isEmpty ? null : relapse,
      promiseId: promise.isEmpty ? null : promise,
      sleepHours: sleep is num && sleep >= 0 && sleep <= 16
          ? sleep.toDouble()
          : null,
      meals: meals is int && meals >= 0 && meals <= 6 ? meals : null,
    );
  }
}

/// A commitment made in a reflection, checked the next day.
class ReflectionPromise {
  const ReflectionPromise({
    required this.id,
    required this.text,
    required this.madeAt,
    required this.dueBy,
    this.status = PromiseStatus.pending,
    this.checkedAt,
    this.evidence,
  });

  factory ReflectionPromise.create(
    String text, {
    required DateTime at,
    required DateTime dueBy,
  }) => ReflectionPromise(
    id: const Uuid().v4(),
    text: validateText(text),
    madeAt: at,
    dueBy: dueBy,
  );

  static const maxLength = 300;

  final String id;
  final String text;
  final DateTime madeAt;

  /// End of the evening the promise covers. It can be checked after this.
  final DateTime dueBy;
  final PromiseStatus status;
  final DateTime? checkedAt;

  /// Why it was marked: `self` (his answer) or `slipLog:<eventId>` (a logged
  /// slip inside the promise period marked it broken).
  final String? evidence;

  static String validateText(String text) {
    final t = text.trim();
    if (t.isEmpty) throw const FormatException('A promise cannot be empty.');
    if (t.length > maxLength) {
      throw const FormatException('A promise can be at most 300 characters.');
    }
    return t;
  }

  bool isDue(DateTime now) =>
      status == PromiseStatus.pending && !now.isBefore(dueBy);

  ReflectionPromise mark(
    PromiseStatus next, {
    required DateTime at,
    String evidence = 'self',
  }) => ReflectionPromise(
    id: id,
    text: text,
    madeAt: madeAt,
    dueBy: dueBy,
    status: next,
    checkedAt: at,
    evidence: evidence,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'madeAt': madeAt.toIso8601String(),
    'dueBy': dueBy.toIso8601String(),
    'status': status.name,
    'checkedAt': ?checkedAt?.toIso8601String(),
    'evidence': ?evidence,
  };

  static ReflectionPromise? tryFromJson(Map raw) {
    final id = _clip(raw['id'], 80);
    final text = _clip(raw['text'], maxLength);
    final madeAt = _date(raw['madeAt']);
    final dueBy = _date(raw['dueBy']);
    if (id.isEmpty || text.isEmpty || madeAt == null || dueBy == null) {
      return null;
    }
    final evidence = _clip(raw['evidence'], 160);
    return ReflectionPromise(
      id: id,
      text: text,
      madeAt: madeAt,
      dueBy: dueBy,
      status: PromiseStatus.values.firstWhere(
        (s) => s.name == raw['status'],
        orElse: () => PromiseStatus.pending,
      ),
      checkedAt: _date(raw['checkedAt']),
      evidence: evidence.isEmpty ? null : evidence,
    );
  }
}

/// A message from the friend/developer, shown as "From your friend".
class FriendNote {
  const FriendNote({
    required this.id,
    required this.text,
    required this.author,
    required this.updatedAt,
  });

  factory FriendNote.create(
    String text, {
    String author = '',
    required DateTime at,
  }) => FriendNote(
    id: const Uuid().v4(),
    text: validateText(text),
    author: _clip(author, 40),
    updatedAt: at,
  );

  static const maxLength = 600;
  static const maxNotes = 30;

  final String id;
  final String text;
  final String author;
  final DateTime updatedAt;

  static String validateText(String text) {
    final t = text.trim();
    if (t.isEmpty) throw const FormatException('A note cannot be empty.');
    if (t.length > maxLength) {
      throw const FormatException('A note can be at most 600 characters.');
    }
    return t;
  }

  FriendNote edit(String text, {String? author, required DateTime at}) =>
      FriendNote(
        id: id,
        text: validateText(text),
        author: author == null ? this.author : _clip(author, 40),
        updatedAt: at,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    if (author.isNotEmpty) 'author': author,
    'updatedAt': updatedAt.toIso8601String(),
  };

  static FriendNote? tryFromJson(Map raw) {
    final id = _clip(raw['id'], 80);
    final text = _clip(raw['text'], maxLength);
    final at = _date(raw['updatedAt']);
    if (id.isEmpty || text.isEmpty || at == null) return null;
    return FriendNote(
      id: id,
      text: text,
      author: _clip(raw['author'], 40),
      updatedAt: at,
    );
  }
}

/// An evening flagged as silent that he answered afterwards with "I was
/// clean". Kept as a claim, never as proof: receipts still show it.
class EveningClaim {
  const EveningClaim({required this.day, required this.claimedAt});

  /// `yyyy-MM-dd` of the evening.
  final String day;
  final DateTime claimedAt;

  Map<String, dynamic> toJson() => {
    'day': day,
    'at': claimedAt.toIso8601String(),
  };

  static EveningClaim? tryFromJson(Map raw) {
    final day = _clip(raw['day'], 10);
    final at = _date(raw['at']);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) || at == null) {
      return null;
    }
    return EveningClaim(day: day, claimedAt: at);
  }
}

/// Plain (not sealed) settings.
class ReflectionSettings {
  const ReflectionSettings({
    this.reminderEnabled = true,
    this.reminderMinutes = defaultReminderMinutes,
    this.tone = ReflectionTone.brutal,
    this.ownWordsPush = true,
    this.enabledAt,
    this.autopsyOffered = const [],
  });

  /// Slip IDs whose autopsy was already put up after an unlock (once each).
  static const maxOffered = 40;

  /// 16:30, before the default 17:00–21:00 risk window.
  static const defaultReminderMinutes = 16 * 60 + 30;

  final bool reminderEnabled;
  final int reminderMinutes;
  final ReflectionTone tone;

  /// Put his own sharpest line in the risk-window alert and the widget.
  final bool ownWordsPush;

  /// When the nightly reflection first became active on this install (used
  /// to count skipped nights fairly).
  final DateTime? enabledAt;

  /// Slips whose autopsy already opened by itself after an unlock. "Later"
  /// keeps it owed in the hub, it just never jumps up again for that slip.
  final List<String> autopsyOffered;

  ReflectionSettings markAutopsyOffered(String slipId) {
    if (autopsyOffered.contains(slipId)) return this;
    final next = [...autopsyOffered, slipId];
    return copyWith(
      autopsyOffered: next.length > maxOffered
          ? next.sublist(next.length - maxOffered)
          : next,
    );
  }

  ReflectionSettings copyWith({
    bool? reminderEnabled,
    int? reminderMinutes,
    ReflectionTone? tone,
    bool? ownWordsPush,
    DateTime? enabledAt,
    List<String>? autopsyOffered,
  }) => ReflectionSettings(
    reminderEnabled: reminderEnabled ?? this.reminderEnabled,
    reminderMinutes: reminderMinutes ?? this.reminderMinutes,
    tone: tone ?? this.tone,
    ownWordsPush: ownWordsPush ?? this.ownWordsPush,
    enabledAt: enabledAt ?? this.enabledAt,
    autopsyOffered: autopsyOffered ?? this.autopsyOffered,
  );

  Map<String, dynamic> toJson() => {
    'reminderEnabled': reminderEnabled,
    'reminderMinutes': reminderMinutes,
    'tone': tone.name,
    'ownWordsPush': ownWordsPush,
    'enabledAt': ?enabledAt?.toIso8601String(),
    if (autopsyOffered.isNotEmpty) 'autopsyOffered': autopsyOffered,
  };

  factory ReflectionSettings.fromJson(Object? raw) {
    if (raw is! Map) return const ReflectionSettings();
    final minutes = raw['reminderMinutes'];
    return ReflectionSettings(
      reminderEnabled: raw['reminderEnabled'] != false,
      reminderMinutes: minutes is int && minutes >= 0 && minutes < 1440
          ? minutes
          : defaultReminderMinutes,
      tone: ReflectionTone.fromName(raw['tone']),
      ownWordsPush: raw['ownWordsPush'] != false,
      enabledAt: _date(raw['enabledAt']),
      autopsyOffered: [
        if (raw['autopsyOffered'] case final List list)
          for (final id in list.take(maxOffered))
            if (id is String && id.isNotEmpty) id,
      ],
    );
  }
}

/// Everything sensitive. Sealed as one blob while a PIN is set.
class ReflectionContent {
  const ReflectionContent({
    this.entries = const [],
    this.promises = const [],
    this.friendNotes = const [],
    this.claims = const [],
    this.life = const LifeState(),
  });

  static const maxEntries = 1000;
  static const maxPromises = 500;
  static const maxClaims = 400;

  final List<ReflectionEntry> entries;
  final List<ReflectionPromise> promises;
  final List<FriendNote> friendNotes;
  final List<EveningClaim> claims;
  final LifeState life;

  bool get isEmpty =>
      entries.isEmpty &&
      promises.isEmpty &&
      friendNotes.isEmpty &&
      claims.isEmpty &&
      life.isEmpty;

  ReflectionContent copyWith({
    List<ReflectionEntry>? entries,
    List<ReflectionPromise>? promises,
    List<FriendNote>? friendNotes,
    List<EveningClaim>? claims,
    LifeState? life,
  }) => ReflectionContent(
    entries: entries ?? this.entries,
    promises: promises ?? this.promises,
    friendNotes: friendNotes ?? this.friendNotes,
    claims: claims ?? this.claims,
    life: life ?? this.life,
  );

  Map<String, dynamic> toJson() => {
    'entries': [for (final e in entries) e.toJson()],
    'promises': [for (final p in promises) p.toJson()],
    'friendNotes': [for (final n in friendNotes) n.toJson()],
    'claims': [for (final c in claims) c.toJson()],
    if (!life.isEmpty) 'life': life.toJson(),
  };

  factory ReflectionContent.fromJson(Object? raw) {
    if (raw is! Map) return const ReflectionContent();
    List<T> dedupe<T>(Iterable<T?> items, String Function(T) id) {
      final seen = <String>{};
      return [
        for (final item in items.whereType<T>())
          if (seen.add(id(item))) item,
      ];
    }

    return ReflectionContent(
      entries: dedupe(
        _maps(raw['entries'], maxEntries).map(ReflectionEntry.tryFromJson),
        (e) => e.id,
      ),
      promises: dedupe(
        _maps(raw['promises'], maxPromises).map(ReflectionPromise.tryFromJson),
        (p) => p.id,
      ),
      friendNotes: dedupe(
        _maps(
          raw['friendNotes'],
          FriendNote.maxNotes,
        ).map(FriendNote.tryFromJson),
        (n) => n.id,
      ),
      claims: dedupe(
        _maps(raw['claims'], maxClaims).map(EveningClaim.tryFromJson),
        (c) => c.day,
      ),
      life: LifeState.fromJson(raw['life']),
    );
  }

  /// Union by ID; on a clash the local copy wins, except a promise the
  /// import already checked replaces a local pending one, and a friend note
  /// keeps whichever was edited last.
  ReflectionContent merge(ReflectionContent other) {
    List<T> union<T>(
      List<T> mine,
      List<T> theirs,
      String Function(T) id, [
      T Function(T a, T b)? pick,
    ]) {
      final byId = {for (final m in mine) id(m): m};
      for (final t in theirs) {
        final existing = byId[id(t)];
        byId[id(t)] = existing == null
            ? t
            : (pick?.call(existing, t) ?? existing);
      }
      return byId.values.toList();
    }

    final mergedEntries = union(entries, other.entries, (e) => e.id)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final mergedPromises = union(
      promises,
      other.promises,
      (p) => p.id,
      (a, b) =>
          a.status == PromiseStatus.pending && b.status != PromiseStatus.pending
          ? b
          : a,
    )..sort((a, b) => a.madeAt.compareTo(b.madeAt));
    final notes = union(
      friendNotes,
      other.friendNotes,
      (n) => n.id,
      (a, b) => b.updatedAt.isAfter(a.updatedAt) ? b : a,
    );
    final mergedClaims = union(claims, other.claims, (c) => c.day);
    return ReflectionContent(
      entries: mergedEntries.length > maxEntries
          ? mergedEntries.sublist(mergedEntries.length - maxEntries)
          : mergedEntries,
      promises: mergedPromises.length > maxPromises
          ? mergedPromises.sublist(mergedPromises.length - maxPromises)
          : mergedPromises,
      friendNotes: notes.take(FriendNote.maxNotes).toList(),
      claims: mergedClaims.take(maxClaims).toList(),
      life: life.merge(other.life),
    );
  }
}
