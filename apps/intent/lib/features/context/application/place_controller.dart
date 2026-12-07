import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../planning/application/workspace_controller.dart';
import '../domain/place_observation.dart';
import '../services/place_gateway.dart';

final placeProvider = ChangeNotifierProvider<PlaceController>(
  (ref) => PlaceController(
    ref.read(workspaceProvider),
    ref.read(placeGatewayProvider),
  ),
);

class PlaceController extends ChangeNotifier {
  PlaceController(this.workspace, this.gateway) {
    workspace.addListener(_workspaceChanged);
  }
  final WorkspaceController workspace;
  final PlaceGateway gateway;
  PlaceObservation? observation;
  String message = 'No location checked. Suggestions are optional.';
  bool checking = false;
  bool _disposed = false;
  int _generation = 0;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _workspaceChanged() {
    if (!workspace.workspace.placeSuggestionsEnabled || workspace.demoEnabled) {
      _generation++;
      observation = null;
      final source = gateway;
      if (checking && source is CancellablePlaceGateway) {
        unawaited(
          (source as CancellablePlaceGateway).cancel().catchError(
            (Object _) {},
          ),
        );
      }
    }
  }

  Future<void> requestAccess() async {
    try {
      final allowed = await gateway.requestAccess();
      message = allowed
          ? 'Access allowed. Check nearby places when ready.'
          : 'Location access was not allowed. Plans and timers still work.';
    } catch (_) {
      message =
          'Location access is unavailable. You can still plan without it.';
    }
    _notify();
  }

  Future<void> refresh() async {
    if (checking ||
        workspace.status != WorkspaceStatus.ready ||
        workspace.demoEnabled ||
        !workspace.workspace.placeSuggestionsEnabled) {
      return;
    }
    checking = true;
    final generation = ++_generation;
    _notify();
    try {
      final fix = await gateway.check();
      if (generation == _generation &&
          workspace.workspace.placeSuggestionsEnabled &&
          !workspace.demoEnabled) {
        observation = fix;
        message = fix == null
            ? 'No fresh fix available. Check location access/services and try again.'
            : 'Location checked. Only a fresh, confidently inside fix produces a suggestion.';
      }
    } catch (_) {
      if (generation == _generation) {
        observation = null;
        message =
            'Location is unavailable or access is off. Nothing was inferred.';
      }
    } finally {
      checking = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    workspace.removeListener(_workspaceChanged);
    super.dispose();
  }
}
