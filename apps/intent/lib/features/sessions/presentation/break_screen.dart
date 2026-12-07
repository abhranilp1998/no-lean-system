import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/session_controller.dart';

class BreakScreen extends ConsumerStatefulWidget {
  const BreakScreen({super.key});
  @override
  ConsumerState<BreakScreen> createState() => _BreakState();
}

class _BreakState extends ConsumerState<BreakScreen> {
  final _reason = TextEditingController();
  String? _package;
  int _minutes = 5;
  bool _saving = false;
  String? _error;
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_reason.text.trim().isEmpty || _package == null) {
      setState(() => _error = 'Choose an app and enter a reason.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(sessionProvider)
          .takeBreak(_package!, _reason.text, minutes: _minutes);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error is StateError
              ? error.message.toString()
              : 'Break could not be saved. Refresh your session and retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).active;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('A deliberate break')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Allow one selected app for up to five minutes. Other selected apps remain restricted. The session timer keeps running.',
              ),
              const SizedBox(height: 24),
              DropdownButtonFormField<String>(
                initialValue: _package,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'App for this break',
                ),
                items: [
                  for (final app in session?.apps ?? [])
                    DropdownMenuItem(
                      value: app.packageName,
                      child: Text(app.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _package = value),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _reason,
                enabled: !_saving,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Why do you need this app?',
                ),
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<int>(
                initialValue: 5,
                decoration: const InputDecoration(labelText: 'Minutes'),
                items: [
                  for (final minutes in [1, 3, 5])
                    DropdownMenuItem(
                      value: minutes,
                      child: Text('$minutes minutes'),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _minutes = value!),
              ),
              if (_error != null) Text(_error!),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving || session == null ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Allow this app temporarily'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
