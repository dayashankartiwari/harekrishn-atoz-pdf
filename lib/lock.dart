import 'package:material_ui/material_ui.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/tokens.dart' show appBrandWorkingName;

const _key = 'app_lock';
final _auth = LocalAuthentication();

/// Covers the app with a lock screen when app lock is on and the app was in the background.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.prefs, required this.child});

  final SharedPreferences prefs;
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  late bool _locked = widget.prefs.getBool(_key) ?? false;
  bool _asking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused &&
        (widget.prefs.getBool(_key) ?? false) &&
        !_asking) {
      setState(() => _locked = true);
    }
    if (s == AppLifecycleState.resumed && _locked) _unlock();
  }

  Future<void> _unlock() async {
    if (_asking) return;
    _asking = true;
    try {
      final ok = await _auth.authenticate(
        localizedReason: 'Unlock $appBrandWorkingName',
      );
      if (mounted) {
        setState(() {
          _locked = !ok;
          _error = null;
        });
      }
    } on LocalAuthException catch (e) {
      if (mounted) setState(() => _error = e.code.name);
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    return Scaffold(
      backgroundColor: const Color(0xFF0A1330),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset('assets/icon.png', width: 72, height: 72),
              ),
              const SizedBox(height: 16),
              const Icon(
                Icons.lock_outline_rounded,
                size: 28,
                color: Color(0xFF9DB2FF),
              ),
              const SizedBox(height: 12),
              if (_error != null)
                Text(
                  'Could not unlock: $_error',
                  style: const TextStyle(color: Color(0xFFB4BED1)),
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _unlock, child: const Text('Unlock')),
            ],
          ),
        ),
      ),
    );
  }
}

/// App bar switch. Turning it on first checks that the phone can authenticate.
class AppLockSwitch extends StatefulWidget {
  const AppLockSwitch({super.key});

  @override
  State<AppLockSwitch> createState() => _AppLockSwitchState();
}

class _AppLockSwitchState extends State<AppLockSwitch> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then(
      (p) => setState(() => _on = p.getBool(_key) ?? false),
    );
  }

  Future<void> _toggle() async {
    final p = await SharedPreferences.getInstance();
    final turnOn = !(_on ?? false);
    try {
      if (turnOn &&
          !await _auth.authenticate(localizedReason: 'Turn on app lock')) {
        return;
      }
    } on LocalAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'App lock needs a screen lock or biometrics on this phone (${e.code.name})',
            ),
          ),
        );
      }
      return;
    }
    await p.setBool(_key, turnOn);
    if (mounted) setState(() => _on = turnOn);
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: (_on ?? false) ? 'App lock on' : 'App lock off',
    icon: Icon((_on ?? false) ? Icons.lock : Icons.lock_open),
    onPressed: _on == null ? null : _toggle,
  );
}

/// Asks for the phone's fingerprint, face or PIN. Returns null when it worked,
/// otherwise a message to show the user.
Future<String?> deviceAuth(String reason) async {
  try {
    return await _auth.authenticate(localizedReason: reason)
        ? null
        : 'Not unlocked';
  } on LocalAuthException catch (e) {
    return 'This needs a screen lock or biometrics set up on the phone (${e.code.name})';
  }
}
