import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:self_examination/localizations/app_localizations.dart';
import 'package:self_examination/screens/home_screen.dart';
import 'package:self_examination/utils/local_storage.dart';
import 'package:self_examination/utils/security_service.dart';

void main() async {
  // Use path URL strategy to remove the '#' from URLs on web
  usePathUrlStrategy();
  
  WidgetsFlutterBinding.ensureInitialized();
  final localStorage = LocalStorage();
  await localStorage.initialize();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  /// Overrides the stored language; used by the demo entry point.
  final Locale? forcedLocale;

  const MyApp({super.key, this.forcedLocale});

  @override
  Widget build(BuildContext context) {
    final localStorage = LocalStorage();

    return ListenableBuilder(
      listenable: localStorage.localeNotifier,
      builder: (context, _) {
        return MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: forcedLocale ?? localStorage.locale,
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: Colors.blue,
          ),
          // The lock sits above the Navigator (not as `home`) so it covers
          // every pushed route — charts, assessment, settings — too.
          builder: (context, child) => AuthWrapper(child: child ?? const SizedBox.shrink()),
          home: const HomeScreen(),
        );
      },
    );
  }
}

/// Guards the whole app with the optional biometric/PIN lock.
///
/// Placed via [MaterialApp.builder] so it wraps the Navigator: when locked,
/// the lock screen covers all routes. The app underneath stays mounted
/// (just offstage) so unsaved input survives a trip to the background.
class AuthWrapper extends StatefulWidget {
  final Widget child;

  const AuthWrapper({super.key, required this.child});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> with WidgetsBindingObserver {
  final SecurityService _securityService = SecurityService();
  bool _isAuthenticated = false;
  bool _isChecking = true;
  /// The app content is only built after the first unlock, so nothing
  /// (e.g. first-start dialogs) runs behind the initial lock screen.
  bool _hasUnlockedOnce = false;
  /// The system auth dialog itself can cause lifecycle changes; this keeps
  /// those from triggering a second, overlapping prompt.
  bool _authInProgress = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAuth();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_securityService.isSecurityEnabled() || _authInProgress) return;

    if (state == AppLifecycleState.paused) {
      setState(() => _isAuthenticated = false);
    } else if (state == AppLifecycleState.resumed && !_isAuthenticated) {
      _checkAuth();
    }
  }

  Future<void> _checkAuth() async {
    if (!_securityService.isSecurityEnabled()) {
      setState(_unlock);
      return;
    }
    if (_authInProgress) return;

    _authInProgress = true;
    setState(() => _isChecking = true);

    // Needs a built context for the localized prompt text.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final String reason = AppLocalizations.of(context)?.unlock ?? 'Please authenticate to access your data';

      final bool success = await _securityService.authenticate(localizedReason: reason);
      _authInProgress = false;

      if (!mounted) return;
      setState(() {
        if (success) {
          _unlock();
        } else {
          _isAuthenticated = false;
          _isChecking = false;
        }
      });
    });
  }

  void _unlock() {
    _isAuthenticated = true;
    _isChecking = false;
    _hasUnlockedOnce = true;
  }

  @override
  Widget build(BuildContext context) {
    final bool locked = !_isAuthenticated;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (_hasUnlockedOnce)
          Offstage(
            offstage: locked,
            // Offstage alone would leave a focused text field typeable.
            child: ExcludeFocus(excluding: locked, child: widget.child),
          ),
        if (locked) _isChecking ? const _CheckingScreen() : _LockScreen(onUnlock: _checkAuth),
      ],
    );
  }
}

class _CheckingScreen extends StatelessWidget {
  const _CheckingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class _LockScreen extends StatelessWidget {
  final VoidCallback onUnlock;

  const _LockScreen({required this.onUnlock});

  @override
  Widget build(BuildContext context) {
    final localization = AppLocalizations.of(context)!;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 64, color: Colors.grey),
            const SizedBox(height: 24),
            Text(
              localization.appLocked,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: onUnlock,
              icon: const Icon(Icons.fingerprint),
              label: Text(localization.unlock),
            ),
          ],
        ),
      ),
    );
  }
}
