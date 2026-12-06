import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/place_observation.dart';

abstract interface class PlaceGateway {
  Future<bool> requestAccess();
  Future<PlaceObservation?> check();
}

abstract interface class CancellablePlaceGateway {
  Future<void> cancel();
}

final placeGatewayProvider = Provider<PlaceGateway>(
  (ref) => AndroidPlaceGateway(),
);

class AndroidPlaceGateway implements PlaceGateway, CancellablePlaceGateway {
  static const channel = MethodChannel('intent/places');
  @override
  Future<void> cancel() => channel.invokeMethod<void>('cancel');
  @override
  Future<bool> requestAccess() async =>
      await channel.invokeMethod<bool>('requestAccess') ?? false;
  @override
  Future<PlaceObservation?> check() async {
    final map = await channel.invokeMapMethod<String, dynamic>('check');
    if (map == null) return null;
    return PlaceObservation(
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      accuracyMeters: (map['accuracy'] as num).toDouble(),
      elapsedMs: map['elapsedMs'] as int,
      bootId: map['bootId'] as String,
    );
  }
}
