/// Optional fingerprint lock (off by default; Android only).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../core/config/providers.dart';
import '../../core/theme/app_colors.dart';

const appLockKey = 'app_lock_enabled';
const relockAfter = Duration(minutes: 1);

/// Lock at a cold start ([backgroundedAt] null) or after more than
/// [relockAfter] in the background, so short trips out (the scanner, a
/// share sheet) don't ask again.
bool shouldLock({
  required bool enabled,
  required DateTime? backgroundedAt,
  required DateTime now,
}) =>
    enabled &&
    (backgroundedAt == null || now.difference(backgroundedAt) > relockAfter);

/// Fingerprint, with the device PIN as fallback. False on cancel or error.
Future<bool> authenticateOwner() async {
  try {
    return await LocalAuthentication()
        .authenticate(localizedReason: 'Unlock Serea');
  } catch (_) {
    return false;
  }
}

/// True while the lock screen covers the app.
final appLocked = ValueNotifier(false);

/// Completes once the lock screen is gone; at once if there is none.
Future<void> whenUnlocked() async {
  if (!appLocked.value) return;
  final unlocked = Completer<void>();
  void check() {
    if (!appLocked.value && !unlocked.isCompleted) unlocked.complete();
  }

  appLocked.addListener(check);
  await unlocked.future;
  appLocked.removeListener(check);
}

class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  bool get _locked => appLocked.value;
  var _authenticating = false;
  DateTime? _backgroundedAt;

  bool get _enabled =>
      Platform.isAndroid &&
      ref.read(hiveServiceProvider).settingsBox.get(appLockKey,
              defaultValue: false) ==
          true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (shouldLock(enabled: _enabled, backgroundedAt: null, now: DateTime.now())) {
      appLocked.value = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_authenticating) return; // the system prompt itself pauses the app
    if (state == AppLifecycleState.paused) {
      _backgroundedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _backgroundedAt != null) {
      if (!_locked &&
          shouldLock(
              enabled: _enabled,
              backgroundedAt: _backgroundedAt,
              now: DateTime.now())) {
        setState(() => appLocked.value = true);
        _unlock();
      }
      _backgroundedAt = null;
    }
  }

  Future<void> _unlock() async {
    if (_authenticating) return;
    _authenticating = true;
    final ok = await authenticateOwner();
    _authenticating = false;
    if (ok && mounted) setState(() => appLocked.value = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    return Stack(children: [
      widget.child, // kept alive underneath
      Positioned.fill(
        child: Material(
          color: AppColors.background,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [
                    AppColors.accentGradientStart,
                    AppColors.accentGradientEnd,
                  ]),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(color: AppColors.shadowGlow, blurRadius: 16),
                  ],
                ),
                child: const Icon(Icons.lock_rounded, color: Colors.white, size: 30),
              ),
              const SizedBox(height: 20),
              const Text('Serea is locked',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary)),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _unlock,
                icon: const Icon(Icons.fingerprint_rounded),
                label: const Text('Unlock'),
              ),
            ]),
          ),
        ),
      ),
    ]);
  }
}
