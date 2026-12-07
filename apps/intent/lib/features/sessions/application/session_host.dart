import '../../context/application/place_controller.dart';

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session_controller.dart';

class SessionHost extends ConsumerStatefulWidget {
  const SessionHost({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<SessionHost> createState() => _SessionHostState();
}

class _SessionHostState extends ConsumerState<SessionHost>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _visible = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(sessionProvider).refresh());
        unawaited(ref.read(placeProvider).refresh());
      }
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_visible) unawaited(ref.read(sessionProvider).refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    if (_visible) {
      unawaited(ref.read(sessionProvider).refresh());
      unawaited(ref.read(placeProvider).refresh());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
