import 'dart:math' as math;

import 'reality_facts.dart';

/// One optional weight entry (kg). Weight logging is optional; a state with
/// none behaves exactly like older states.
class WeightEntry {
  const WeightEntry({required this.id, required this.at, required this.kg});

  static const minKg = 25.0;
  static const maxKg = 300.0;

  final String id;
  final DateTime at;
  final double kg;

  static bool isValidKg(double kg) => kg.isFinite && kg >= minKg && kg <= maxKg;

  Map<String, Object> toJson() => {
    'id': id,
    'at': at.toIso8601String(),
    'kg': kg,
  };

  static WeightEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final at = DateTime.tryParse(raw['at']?.toString() ?? '');
    final kg = raw['kg'];
    if (id is! String || id.isEmpty || at == null || kg is! num) return null;
    if (!isValidKg(kg.toDouble())) return null;
    return WeightEntry(id: id, at: at, kg: kg.toDouble());
  }
}

/// Reality-check preferences, rotation deck and optional weight log
/// (state v18 `realityCheck`, backup v13 `realityCheck`).
///
/// Rotation: every fact is shown once before any repeats. [seen] holds the
/// ids shown in the current cycle; when every fact has been seen the cycle
/// starts again (and never repeats the fact just shown back to back).
class RealityCheckState {
  const RealityCheckState({
    this.homeCard = true,
    this.afterLog = true,
    this.notify = false,
    this.currentId,
    this.shownAt,
    this.seen = const [],
    this.cycle = 0,
    this.weights = const [],
  });

  /// Rotating fact on Home.
  final bool homeCard;

  /// A hard fact right after he logs a use.
  final bool afterLog;

  /// Optional daily fact notification inside the risk window. Off by
  /// default: notifications are opt-in.
  final bool notify;

  final String? currentId;
  final DateTime? shownAt;
  final List<String> seen;
  final int cycle;
  final List<WeightEntry> weights;

  /// Home rotates to a new fact after this long, or on NEXT.
  static const rotateAfter = Duration(hours: 6);

  RealityFact? get current =>
      currentId == null ? null : realityFactsById[currentId];

  List<WeightEntry> get sortedWeights =>
      [...weights]..sort((a, b) => a.at.compareTo(b.at));

  RealityCheckState copyWith({
    bool? homeCard,
    bool? afterLog,
    bool? notify,
    String? currentId,
    DateTime? shownAt,
    List<String>? seen,
    int? cycle,
    List<WeightEntry>? weights,
  }) => RealityCheckState(
    homeCard: homeCard ?? this.homeCard,
    afterLog: afterLog ?? this.afterLog,
    notify: notify ?? this.notify,
    currentId: currentId ?? this.currentId,
    shownAt: shownAt ?? this.shownAt,
    seen: seen ?? this.seen,
    cycle: cycle ?? this.cycle,
    weights: weights ?? this.weights,
  );

  bool needsRotation(DateTime now) =>
      current == null ||
      shownAt == null ||
      now.difference(shownAt!) >= rotateAfter ||
      now.isBefore(shownAt!);

  /// Draws the next fact. [preferHard] picks from unseen "hard" facts first
  /// (used right after a logged use). [eligible] can narrow the pool; the
  /// rotation guarantee holds over the full library.
  RealityCheckState next(
    DateTime now, {
    bool preferHard = false,
    List<RealityFact> library = realityFacts,
  }) {
    final ids = library.map((f) => f.id).toList();
    if (ids.isEmpty) return this;
    final known = ids.toSet();
    var seenNow = seen.where(known.contains).toList();
    var cycleNow = cycle;
    var pool = ids.where((id) => !seenNow.contains(id)).toList();
    if (pool.isEmpty) {
      cycleNow += 1;
      seenNow = [];
      pool = ids.where((id) => id != currentId || ids.length == 1).toList();
    }
    if (preferHard) {
      final hard = pool
          .where((id) => library.firstWhere((f) => f.id == id).hard)
          .toList();
      if (hard.isNotEmpty) pool = hard;
    }
    final random = math.Random(cycleNow * 7919 + seenNow.length * 31 + 17);
    final pick = pool[random.nextInt(pool.length)];
    return copyWith(
      currentId: pick,
      shownAt: now,
      seen: [...seenNow, pick],
      cycle: cycleNow,
    );
  }

  RealityCheckState withWeight(WeightEntry entry) {
    if (!WeightEntry.isValidKg(entry.kg)) {
      throw ArgumentError(
        'Weight must be ${WeightEntry.minKg.round()}–'
        '${WeightEntry.maxKg.round()} kg.',
      );
    }
    return copyWith(
      weights: [...weights.where((w) => w.id != entry.id), entry],
    );
  }

  RealityCheckState withoutWeight(String id) =>
      copyWith(weights: weights.where((w) => w.id != id).toList());

  /// Imports merge weights by id; local preferences and rotation stay.
  RealityCheckState mergeImported(RealityCheckState other) {
    final ids = weights.map((w) => w.id).toSet();
    return copyWith(
      weights: [...weights, ...other.weights.where((w) => ids.add(w.id))],
    );
  }

  Map<String, Object?> toJson() => {
    'homeCard': homeCard,
    'afterLog': afterLog,
    'notify': notify,
    'currentId': currentId,
    'shownAt': shownAt?.toIso8601String(),
    'seen': seen,
    'cycle': cycle,
    'weights': sortedWeights.map((w) => w.toJson()).toList(),
  };

  /// Missing or malformed values fall back to defaults; never throws.
  factory RealityCheckState.fromJson(Object? raw) {
    if (raw is! Map) return const RealityCheckState();
    final seen = raw['seen'];
    final weights = raw['weights'];
    final cycle = raw['cycle'];
    final currentId = raw['currentId'];
    return RealityCheckState(
      homeCard: raw['homeCard'] != false,
      afterLog: raw['afterLog'] != false,
      notify: raw['notify'] == true,
      currentId: currentId is String ? currentId : null,
      shownAt: DateTime.tryParse(raw['shownAt']?.toString() ?? ''),
      seen: seen is List ? seen.whereType<String>().toList() : const [],
      cycle: cycle is int && cycle >= 0 ? cycle : 0,
      weights: weights is List
          ? weights.map(WeightEntry.fromJson).whereType<WeightEntry>().toList()
          : const [],
    );
  }
}
