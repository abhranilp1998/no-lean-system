import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../application/context_controller.dart';
import '../application/place_controller.dart';
import '../domain/context_rules.dart';

class PlaceEditor extends ConsumerStatefulWidget {
  const PlaceEditor({super.key, this.place});
  final SavedPlace? place;
  @override
  ConsumerState<PlaceEditor> createState() => _PlaceEditorState();
}

class _PlaceEditorState extends ConsumerState<PlaceEditor> {
  final _name = TextEditingController(),
      _lat = TextEditingController(),
      _lon = TextEditingController(),
      _radius = TextEditingController(text: '200');
  String? _goal, _error;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    final place = widget.place;
    _goal =
        place?.goalId ?? ref.read(workspaceProvider).workspace.goals.first.id;
    if (place != null) {
      _name.text = place.name;
      _lat.text = '${place.latitude}';
      _lon.text = '${place.longitude}';
      _radius.text = '${place.radiusMeters}';
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _lat, _lon, _radius]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _useLocation() async {
    final places = ref.read(placeProvider);
    await places.refresh();
    await ref.read(sessionProvider).refresh();
    final fix = places.observation, clock = ref.read(sessionProvider).now;
    if (!mounted) return;
    if (fix == null || clock == null || !fix.freshAt(clock)) {
      setState(
        () => _error = 'Enable place suggestions/access and obtain a fresh fix first. Coordinates can also be entered manually.',
      );
      return;
    }
    setState(() {
      _lat.text = '${fix.latitude}';
      _lon.text = '${fix.longitude}';
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final controller = ref.read(contextRulesProvider);
      await controller.savePlace(
        SavedPlace(
          id: widget.place?.id ?? controller.newId(),
          name: _name.text.trim(),
          goalId: _goal!,
          latitude: double.parse(_lat.text.trim()),
          longitude: double.parse(_lon.text.trim()),
          radiusMeters: double.parse(_radius.text.trim()),
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Enter a name, valid coordinates and a radius from 100 to 2000 metres. Your previous places are unchanged.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceProvider).workspace;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('A place for your intention')),
        body: SafeArea(
          child: PageLayout(
            children: [
              const Text(
                'A named place is stored only in Intent. Location suggestions never restrict apps or start sessions automatically.',
              ),
              TextField(
                controller: _name,
                enabled: !_saving,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Place name'),
              ),
              DropdownButtonFormField<String>(
                initialValue: _goal,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Suggested intention',
                ),
                items: [
                  for (final goal in state.goals)
                    DropdownMenuItem(
                      value: goal.id,
                      child: Text(goal.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _goal = value),
              ),
              TextField(
                controller: _lat,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(labelText: 'Latitude'),
              ),
              TextField(
                controller: _lon,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(labelText: 'Longitude'),
              ),
              TextField(
                controller: _radius,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Radius in metres (100–2000)',
                ),
              ),
              TextButton(
                onPressed: _saving ? null : _useLocation,
                child: const Text('Use a fresh current position'),
              ),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save place'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
