import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../../sessions/domain/focus_session.dart';
import '../services/restriction_gateway.dart';

class AppPickerScreen extends ConsumerStatefulWidget {
  const AppPickerScreen({super.key, required this.profileId});
  final String profileId;
  @override
  ConsumerState<AppPickerScreen> createState() => _AppPickerState();
}

class _AppPickerState extends ConsumerState<AppPickerScreen> {
  List<DeviceApp>? _apps;
  final Map<String, SelectedApp> _selected = {};
  String _query = '';
  String? _error;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    final profile = ref
        .read(workspaceProvider)
        .workspace
        .profiles
        .firstWhere((profile) => profile.id == widget.profileId);
    _selected.addEntries(
      profile.apps.map((app) => MapEntry(app.packageName, app)),
    );
    _load();
  }

  Future<void> _load() async {
    try {
      final apps = await ref.read(sessionProvider).gateway.apps();
      if (mounted) {
        setState(() {
          _apps = apps;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Apps could not be listed. Try again on Android.',
        );
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(sessionProvider)
          .setApps(widget.profileId, _selected.values.toList());
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Selection could not be saved. Please retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('Choose distracting apps')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Text(
                    'Only selected apps will be restricted during a running session. Essential apps and NO LEAN cannot be selected.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    enabled: !_saving,
                    decoration: const InputDecoration(labelText: 'Search apps'),
                    onChanged: (value) =>
                        setState(() => _query = value.toLowerCase()),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
            if (_apps == null)
              TextButton(onPressed: _load, child: const Text('Load apps')),
            Expanded(
              child: ListView(
                children: [
                  for (final deviceApp in _apps ?? <DeviceApp>[])
                    if (deviceApp.app.label.toLowerCase().contains(_query))
                      CheckboxListTile(
                        title: Text(deviceApp.app.label),
                        subtitle: Text(
                          deviceApp.protected
                              ? 'Essential app · always accessible'
                              : deviceApp.app.packageName,
                        ),
                        value: _selected.containsKey(deviceApp.app.packageName),
                        onChanged: deviceApp.protected || _saving
                            ? null
                            : (value) => setState(() {
                                if (value == true) {
                                  _selected[deviceApp.app.packageName] =
                                      deviceApp.app;
                                } else {
                                  _selected.remove(deviceApp.app.packageName);
                                }
                              }),
                      ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 12,
                children: [
                  TextButton(
                    onPressed: _saving ? null : () => setState(_selected.clear),
                    child: const Text('Clear selection'),
                  ),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(
                      _saving ? 'Saving…' : 'Save ${_selected.length} apps',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
