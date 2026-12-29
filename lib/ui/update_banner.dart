import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/update_info.dart';
import '../services/update_service.dart';

/// Barcha ekranlar ostida chiqadigan "Yangi versiya bor" qatori.
/// Ilova ochilganda va har gal qayta ochilganda tekshiradi.
class UpdateGate extends StatefulWidget {
  final Widget child;
  final UpdateService service;
  const UpdateGate({super.key, required this.child, required this.service});

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  UpdateInfo? _info;
  UpdateProgress? _progress;
  StreamSubscription<UpdateProgress>? _sub;
  DateTime? _lastCheck;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final last = _lastCheck;
      if (last == null || DateTime.now().difference(last) > const Duration(hours: 1)) _check();
    }
  }

  Future<void> _check() async {
    _lastCheck = DateTime.now();
    final info = await widget.service.checkForUpdate();
    if (!mounted || info == null) return;
    setState(() {
      if (_info?.versionCode != info.versionCode) _dismissed = false;
      _info = info;
    });
  }

  void _start() {
    final info = _info;
    if (info == null) return;
    _sub?.cancel();
    setState(() => _progress = const UpdateProgress(percent: 0));
    _sub = widget.service.install(info).listen(
      (p) => setState(() => _progress = p),
      onError: (_) => setState(
          () => _progress = const UpdateProgress(error: 'O\'rnatib bo\'lmadi. Qayta urinib ko\'ring.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final show = info != null && !_dismissed;
    return Column(
      children: [
        Expanded(child: widget.child),
        if (show) _bar(context, info),
      ],
    );
  }

  Widget _bar(BuildContext context, UpdateInfo info) {
    final scheme = Theme.of(context).colorScheme;
    final p = _progress;
    final busy = p != null && p.error == null;
    String text;
    if (p == null) {
      text = 'Yangi versiya bor: ${info.versionName}';
    } else if (p.error != null) {
      text = p.error!;
    } else if (p.installing) {
      text = 'O\'rnatish oynasi ochildi. "O\'rnatish"ni bosing.';
    } else {
      text = 'Yuklanyapti: ${p.percent ?? 0}%';
    }
    return Material(
      color: scheme.primaryContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              Icon(Icons.system_update, color: scheme.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(text, style: TextStyle(color: scheme.onPrimaryContainer)),
                    if (busy && !p.installing)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: LinearProgressIndicator(value: (p.percent ?? 0) / 100),
                      ),
                  ],
                ),
              ),
              if (!busy) ...[
                TextButton(
                  onPressed: () => setState(() => _dismissed = true),
                  child: const Text('Keyin'),
                ),
                FilledButton(onPressed: _start, child: const Text('Yangilash')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
