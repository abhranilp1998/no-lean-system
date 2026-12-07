import 'dart:math' as math;

import '../../sessions/domain/focus_session.dart';
import 'context_rules.dart';

class PlaceObservation {
  const PlaceObservation({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.elapsedMs,
    required this.bootId,
  });
  final double latitude, longitude, accuracyMeters;
  final int elapsedMs;
  final String bootId;
  bool freshAt(ClockPoint now) =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180 &&
      accuracyMeters.isFinite &&
      accuracyMeters >= 0 &&
      now.bootId == bootId &&
      now.elapsedMs >= elapsedMs &&
      now.elapsedMs - elapsedMs <= 120000;
}

enum PlacePresence { inside, outside, uncertain, unknown }

PlacePresence presenceAt(
  SavedPlace place,
  PlaceObservation? fix,
  ClockPoint now,
) {
  if (fix == null || !fix.freshAt(now)) return PlacePresence.unknown;
  double radians(double value) => value * math.pi / 180;
  final lat = radians(place.latitude - fix.latitude),
      lon = radians(place.longitude - fix.longitude);
  final a =
      math.pow(math.sin(lat / 2), 2) +
      math.cos(radians(place.latitude)) *
          math.cos(radians(fix.latitude)) *
          math.pow(math.sin(lon / 2), 2);
  final distance = 6371000 * 2 * math.asin(math.sqrt(a.clamp(0, 1)));
  if (distance + fix.accuracyMeters <= place.radiusMeters) {
    return PlacePresence.inside;
  }
  if (distance - fix.accuracyMeters > place.radiusMeters) {
    return PlacePresence.outside;
  }
  return PlacePresence.uncertain;
}
