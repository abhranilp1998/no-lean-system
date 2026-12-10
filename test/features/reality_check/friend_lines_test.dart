import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/reality_check/domain/friend_lines.dart';
import 'package:no_lean/features/reality_check/domain/reality_check_state.dart';
import 'package:no_lean/features/reality_check/domain/reality_notifications.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/recovery_fakes.dart';

final now = DateTime(2026, 12, 8, 21);

const bodyLineIds = {
  'ap_13_fittest_guy',
  'ap_14_look_at_you',
  'ap_15_you_let_it',
  'ap_16_stud',
  'ap_17_that_guy',
  'ap_18_sedated',
  'ap_19_no_excuses',
  'ap_20_comeback',
};

final substance = RegExp(
  r'\b(lean|codeine|syrups?|opioids?|benzos?|promethazine|chlorpheniramine|morphine|drugs?|ndps|addict\w*|overdose|alcohol|weed|ganja)\b',
  caseSensitive: false,
);
final phone = RegExp(r'\+?\d[\d \-]{5,}\d');
final helpline = RegExp(
  r'helpline|toll.?free|\b112\b|\b108\b',
  caseSensitive: false,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'about 12 starter lines plus 8 body lines, unique ids, every line in-app',
    () {
      final body = friendLines.where((l) => bodyLineIds.contains(l.id));
      final starter = friendLines.where((l) => !bodyLineIds.contains(l.id));
      expect(starter.length, inInclusiveRange(10, 14));
      expect(body.length, bodyLineIds.length);
      expect(friendLinesById.length, friendLines.length);
      for (final l in friendLines) {
        expect(l.text.trim(), isNotEmpty);
        expect(l.places.contains(FriendPlace.home), isTrue, reason: l.id);
      }
      for (final l in starter) {
        expect(l.places.contains(FriendPlace.afterLog), isTrue, reason: l.id);
      }
    },
  );

  test('body lines are Home only: never after a log, never a notification', () {
    for (final id in bodyLineIds) {
      final l = friendLinesById[id]!;
      expect(l.places, {FriendPlace.home}, reason: id);
    }
    final after = friendLinesFor(FriendPlace.afterLog).map((l) => l.id);
    final notify = friendLinesFor(FriendPlace.notification).map((l) => l.id);
    expect(after.toSet().intersection(bodyLineIds), isEmpty);
    expect(notify.toSet().intersection(bodyLineIds), isEmpty);
  });

  test('no phone-like numbers, helplines or insults in AP lines', () {
    final insult = RegExp(
      r'\b(idiot|stupid|loser|junkie|pathetic|dumb)\b',
      caseSensitive: false,
    );
    final fluff = RegExp(
      r"you'?ve got this|proud of you",
      caseSensitive: false,
    );
    for (final l in friendLines) {
      expect(phone.hasMatch(l.text), isFalse, reason: l.id);
      expect(helpline.hasMatch(l.text), isFalse, reason: l.id);
      expect(insult.hasMatch(l.text), isFalse, reason: l.id);
      expect(fluff.hasMatch(l.text), isFalse, reason: l.id);
    }
  });

  test('notification-eligible AP lines never name a substance', () {
    final lines = friendLinesFor(FriendPlace.notification);
    expect(lines, isNotEmpty);
    expect(lines.any((l) => l.id == 'ap_01_built_this'), isFalse);
    for (final l in lines) {
      expect(substance.hasMatch(l.text), isFalse, reason: '${l.id}: ${l.text}');
    }
  });

  test('Home: 2 facts, then 1 AP line; no repeats within each deck', () {
    var s = const RealityCheckState();
    final kinds = <String>[];
    final facts = <String>[];
    final friends = <String>[];
    for (var i = 0; i < 33; i++) {
      s = s.nextHome(now.add(Duration(hours: 6 * i)));
      if (s.homeShowsFriend) {
        kinds.add('ap');
        friends.add(s.currentFriendId!);
      } else {
        kinds.add('fact');
        facts.add(s.currentId!);
      }
    }
    for (var i = 0; i < kinds.length; i++) {
      expect(
        kinds[i],
        (i + 1) % 3 == 0 ? 'ap' : 'fact',
        reason: 'turn ${i + 1}',
      );
    }
    expect(kinds.where((k) => k == 'ap').length, 11);
    // Each deck: no repeat until exhausted.
    final homeFriends = friendLinesFor(FriendPlace.home).length;
    final first = friends.take(homeFriends).toList();
    expect(first.toSet().length, first.length);
    for (var i = 1; i < friends.length; i++) {
      expect(friends[i], isNot(friends[i - 1]));
    }
    for (var i = 1; i < facts.length; i++) {
      expect(facts[i], isNot(facts[i - 1]));
    }
  });

  test('toggle off: Home and notices are facts only', () {
    var s = const RealityCheckState(friendLines: false);
    for (var i = 0; i < 9; i++) {
      s = s.nextHome(now.add(Duration(hours: 6 * i)));
      expect(s.homeShowsFriend, isFalse);
      expect(s.current, isNotNull);
    }
    final withAp = planRealityNotices(
      now: now,
      window: const RiskWindow.defaultWindow(),
      includeFriendLines: true,
    );
    final withoutAp = planRealityNotices(
      now: now,
      window: const RiskWindow.defaultWindow(),
    );
    bool isAp(RealityNotice n) => n.factId.startsWith('ap_');
    expect(withAp.where(isAp), isNotEmpty);
    expect(withoutAp.any(isAp), isFalse);
    for (final n in withAp.where(isAp)) {
      expect(substance.hasMatch(n.body), isFalse, reason: n.body);
    }
    // Alternates by calendar day.
    for (var i = 1; i < withAp.length; i++) {
      expect(isAp(withAp[i]), isNot(isAp(withAp[i - 1])));
    }
    final named = planRealityNotices(
      now: now,
      window: const RiskWindow.defaultWindow(),
      includeFriendLines: true,
      friendName: 'Sunny',
    );
    expect(named.where(isAp).every((n) => n.body.endsWith(' ~ Sunny')), isTrue);
    expect(friendSignature('  '), 'AP');
    expect(friendSignature(null), 'AP');
    expect(friendSignLine(null), '~ AP');
    expect(friendSignLine('Sunny'), '~ Sunny');
    expect(withAp.where(isAp).every((n) => n.body.endsWith(' ~ AP')), isTrue);
    expect(withAp.any((n) => n.body.contains('—')), isFalse);
  });

  test('after-log AP line advances its own deck without repeats', () {
    var s = const RealityCheckState();
    final seen = <String>[];
    for (var i = 0; i < friendLinesFor(FriendPlace.afterLog).length; i++) {
      s = s.nextAfterLogFriend();
      seen.add(s.currentFriendId!);
    }
    expect(seen.toSet().length, seen.length);
  });

  test('old realityCheck data without the new fields loads with defaults', () {
    final s = RealityCheckState.fromJson({
      'homeCard': true,
      'afterLog': false,
      'notify': true,
      'currentId': 'danger_codeine_mg',
      'seen': ['danger_codeine_mg'],
      'cycle': 0,
      'weights': [],
    });
    expect(s.friendLines, isTrue);
    expect(s.homeTurn, 0);
    expect(s.currentFriendId, isNull);
    expect(s.friendSeen, isEmpty);
    expect(s.afterLog, isFalse);
    expect(s.notify, isTrue);
    expect(s.currentId, 'danger_codeine_mg');
  });

  test(
    'v18 state saves and reloads AP-line settings without a version bump',
    () async {
      final store = MemoryRecoveryStore(
        jsonEncode({
          'stateVersion': 18,
          'events': [],
          'realityCheck': {
            'currentId': 'body_gut',
            'seen': ['body_gut'],
          },
        }),
      );
      RecoveryController make() => RecoveryController(
        store: store,
        relapseLock: FakeRelapseLock(),
        now: () => now,
        scheduleRealityNotices: (_) async {},
      );
      final c = make();
      await c.load();
      expect(c.realityCheck.friendLines, isTrue);
      await c.setRealityCheckPrefs(friendLines: false);
      await c.rotateRealityFact(force: true);
      final again = make();
      await again.load();
      expect(again.realityCheck.friendLines, isFalse);
      expect(again.realityCheck.homeTurn, 1);
      final saved = jsonDecode(store.value!) as Map<String, dynamic>;
      expect(saved['stateVersion'], 21);
    },
  );
}
