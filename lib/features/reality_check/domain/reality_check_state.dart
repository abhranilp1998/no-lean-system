import 'dart:math' as math;

import 'body_baseline.dart';
import 'friend_lines.dart';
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
/// (state v18 `realityCheck`, backup v13 `realityCheck`). Receipt keys are
/// optional: older realityCheck data loads with receipts on and an empty deck.
///
/// Rotation: every fact is shown once before any repeats. [seen] holds the
/// ids shown in the current cycle; when every fact has been seen the cycle
/// starts again (and never repeats the fact just shown back to back).
class RealityCheckState {
  const RealityCheckState({
    this.homeCard = true,
    this.afterLog = true,
    this.notify = false,
    this.ambush = false,
    this.currentId,
    this.shownAt,
    this.seen = const [],
    this.cycle = 0,
    this.weights = const [],
    this.friendLines = true,
    this.homeTurn = 0,
    this.currentFriendId,
    this.friendSeen = const [],
    this.friendCycle = 0,
    this.receipts = true,
    this.currentReceiptId,
    this.receiptSeen = const [],
    this.receiptCycle = 0,
    this.body,
  });

  /// Rotating fact on Home.
  final bool homeCard;

  /// A hard fact right after he logs a use.
  final bool afterLog;

  /// Optional daily fact notification inside the risk window. Off by
  /// default: notifications are opt-in.
  final bool notify;

  /// Opt-in local reminder for the hours supported by the log.
  final bool ambush;

  final String? currentId;
  final DateTime? shownAt;
  final List<String> seen;
  final int cycle;
  final List<WeightEntry> weights;

  /// Show AP's own lines (mixed with facts). On by default.
  final bool friendLines;

  /// Home rotations so far. Every [homeFriendEvery]th shows an AP line.
  final int homeTurn;

  /// AP line deck (separate no-repeat rotation from the facts).
  final String? currentFriendId;
  final List<String> friendSeen;
  final int friendCycle;

  /// Receipts from his own log (computed live, see receipts.dart). On by
  /// default.
  final bool receipts;

  /// Receipt deck: ids shown this cycle. Receipts are dealt strongest
  /// first, each once before any repeat.
  final String? currentReceiptId;
  final List<String> receiptSeen;
  final int receiptCycle;

  /// Optional "fit" baseline for the then-vs-now body receipts. Null (the
  /// default, and for every older state or backup) means no body receipts.
  /// An additive key inside `realityCheck`: older builds ignore it.
  final BodyBaseline? body;

  /// Home: 2 facts, then 1 AP line. With receipts on (and his data
  /// supporting at least one), the 2nd of every 3 is a receipt instead.
  static const homeFriendEvery = 3;
  static const homeReceiptTurn = 2;

  /// Home rotates to a new fact after this long, or on NEXT.
  static const rotateAfter = Duration(hours: 6);

  RealityFact? get current =>
      currentId == null ? null : realityFactsById[currentId];

  FriendLine? get currentFriend =>
      currentFriendId == null ? null : friendLinesById[currentFriendId];

  /// Whether the Home card is on a receipt turn (the UI still checks the
  /// receipt is supported by today's data, and falls back to the fact).
  bool get homeShowsReceipt =>
      receipts &&
      homeTurn % homeFriendEvery == homeReceiptTurn &&
      currentReceiptId != null;

  /// Whether the Home card is showing an AP line right now.
  bool get homeShowsFriend =>
      friendLines && homeTurn % homeFriendEvery == 0 && currentFriend != null;

  List<WeightEntry> get sortedWeights =>
      [...weights]..sort((a, b) => a.at.compareTo(b.at));

