import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/workspace_controller.dart';

class IntentionEditor extends ConsumerStatefulWidget {
  const IntentionEditor({super.key});

  @override
  ConsumerState<IntentionEditor> createState() => _IntentionEditorState();
}

class _IntentionEditorState extends ConsumerState<IntentionEditor> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _reason = TextEditingController();
  final _minutes = TextEditingController(text: '25');
  final _frequency = TextEditingController(text: '3');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _reason.dispose();
    _minutes.dispose();
    _frequency.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(workspaceProvider)
          .addIntention(
            title: _title.text,
            reason: _reason.text,
            durationMinutes: int.parse(_minutes.text.trim()),
            sessionsPerWeek: int.parse(_frequency.text.trim()),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error =
              'Could not save your intention. Your previous plans are '
              'unchanged. Please try again.';
        });
      }
    }
  }

  String? _number(String? value, int min, int max) {
    final parsed = int.tryParse(value?.trim() ?? '');
    return parsed == null || parsed < min || parsed > max
        ? 'Enter a whole number from $min to $max.'
        : null;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('A new intention')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'Start small. Make it yours.',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _title,
                    enabled: !_saving,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'What matters to you?',
                      hintText: 'Read before bed',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Give your intention a name.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _reason,
                    enabled: !_saving,
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      labelText: 'Why it matters (optional)',
                      hintText: 'Something to remind yourself of later.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _minutes,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Minutes per session',
                    ),
                    validator: (value) => _number(value, 5, 180),
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _frequency,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Sessions per week',
                    ),
                    validator: (value) => _number(value, 1, 14),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'This saves a plan. Timers and app restrictions will be added in a later version.',
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 20),
                    Semantics(liveRegion: true, child: Text(_error!)),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save intention'),
                  ),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
