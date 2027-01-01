import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:self_examination/main.dart';
import 'package:self_examination/screens/home_screen.dart';
import 'package:self_examination/utils/local_storage.dart';
import 'package:self_examination/localizations/app_localizations.dart';

Widget _withLock(BuildContext context, Widget? child) => AuthWrapper(child: child!);

void main() {
  setUp(() async {
    // Mocking MethodChannel for local_auth is necessary because SecurityService 
    // instantiates LocalAuthentication internally.
    const MethodChannel channel = MethodChannel('plugins.flutter.io/local_auth');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      if (methodCall.method == 'authenticate') {
        return true; // Default to success
      }
      if (methodCall.method == 'isDeviceSupported' || methodCall.method == 'canCheckBiometrics') {
        return true;
      }
      if (methodCall.method == 'getAvailableBiometrics') {
        return <String>['fingerprint'];
      }
      return null;
    });

    SharedPreferences.setMockInitialValues({
      'isSecurityEnabled': true,
      'agreedToDSGVO': true,
      'onboardingCompleted': true,
    });
    
    final storage = LocalStorage();
    await storage.initialize();
  });

  Widget makeTestableWidget() {
    return const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale('de'),
      builder: _withLock,
      home: HomeScreen(),
    );
  }

  group('AuthFlow Integration Tests', () {
    testWidgets('Should show HomeScreen when authentication succeeds', (WidgetTester tester) async {
      await tester.pumpWidget(makeTestableWidget());
      
      // Wait for AuthWrapper to initialize and call authenticate
      await tester.pumpAndSettle();

      // Since mock returns true, we should be on HomeScreen
      expect(find.text('Willkommen zum Selbstprüfungs-Tool'), findsOneWidget);
    });

    testWidgets('Should show lock screen when authentication fails', (WidgetTester tester) async {
      // Override mock for this specific test
      const MethodChannel channel = MethodChannel('plugins.flutter.io/local_auth');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
        if (methodCall.method == 'authenticate') {
          return false; // Simuliere Fehlgeschlagen
        }
        return true;
      });

      await tester.pumpWidget(makeTestableWidget());
      await tester.pumpAndSettle();

      // Wir sollten den Lock-Screen sehen
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.text('App gesperrt'), findsOneWidget);
    });

    void mockAuthenticate(bool Function() result) {
      const MethodChannel channel = MethodChannel('plugins.flutter.io/local_auth');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => call.method == 'authenticate' ? result() : true);
    }

    Future<void> backgroundAndResume(WidgetTester tester) async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    Future<void> pushTextPage(WidgetTester tester) async {
      tester.state<NavigatorState>(find.byType(Navigator)).push(
            MaterialPageRoute(builder: (_) => const Scaffold(body: TextField())),
          );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'draft');
    }

    testWidgets('Lock covers pushed routes and keeps their input', (WidgetTester tester) async {
      bool allow = true;
      mockAuthenticate(() => allow);
      await tester.pumpWidget(makeTestableWidget());
      await tester.pumpAndSettle();
      await pushTextPage(tester);

      allow = false;
      await backgroundAndResume(tester);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.text('draft'), findsNothing); // finders skip offstage content

      allow = true;
      await tester.tap(find.byIcon(Icons.fingerprint));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.text('draft'), findsOneWidget);
    });

    testWidgets('Backgrounding never locks when security is disabled', (WidgetTester tester) async {
      await LocalStorage().setBool('isSecurityEnabled', false);
      mockAuthenticate(() => false);
      await tester.pumpWidget(makeTestableWidget());
      await tester.pumpAndSettle();
      await pushTextPage(tester);
      await backgroundAndResume(tester);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.text('draft'), findsOneWidget);
    });
  });
}
