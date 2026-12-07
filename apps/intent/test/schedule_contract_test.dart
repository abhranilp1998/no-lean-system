import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intent/features/context/domain/context_rules.dart';

void main() {
  test('Dart uses the same 16 recurrence vectors as native enforcement', () {
    var count = 0;
    for (final line
        in File('test/fixtures/schedule_cases.tsv')
            .readAsLinesSync()
            .where((line) => line.isNotEmpty && !line.startsWith('#'))) {
      final f = line.split('\t');
      final rule = ScheduleRule(
        id: 'r',
        name: 'Rule',
        goalId: 'g',
        weekdays: f[5].split(',').map(int.parse),
        startMinute: int.parse(f[3]),
        endMinute: int.parse(f[4]),
        enabled: true,
        skippedDate: f[8] == '-' ? null : f[8],
      );
      expect(
        rule.occurrence(
          LocalMoment(
            dateKey: f[6],
            previousDateKey: f[7],
            weekday: int.parse(f[1]),
            minute: int.parse(f[2]),
            zone: 'test',
          ),
        ),
        f[9] == '-' ? null : f[9],
        reason: f[0],
      );
      count++;
    }
    expect(count, 16);
  });
}
