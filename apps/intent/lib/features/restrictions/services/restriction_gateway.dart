import '../../context/domain/context_rules.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sessions/domain/focus_session.dart';

class DeviceApp {
  const DeviceApp(this.app, {this.protected = false});
  final SelectedApp app;
  final bool protected;
}

class RestrictionStatus {
  const RestrictionStatus({
    required this.clock,
    this.supported = false,
    this.usageAccess = false,
    this.overlay = false,
    this.notifications = false,
    this.running = false,
    this.revision = -1,
    this.heartbeatElapsedMs = 0,
    this.local,
  });
  final ClockPoint clock;
  final LocalMoment? local;
  final bool supported, usageAccess, overlay, notifications, running;
  final int revision, heartbeatElapsedMs;
  bool get permissionsReady =>
      supported && usageAccess && overlay && notifications;
  bool get healthy =>
      running &&
      heartbeatElapsedMs > 0 &&
      clock.elapsedMs >= heartbeatElapsedMs &&
      clock.elapsedMs - heartbeatElapsedMs < 30000;
}

abstract interface class RestrictionGateway {
  Future<RestrictionStatus> status();
  Future<List<DeviceApp>> apps();
  Future<void> apply(Map<String, Object?> policy);
  Future<void> requestAccess(String kind);
}

final restrictionGatewayProvider = Provider<RestrictionGateway>(
  (ref) => AndroidRestrictionGateway(),
);

class AndroidRestrictionGateway implements RestrictionGateway {
  static const channel = MethodChannel('intent/restrictions');
  final _uptime = Stopwatch()..start();
  final _process = DateTime.now().microsecondsSinceEpoch.toString();

  @override
  Future<RestrictionStatus> status() async {
    try {
      final json = Map<String, dynamic>.from(
        await channel.invokeMapMethod<String, dynamic>('status') ?? {},
      );
      return RestrictionStatus(
        clock: ClockPoint(
          utcMs: number(json, 'utcMs'),
          elapsedMs: number(json, 'elapsedMs'),
          bootId: text(json, 'bootId'),
        ),
        local: json['localDateKey'] is String
            ? LocalMoment(
                dateKey: text(json, 'localDateKey'),
                previousDateKey: text(json, 'previousDateKey'),
                weekday: number(json, 'weekday'),
                minute: number(json, 'minute'),
                zone: text(json, 'timeZone'),
              )
            : null,
        supported: true,
        usageAccess: json['usageAccess'] == true,
        overlay: json['overlay'] == true,
        notifications: json['notifications'] == true,
        running: json['running'] == true,
        revision: number(json, 'revision'),
        heartbeatElapsedMs: number(json, 'heartbeatElapsedMs'),
      );
    } on MissingPluginException {
      return RestrictionStatus(
        clock: ClockPoint(
          utcMs: DateTime.now().toUtc().millisecondsSinceEpoch,
          elapsedMs: _uptime.elapsedMilliseconds,
          bootId: 'unsupported-$_process',
        ),
      );
    }
  }

  @override
  Future<List<DeviceApp>> apps() async {
    final values = await channel.invokeListMethod<dynamic>('apps') ?? [];
    return values.map((value) {
      final map = Map<String, dynamic>.from(value as Map);
      return DeviceApp(
        SelectedApp(text(map, 'package'), text(map, 'label')),
        protected: map['protected'] == true,
      );
    }).toList();
  }

  @override
  Future<void> apply(Map<String, Object?> policy) async {
    await channel.invokeMethod<void>('apply', policy);
  }

  @override
  Future<void> requestAccess(String kind) =>
      channel.invokeMethod<void>('requestAccess', kind);
}
