import 'package:flutter/material.dart';
import 'package:self_examination/localizations/app_localizations.dart';
import 'package:self_examination/main.dart' show MyApp;
import 'package:self_examination/utils/local_storage.dart';
import 'package:self_examination/utils/demo_data_generator.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Read the language from the environment (e.g., --dart-define=LANGUAGE=en)
  const String forcedLanguage = String.fromEnvironment('LANGUAGE');
  
  final localStorage = LocalStorage();
  await localStorage.initialize();
  
  // DEMO-DATEN GENERIERUNG:
  // Wir nutzen die englische Lokalisierung für die Demo-Daten Notizen
  final demoLocalization = lookupAppLocalizations(const Locale('en'));
  await DemoDataGenerator.generate(demoLocalization);
  
  runApp(MyApp(
    forcedLocale: forcedLanguage.isNotEmpty ? Locale(forcedLanguage) : null,
  ));
}
