import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/cravings/domain/urge_ride.dart';
import 'package:no_lean/features/reality_check/domain/recovery_receipts.dart';
import 'package:no_lean/features/tell/domain/tell_assessment.dart';
import 'package:no_lean/features/tell/domain/tell_classifier.dart';

void main() {
  test('reported tiredness and skipped meal become actionable conditions', () {
    final result = classifyTell('Slept four hours and skipped dinner.');
    expect(result.kind, TellKind.condition);
    expect(result.conditions, [TellCondition.tired, TellCondition.hungry]);
    final reply = assessTell(
      result: result,
      hours: const DangerHours(19, 3, 4, 5),
      worked: WhatWorkedStats([]),
      now: DateTime(2026, 12, 9, 18, 30),
    );
    expect(reply, contains('4 of 5 recent logged slips'));
    expect(reply, contains('rest'));
    expect(reply, contains('meal'));
  });

  test('a normal plan or satisfied appetite is not a craving', () {
    expect(classifyTell('I want to go for a jog').kind, TellKind.other);
    expect(classifyTell('I was craving dinner').kind, TellKind.other);
    expect(classifyTell('I’m about to buy groceries').kind, TellKind.other);
    expect(classifyTell('I am not lonely').kind, TellKind.other);
  });

  test(
    'an urgent report beats an urge, and a post-use reply stays factual',
    () {
      expect(classifyTell('I used and I can’t breathe').kind, TellKind.urgent);
      final reply = assessTell(
        result: classifyTell('I used again'),
        hours: const DangerHours(19, 3, 4, 5),
        worked: WhatWorkedStats([]),
        now: DateTime(2026, 12, 9, 19, 30),
      );
      expect(reply, contains('Write down what you took and when'));
      expect(reply, contains('SOS contact'));
      expect(reply, isNot(contains('4 of 5')));
    },
  );
}
