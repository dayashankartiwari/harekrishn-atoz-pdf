import 'package:material_ui/material_ui.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/n_widgets.dart';
import 'design/sf_icons.dart';
import 'design/tokens.dart';
import 'security/privacy_guard.dart';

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
  bool _shielded = false;
  bool _asking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PrivacyGuard.setSecureScreen(_locked || (widget.prefs.getBool(_key) ?? false));
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PrivacyGuard.setSecureScreen(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final lockOn = widget.prefs.getBool(_key) ?? false;
    if (s == AppLifecycleState.inactive && lockOn && !_asking) {
      if (!_shielded) setState(() => _shielded = true);
      PrivacyGuard.setSecureScreen(true);
    }
    if (s == AppLifecycleState.paused && lockOn && !_asking) {
      setState(() {
        _locked = true;
        _shielded = false;
      });
      PrivacyGuard.setSecureScreen(true);
    }
    if (s == AppLifecycleState.resumed) {
      if (_shielded) setState(() => _shielded = false);
      if (_locked) {
        _unlock();
      } else {
        PrivacyGuard.setSecureScreen(false);
      }
    }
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
        PrivacyGuard.setSecureScreen(!ok);
      }
    } on LocalAuthException catch (e) {
      if (mounted) setState(() => _error = e.code.name);
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_shielded && !_locked) {
      return const ColoredBox(color: Color(0xFF0A1228));
    }
    if (!_locked) return widget.child;
    final tk = AppTokens.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: NGlass(
            radius: 32,
            padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset('assets/icon.png', width: 84, height: 84),
                ),
                const SizedBox(height: 16),
                Text(appBrandWorkingName, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: tk.textPrimary)),
                const SizedBox(height: 14),
                NIconTile(sf: 'lock', hue: NHue.violet, size: 52),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Could not unlock: $_error',
                    style: TextStyle(color: tk.textSupporting),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 22),
                Container(
                  height: 54,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(27),
                    gradient: const LinearGradient(colors: [Color(0xFF6E96FF), Color(0xFF916EFF)]),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(27),
                      onTap: _unlock,
                      child: const Center(
                        child: Text('Unlock', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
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
    icon: SfIcon((_on ?? false) ? 'lock' : 'unlock', size: 24, color: AppTokens.of(context).primary),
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
