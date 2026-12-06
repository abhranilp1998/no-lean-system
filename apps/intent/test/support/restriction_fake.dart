import 'package:intent/features/context/domain/context_rules.dart';
import 'package:intent/features/restrictions/services/restriction_gateway.dart';
import 'package:intent/features/sessions/domain/focus_session.dart';

class FakeRestrictionGateway implements RestrictionGateway {
  int elapsed = 100000;
  int utc = 1796644800000;
  String boot = 'boot-1';
  bool permissions = true;
  bool failApply = false;
  int revision = -1;
  LocalMoment? localOverride;
  bool armed(Map<String, Object?>? value) =>
      value?['enabled'] == true ||
      ((value?['schedules'] as List?) ?? []).any(
        (rule) =>
            rule['enabled'] == true && (rule['packages'] as List).isNotEmpty,
      );
  Map<String, Object?>? policy;
  final applied = <Map<String, Object?>>[];
  void advance(int milliseconds) {
    elapsed += milliseconds;
    utc += milliseconds;
  }

  @override
  Future<RestrictionStatus> status() async => RestrictionStatus(
    clock: ClockPoint(utcMs: utc, elapsedMs: elapsed, bootId: boot),
    supported: true,
    usageAccess: permissions,
    overlay: permissions,
    notifications: permissions,
    local:
        localOverride ??
        LocalMoment.fromDate(
          DateTime.fromMillisecondsSinceEpoch(utc, isUtc: true),
        ),
    running: armed(policy) && permissions,
    revision: revision,
    heartbeatElapsedMs: elapsed,
  );
  @override
  Future<void> apply(Map<String, Object?> value) async {
    if (failApply || (!permissions && armed(value))) {
      throw StateError('native unavailable');
    }
    policy = value;
    revision = value['revision'] as int;
    applied.add(value);
  }

  @override
  Future<List<DeviceApp>> apps() async => const [
    DeviceApp(SelectedApp('example.app.one', 'Distraction One')),
    DeviceApp(SelectedApp('example.app.two', 'Distraction Two')),
    DeviceApp(SelectedApp('com.android.settings', 'Settings'), protected: true),
    DeviceApp(SelectedApp('com.nolean.no_lean', 'NO LEAN'), protected: true),
  ];
  @override
  Future<void> requestAccess(String kind) async {}
}
