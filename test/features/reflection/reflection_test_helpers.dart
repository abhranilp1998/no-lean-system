import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/relapse_log_entry.dart';

RecoveryEvent ev(
  RecoveryEventType type,
  DateTime at, [
  Map<String, dynamic> metadata = const {},
]) => RecoveryEvent.create(type: type, timestamp: at, metadata: metadata);

RecoveryEvent slip(
  DateTime at, {
  RelapseType type = RelapseType.fullLean,
  double? cost,
  List<String> tags = const [],
}) => ev(RecoveryEventType.relapse, at, {
  'relapseType': type.name,
  'note': 'after work, same corner again',
  'cost': ?cost,
  if (tags.isNotEmpty) 'contextTags': tags,
});

RecoveryEvent pledge(DateTime at) => ev(RecoveryEventType.pledge, at);
RecoveryEvent checkIn(DateTime at) => ev(RecoveryEventType.cleanCheckIn, at);
RecoveryEvent craving(DateTime at, {int intensity = 7}) => ev(
  RecoveryEventType.craving,
  at,
  {'intensity': intensity, 'trigger': 'After work'},
);
RecoveryEvent start(DateTime at) => ev(RecoveryEventType.recoveryStart, at);
