import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../store.dart';

/// Wraps [child] with an App Lock screen whenever [store.isAppLockEnabled]
/// is true at startup or when returning from background.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.store,
    required this.child,
    this.biometricAuth,
  });

  final TransactionStore store;
  final Widget child;
  final Future<bool> Function()? biometricAuth;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late bool _locked = widget.store.isAppLockEnabled;
  bool _authenticating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onStoreChanged() {
    if (!widget.store.isAppLockEnabled && _locked && mounted) {
      setState(() => _locked = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        widget.store.isAppLockEnabled &&
        !_authenticating &&
        !_locked &&
        mounted) {
      setState(() => _locked = true);
    }
  }

  Future<bool> _runBiometricAuth() async {
    if (_authenticating) return false;
    _authenticating = true;
    try {
      if (widget.biometricAuth != null) {
        return await widget.biometricAuth!();
      }
      final auth = LocalAuthentication();
      final supported = await auth.isDeviceSupported();
      if (!supported) return false;
      return await auth.authenticate(
        localizedReason: 'Unlock Money Manager',
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    } finally {
      _authenticating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_locked && widget.store.isAppLockEnabled)
          Positioned.fill(
            child: _PinUnlockOverlay(
              store: widget.store,
              onUnlock: () {
                if (mounted) setState(() => _locked = false);
              },
              authenticateBiometrics: _runBiometricAuth,
            ),
          ),
      ],
    );
  }
}

class _PinUnlockOverlay extends StatefulWidget {
  const _PinUnlockOverlay({
    required this.store,
    required this.onUnlock,
    required this.authenticateBiometrics,
  });

  final TransactionStore store;
  final VoidCallback onUnlock;
  final Future<bool> Function() authenticateBiometrics;

  @override
  State<_PinUnlockOverlay> createState() => _PinUnlockOverlayState();
}

class _PinUnlockOverlayState extends State<_PinUnlockOverlay> {
  String _pin = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.store.biometricEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometrics());
    }
  }

  Future<void> _tryBiometrics() async {
    final ok = await widget.authenticateBiometrics();
    if (ok && mounted) {
      widget.onUnlock();
    }
  }

  void _onDigit(String d) {
    if (_pin.length >= 4) return;
    setState(() {
      _error = null;
      _pin += d;
    });
    if (_pin.length == 4) {
      if (widget.store.verifyAppPin(_pin)) {
        widget.onUnlock();
      } else {
        setState(() {
          _pin = '';
          _error = 'Incorrect PIN. Try again.';
        });
      }
    }
  }

  void _onBackspace() {
    if (_pin.isEmpty) return;
    setState(() {
      _error = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: _PinPadBody(
          icon: Icons.lock_rounded,
          title: 'Money Manager Locked',
          subtitle: 'Enter your 4-digit PIN to continue',
          pinLength: _pin.length,
          error: _error,
          showBiometric: widget.store.biometricEnabled,
          onBiometricTap: _tryBiometrics,
          onDigit: _onDigit,
          onBackspace: _onBackspace,
        ),
      ),
    );
  }
}

/// Two-step 4-digit PIN setup screen. Pops with the confirmed 4-digit PIN.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key, this.isChange = false});

  final bool isChange;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  String _firstPin = '';
  String _pin = '';
  String? _error;

  bool get _confirming => _firstPin.isNotEmpty;

  void _onDigit(String d) {
    if (_pin.length >= 4) return;
    setState(() {
      _error = null;
      _pin += d;
    });
    if (_pin.length == 4) {
      if (!_confirming) {
        setState(() {
          _firstPin = _pin;
          _pin = '';
        });
      } else if (_pin == _firstPin) {
        Navigator.pop(context, _pin);
      } else {
        setState(() {
          _firstPin = '';
          _pin = '';
          _error = 'PINs did not match. Please try again.';
        });
      }
    }
  }

  void _onBackspace() {
    if (_pin.isEmpty) return;
    setState(() {
      _error = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isChange ? 'Change PIN' : 'Set App PIN'),
      ),
      body: SafeArea(
        child: _PinPadBody(
          icon: _confirming ? Icons.verified_user_outlined : Icons.pin_outlined,
          title: _confirming ? 'Confirm your PIN' : 'Create 4-digit PIN',
          subtitle: _confirming
              ? 'Re-enter the same 4 digits'
              : 'Used to unlock Money Manager',
          pinLength: _pin.length,
          error: _error,
          onDigit: _onDigit,
          onBackspace: _onBackspace,
        ),
      ),
    );
  }
}