  RealityCheckState copyWith({
    bool? homeCard,
    bool? afterLog,
    bool? notify,
    bool? ambush,
    String? currentId,
    DateTime? shownAt,
    List<String>? seen,
    int? cycle,
    List<WeightEntry>? weights,
    bool? friendLines,
    int? homeTurn,
    String? currentFriendId,
    List<String>? friendSeen,
    int? friendCycle,
    bool? receipts,
    String? currentReceiptId,
    List<String>? receiptSeen,
    int? receiptCycle,
    BodyBaseline? body,
    bool clearBody = false,
  }) => RealityCheckState(
    homeCard: homeCard ?? this.homeCard,
    afterLog: afterLog ?? this.afterLog,
    notify: notify ?? this.notify,
    ambush: ambush ?? this.ambush,
    currentId: currentId ?? this.currentId,
    shownAt: shownAt ?? this.shownAt,
    seen: seen ?? this.seen,
    cycle: cycle ?? this.cycle,
    weights: weights ?? this.weights,
    friendLines: friendLines ?? this.friendLines,
    homeTurn: homeTurn ?? this.homeTurn,
    currentFriendId: currentFriendId ?? this.currentFriendId,
    friendSeen: friendSeen ?? this.friendSeen,
    friendCycle: friendCycle ?? this.friendCycle,
    receipts: receipts ?? this.receipts,
    currentReceiptId: currentReceiptId ?? this.currentReceiptId,
    receiptSeen: receiptSeen ?? this.receiptSeen,
    receiptCycle: receiptCycle ?? this.receiptCycle,
    body: clearBody ? null : (body ?? this.body),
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

  /// One Home rotation: advances the fact deck, or on every 3rd rotation
  /// the AP-line deck (when AP lines are on). Both decks show every item
  /// once before any repeat.
  ///
  /// With receipts on and [receiptIds] not empty, the 2nd of every 3
  /// rotations deals the receipt deck instead of a fact.
  RealityCheckState nextHome(
    DateTime now, {
    List<String> receiptIds = const [],
  }) {
    final turn = homeTurn + 1;
    if (receipts &&
        receiptIds.isNotEmpty &&
        turn % homeFriendEvery == homeReceiptTurn) {
      return nextReceipt(receiptIds).copyWith(homeTurn: turn, shownAt: now);
    }
    if (friendLines && turn % homeFriendEvery == 0) {
      final drawn = _drawFriend(FriendPlace.home);
      return copyWith(
        homeTurn: turn,
        shownAt: now,
        currentFriendId: drawn.$1,
        friendSeen: drawn.$2,
        friendCycle: drawn.$3,
      );
    }
    // A fact turn: advance the fact deck.
    final base = next(now);
    return base.copyWith(homeTurn: turn, shownAt: now);
  }

  /// Draws the next AP line allowed in [place], skipping repeats.
  (String?, List<String>, int) _drawFriend(
    FriendPlace place, {
    String? notThis,
  }) {
    final ids = friendLinesFor(place).map((l) => l.id).toList();
    if (ids.isEmpty) return (currentFriendId, friendSeen, friendCycle);
    final known = ids.toSet();
    var seenNow = friendSeen.where(known.contains).toList();
    var cycleNow = friendCycle;
    var pool = ids.where((id) => !seenNow.contains(id)).toList();
    if (pool.isEmpty) {
      cycleNow += 1;
      seenNow = [];
      final avoid = notThis ?? currentFriendId;
      pool = ids.where((id) => id != avoid || ids.length == 1).toList();
    }
    final random = math.Random(cycleNow * 6151 + seenNow.length * 29 + 5);
    final pick = pool[random.nextInt(pool.length)];
    return (pick, [...seenNow, pick], cycleNow);
  }

  /// Deals the next receipt from [ids] (strongest first), skipping ones
  /// already shown this cycle. Ids his data no longer supports are simply
  /// not dealt, so the deck survives his numbers changing.
  RealityCheckState nextReceipt(List<String> ids) {
    if (!receipts || ids.isEmpty) return this;
    // Home and after-log deal from different subsets; ids outside [ids]
    // keep their seen mark.
    final known = ids.toSet();
    var seenNow = [...receiptSeen];
    var cycleNow = receiptCycle;
    var pool = ids.where((id) => !seenNow.contains(id)).toList();
    if (pool.isEmpty) {
      cycleNow += 1;
      seenNow = seenNow.where((id) => !known.contains(id)).toList();
      pool = ids
          .where((id) => id != currentReceiptId || ids.length == 1)
          .toList();
    }
    final pick = pool.first;
    return copyWith(
      currentReceiptId: pick,
      receiptSeen: [...seenNow, pick],
      receiptCycle: cycleNow,
    );
  }

  /// Next AP line for the after-log sheet; advances the AP deck.
  RealityCheckState nextAfterLogFriend() {
    if (!friendLines) return this;
    final drawn = _drawFriend(FriendPlace.afterLog);
    return copyWith(
      currentFriendId: drawn.$1,
      friendSeen: drawn.$2,
      friendCycle: drawn.$3,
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

  /// Imports merge weights by id; local preferences and rotation stay. The
  /// body baseline is taken from the backup when this phone has none, or
  /// when the backup's was edited later.
  RealityCheckState mergeImported(RealityCheckState other) {
    final ids = weights.map((w) => w.id).toSet();
    final theirs = other.body;
    final mine = body;
    final takeBody =
        theirs != null &&
        (mine == null || theirs.updatedAt.isAfter(mine.updatedAt));
    return copyWith(
      weights: [...weights, ...other.weights.where((w) => ids.add(w.id))],
      body: takeBody ? theirs : null,
    );
  }

  Map<String, Object?> toJson() => {
    'homeCard': homeCard,
    'afterLog': afterLog,
    'notify': notify,
    'ambush': ambush,
    'currentId': currentId,
    'shownAt': shownAt?.toIso8601String(),
    'seen': seen,
    'cycle': cycle,
    'weights': sortedWeights.map((w) => w.toJson()).toList(),
    'friendLines': friendLines,
    'homeTurn': homeTurn,
    'currentFriendId': currentFriendId,
    'friendSeen': friendSeen,
    'friendCycle': friendCycle,
    'receipts': receipts,
    'currentReceiptId': currentReceiptId,
    'receiptSeen': receiptSeen,
    'receiptCycle': receiptCycle,
    if (body != null) 'body': body!.toJson(),
  };

  /// Missing or malformed values fall back to defaults; never throws.
  factory RealityCheckState.fromJson(Object? raw) {
    if (raw is! Map) return const RealityCheckState();
    final seen = raw['seen'];
    final weights = raw['weights'];
    final cycle = raw['cycle'];
    final currentId = raw['currentId'];
    final homeTurn = raw['homeTurn'];
    final friendSeen = raw['friendSeen'];
    final friendCycle = raw['friendCycle'];
    final currentFriendId = raw['currentFriendId'];
    final currentReceiptId = raw['currentReceiptId'];
    final receiptSeen = raw['receiptSeen'];
    final receiptCycle = raw['receiptCycle'];
    return RealityCheckState(
      receipts: raw['receipts'] != false,
      currentReceiptId: currentReceiptId is String ? currentReceiptId : null,
      receiptSeen: receiptSeen is List
          ? receiptSeen.whereType<String>().toList()
          : const [],
      receiptCycle: receiptCycle is int && receiptCycle >= 0 ? receiptCycle : 0,
      friendLines: raw['friendLines'] != false,
      homeTurn: homeTurn is int && homeTurn >= 0 ? homeTurn : 0,
      currentFriendId: currentFriendId is String ? currentFriendId : null,
      friendSeen: friendSeen is List
          ? friendSeen.whereType<String>().toList()
          : const [],
      friendCycle: friendCycle is int && friendCycle >= 0 ? friendCycle : 0,
      homeCard: raw['homeCard'] != false,
      afterLog: raw['afterLog'] != false,
      notify: raw['notify'] == true,
      ambush: raw['ambush'] == true,
      currentId: currentId is String ? currentId : null,
      shownAt: DateTime.tryParse(raw['shownAt']?.toString() ?? ''),
      seen: seen is List ? seen.whereType<String>().toList() : const [],
      cycle: cycle is int && cycle >= 0 ? cycle : 0,
      weights: weights is List
          ? weights.map(WeightEntry.fromJson).whereType<WeightEntry>().toList()
          : const [],
      body: BodyBaseline.fromJson(raw['body']),
    );
  }
}
