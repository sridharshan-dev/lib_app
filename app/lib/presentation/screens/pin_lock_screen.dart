import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/security/local_session_service.dart';
import '../../core/security/pin_service.dart';
import '../providers/app_providers.dart';

/// Offline shared-phone 4-digit PIN lock & user switcher (`N6, N7`).
/// Shown at every launch, and opened from More to switch user.
/// - Per-user salted SHA-256 PIN verification via [PinService].
/// - 5 failed attempts locks out that user (requires online Phone OTP).
/// - Large keypad touch targets (`>= 64dp`) per `N5`.
class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({super.key, this.profilesOverride});

  /// Optional list for deterministic widget tests without platform channels.
  final List<CachedUserProfile>? profilesOverride;

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

enum _PinMode { pickUser, enterPin, setupPin, confirmPin }

class _PinLockScreenState extends ConsumerState<PinLockScreen> {
  List<CachedUserProfile> _profiles = const [];
  CachedUserProfile? _selected;
  _PinMode _mode = _PinMode.pickUser;
  String _pin = '';
  String _firstSetupPin = '';
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    final list = widget.profilesOverride ??
        await ref.read(localSessionServiceProvider).loadProfiles();
    if (!mounted) return;
    setState(() {
      _profiles = list;
      _loading = false;
    });
  }

  Future<void> _selectUser(CachedUserProfile user) async {
    final pinService = ref.read(pinServiceProvider);
    final locked = await pinService.isLockedOut(user.userId);
    final hasPin = await pinService.hasPin(user.userId);
    if (!mounted) return;

    setState(() {
      _selected = user;
      _pin = '';
      _firstSetupPin = '';
      _error = locked
          ? AppStrings.of(ref.read(appLanguageProvider)).pinLockedOut
          : null;
      _mode = hasPin ? _PinMode.enterPin : _PinMode.setupPin;
    });
  }

  Future<void> _onDigit(String d) async {
    if (_pin.length >= 4 || _selected == null) return;
    setState(() {
      _pin = '$_pin$d';
      _error = null;
    });
    if (_pin.length == 4) {
      await _submitPin();
    }
  }

  void _onBackspace() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submitPin() async {
    final user = _selected!;
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final pinService = ref.read(pinServiceProvider);

    if (_mode == _PinMode.setupPin) {
      setState(() {
        _firstSetupPin = _pin;
        _pin = '';
        _mode = _PinMode.confirmPin;
      });
      return;
    }

    if (_mode == _PinMode.confirmPin) {
      if (_pin != _firstSetupPin) {
        setState(() {
          _pin = '';
          _firstSetupPin = '';
          _mode = _PinMode.setupPin;
          _error = strings.pinMismatch;
        });
        return;
      }
      await pinService.setPin(userId: user.userId, pin: _pin);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.pinSetSuccess)),
      );
      _unlockAs(user);
      return;
    }

    // _PinMode.enterPin
    if (await pinService.isLockedOut(user.userId)) {
      if (!mounted) return;
      setState(() {
        _pin = '';
        _error = strings.pinLockedOut;
      });
      return;
    }

    final ok = await pinService.verifyPin(userId: user.userId, pin: _pin);
    if (!mounted) return;
    if (ok) {
      _unlockAs(user);
    } else {
      final attempts = await pinService.getFailedAttempts(user.userId);
      final remaining = PinService.maxAttempts - attempts;
      if (!mounted) return;
      setState(() {
        _pin = '';
        _error = remaining <= 0
            ? strings.pinLockedOut
            : '${strings.pinWrong} ($remaining left)';
      });
    }
  }

  void _unlockAs(CachedUserProfile user) {
    final navigator = Navigator.of(context);
    ref.read(activeUserProfileProvider.notifier).switchUser(user);
    ref.read(sessionUnlockedProvider.notifier).unlock();
    // At launch this is the home screen, which `main.dart` swaps out itself.
    if (navigator.canPop()) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final heading = switch (_mode) {
      _PinMode.pickUser => strings.chooseUserTitle,
      _PinMode.enterPin => strings.enterPinTitle,
      _PinMode.setupPin => strings.setupPinTitle,
      _PinMode.confirmPin => strings.confirmPinTitle,
    };

    return Scaffold(
      appBar: AppBar(title: Text(strings.switchUserLock)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _mode == _PinMode.pickUser
              ? ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _profiles.length,
                  itemBuilder: (context, idx) {
                    final u = _profiles[idx];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        minTileHeight: 68,
                        leading: const Icon(Icons.account_circle_rounded, size: 36),
                        title: Text(
                          u.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(u.role.wireValue.toUpperCase()),
                        trailing: const Icon(Icons.lock_open_rounded),
                        onTap: () => _selectUser(u),
                      ),
                    );
                  },
                )
              : Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        _selected!.fullName,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        heading,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(4, (i) {
                          final filled = i < _pin.length;
                          return Container(
                            width: 18,
                            height: 18,
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: filled
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                              border: Border.all(
                                color: Theme.of(context).colorScheme.primary,
                                width: 2,
                              ),
                            ),
                          );
                        }),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.red.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const Spacer(),
                      _Keypad(
                        onDigit: _onDigit,
                        onBackspace: _onBackspace,
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => setState(() {
                          _mode = _PinMode.pickUser;
                          _pin = '';
                          _error = null;
                        }),
                        child: Text(strings.backToUsers),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onDigit, required this.onBackspace});

  final void Function(String digit) onDigit;
  final VoidCallback onBackspace;

  Widget _key(BuildContext context, String label, VoidCallback onTap) {
    return SizedBox(
      width: 80,
      height: 64,
      child: OutlinedButton(
        onPressed: onTap,
        child: Text(
          label,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];
    return Column(
      children: [
        for (final row in rows) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: row.map((d) => _key(context, d, () => onDigit(d))).toList(),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            const SizedBox(width: 80, height: 64),
            _key(context, '0', () => onDigit('0')),
            SizedBox(
              width: 80,
              height: 64,
              child: IconButton.outlined(
                onPressed: onBackspace,
                icon: const Icon(Icons.backspace_outlined),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