/// Verifies the user's current 4-digit PIN. Pops with `true` if verified.
class PinVerifyScreen extends StatefulWidget {
  const PinVerifyScreen({
    super.key,
    required this.store,
    this.title = 'Verify PIN',
    this.subtitle = 'Enter your current 4-digit PIN',
  });

  final TransactionStore store;
  final String title;
  final String subtitle;

  @override
  State<PinVerifyScreen> createState() => _PinVerifyScreenState();
}

class _PinVerifyScreenState extends State<PinVerifyScreen> {
  String _pin = '';
  String? _error;

  void _onDigit(String d) {
    if (_pin.length >= 4) return;
    setState(() {
      _error = null;
      _pin += d;
    });
    if (_pin.length == 4) {
      if (widget.store.verifyAppPin(_pin)) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          _pin = '';
          _error = 'Incorrect PIN. Try again.';
        });
      }
    }
  }

  void _onBackspace() {
    if (_pin.isEmpty) return;
    setState(() {
      _error = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: _PinPadBody(
          icon: Icons.lock_open_rounded,
          title: widget.title,
          subtitle: widget.subtitle,
          pinLength: _pin.length,
          error: _error,
          onDigit: _onDigit,
          onBackspace: _onBackspace,
        ),
      ),
    );
  }
}

class _PinPadBody extends StatelessWidget {
  const _PinPadBody({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.pinLength,
    required this.onDigit,
    required this.onBackspace,
    this.error,
    this.showBiometric = false,
    this.onBiometricTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final int pinLength;
  final String? error;
  final bool showBiometric;
  final VoidCallback? onBiometricTap;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [brandPrimary, brandAccent],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, color: Colors.white, size: 28),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 4; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      width: 15,
                      height: 15,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < pinLength
                            ? scheme.primary
                            : Colors.transparent,
                        border: Border.all(
                          color: error != null
                              ? debitRed
                              : (i < pinLength
                                  ? scheme.primary
                                  : scheme.outline),
                          width: 2,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 18,
                child: error == null
                    ? null
                    : Text(
                        error!,
                        style: const TextStyle(
                          color: debitRed,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              for (final row in const [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
              ]) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final digit in row)
                      _DialKey(
                        label: digit,
                        isDark: isDark,
                        onTap: () => onDigit(digit),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  if (showBiometric)
                    _DialIconKey(
                      tooltip: 'Unlock with fingerprint',
                      icon: Icons.fingerprint_rounded,
                      color: scheme.primary,
                      isDark: isDark,
                      onTap: onBiometricTap ?? () {},
                    )
                  else
                    const SizedBox(width: 68, height: 52),
                  _DialKey(
                    label: '0',
                    isDark: isDark,
                    onTap: () => onDigit('0'),
                  ),
                  _DialIconKey(
                    tooltip: 'Backspace',
                    icon: Icons.backspace_outlined,
                    color: scheme.onSurfaceVariant,
                    isDark: isDark,
                    onTap: onBackspace,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialKey extends StatelessWidget {
  const _DialKey({
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: isDark
          ? const Color(0xFF1E293B)
          : scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 68,
          height: 52,
          child: Center(
            child: Text(
              label,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialIconKey extends StatelessWidget {
  const _DialIconKey({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.isDark,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 68,
            height: 52,
            child: Icon(icon, color: color, size: 24),
          ),
        ),
      ),
    );
  }
}
