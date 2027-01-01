import 'package:flutter_test/flutter_test.dart';
import 'dart:ui' show Locale;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:self_examination/utils/local_storage.dart';
import 'package:self_examination/models/assessment_entry.dart';

void main() {
  group('LocalStorage Tests', () {
    late LocalStorage storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      storage = LocalStorage();
      await storage.initialize(assessmentDatabasePath: ':memory:');
    });

    test('Initial author should be William Booth if none is set', () async {
      expect(storage.getCurrentAuthor(), 'William Booth');
    });

    test('Setting and getting author', () {
      storage.setCurrentAuthor('John Wesley');
      expect(storage.getCurrentAuthor(), 'John Wesley');
    });

    test('Saving and loading assessment entries', () async {
      final timestamp = DateTime(2024, 3, 4, 12, 0);
      final entry = AssessmentEntry(
        timestamp: timestamp,
        questionSet: 'Test Author',
        values: [0.5, 0.8],
        questionNotes: ['Note 1', 'Note 2'],
      );

      storage.setCurrentAuthor('Test Author');
      await storage.saveAssessmentEntry(entry);

      final loadedEntries = await storage.loadAssessmentEntries();
      expect(loadedEntries.length, 1);
      expect(loadedEntries.first.timestamp, timestamp);
      expect(loadedEntries.first.questionSet, 'Test Author');
      expect(loadedEntries.first.values, [0.5, 0.8]);
      expect(loadedEntries.first.questionNotes, ['Note 1', 'Note 2']);
    });

    test('Loading entries should be filtered by current author', () async {
      storage.setCurrentAuthor('Author A');
      await storage.saveAssessmentEntry(AssessmentEntry(
        timestamp: DateTime(2024, 1, 1),
        questionSet: 'Author A',
        values: [0.1],
        questionNotes: ['A'],
      ));

      storage.setCurrentAuthor('Author B');
      await storage.saveAssessmentEntry(AssessmentEntry(
        timestamp: DateTime(2024, 1, 2),
        questionSet: 'Author B',
        values: [0.2],
        questionNotes: ['B'],
      ));

      final entriesB = await storage.loadAssessmentEntries();
      expect(entriesB.length, 1);
      expect(entriesB.first.questionNotes.first, 'B');

      storage.setCurrentAuthor('Author A');
      final entriesA = await storage.loadAssessmentEntries();
      expect(entriesA.length, 1);
      expect(entriesA.first.questionNotes.first, 'A');
    });

    test('Clearing entries should only affect current author', () async {
      storage.setCurrentAuthor('Author A');
      await storage.saveAssessmentEntry(AssessmentEntry(
        timestamp: DateTime(2024, 1, 1),
        questionSet: 'Author A',
        values: [0.1],
        questionNotes: ['A'],
      ));

      storage.setCurrentAuthor('Author B');
      await storage.saveAssessmentEntry(AssessmentEntry(
        timestamp: DateTime(2024, 1, 2),
        questionSet: 'Author B',
        values: [0.2],
        questionNotes: ['B'],
      ));

      await storage.clearAllAssesmentEntries();
      
      final entriesB = await storage.loadAssessmentEntries();
      expect(entriesB.isEmpty, true);

      storage.setCurrentAuthor('Author A');
      final entriesA = await storage.loadAssessmentEntries();
      expect(entriesA.length, 1);
    });

    test('loadAssessmentEntriesInRange filters at the storage layer (#33)', () async {
      storage.setCurrentAuthor('Range Author');
      await storage.saveAssessmentEntry(AssessmentEntry(
        timestamp: DateTime(2026, 1, 1),
        questionSet: 'Range Author',
        values: [0.1],
        questionNotes: ['before range'],
      ));
      await storage.saveAssessmentEntry(AssessmentEntry(
        timestamp: DateTime(2026, 6, 15),
        questionSet: 'Range Author',
        values: [0.2],
        questionNotes: ['inside range'],
      ));
      await storage.saveAssessmentEntry(AssessmentEntry(
        timestamp: DateTime(2026, 12, 31),
        questionSet: 'Range Author',
        values: [0.3],
        questionNotes: ['after range'],
      ));

      final inRange = await storage.loadAssessmentEntriesInRange(
        DateTime(2026, 6, 1),
        DateTime(2026, 6, 30),
      );

      expect(inRange.length, 1);
      expect(inRange.first.questionNotes.first, 'inside range');
    });

    test('loadAssessmentTimestamps returns sorted dates of the current author only', () async {
      AssessmentEntry entry(String set, DateTime t) =>
          AssessmentEntry(timestamp: t, questionSet: set, values: [0.5], questionNotes: [null]);
      await storage.saveAssessmentEntry(entry('A', DateTime(2024, 2, 1)));
      await storage.saveAssessmentEntry(entry('A', DateTime(2024, 1, 1)));
      await storage.saveAssessmentEntry(entry('B', DateTime(2024, 3, 1)));

      storage.setCurrentAuthor('A');
      expect(await storage.loadAssessmentTimestamps(), [DateTime(2024, 1, 1), DateTime(2024, 2, 1)]);
    });

    test('Setting and getting bool list', () async {
      final values = [true, false, true];
      await storage.setBoolList('test_list', values);
      
      final loaded = storage.getBoolList('test_list');
      expect(loaded, values);
    });

    test('LocalStorage should notify on changes', () async {
      bool notified = false;
      storage.assessmentNotifier.addListener(() {
        notified = true;
      });

      storage.setCurrentAuthor('New Author');
      expect(notified, true);
    });

    test('localeNotifier fires on language change only, not on other settings', () async {
      int localeNotifications = 0;
      void listener() => localeNotifications++;
      storage.localeNotifier.addListener(listener);

      // Chart filter writes happen on every tap; they must not rebuild the
      // root MaterialApp (#33 follow-up).
      await storage.setBool('someFlag', true);
      await storage.setInt('lastChartIndex', 2);
      await storage.setString('chartTimeRange', 'TimeRange.week');
      expect(localeNotifications, 0);

      await storage.setLocale(const Locale('de'));
      expect(localeNotifications, 1);

      storage.localeNotifier.removeListener(listener);
    });
  });
}
