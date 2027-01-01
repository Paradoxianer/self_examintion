import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_examination/localizations/app_localizations.dart';
import 'package:self_examination/models/assessment_entry.dart';
import 'package:self_examination/screens/chart_screen.dart';
import 'package:self_examination/utils/local_storage.dart';
import 'package:self_examination/widgets/notes_carousel.dart';
import 'package:self_examination/widgets/time_chart_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final storage = LocalStorage();
  const int questionCount = 11;

  AssessmentEntry entry(DateTime timestamp, String note) => AssessmentEntry(
        id: note,
        timestamp: timestamp,
        questionSet: 'William Booth',
        values: List.filled(questionCount, 0.5),
        questionNotes: [note, ...List<String?>.filled(questionCount - 1, null)],
      );

  // Database calls need real async time, which testWidgets fakes otherwise.
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> openChart(WidgetTester tester, {required String range, int page = 0}) async {
    SharedPreferences.setMockInitialValues({
      'currentAuthor': 'William Booth',
      'chartTimeRange': range,
      'lastChartIndex': page,
    });
    await tester.runAsync(() async {
      await storage.initialize(assessmentDatabasePath: ':memory:');
      await storage.saveAssessmentEntry(entry(DateTime(2026, 6, 9, 8), 'previous week'));
      await storage.saveAssessmentEntry(entry(DateTime(2026, 6, 15, 7), 'monday morning'));
      await storage.saveAssessmentEntry(entry(DateTime(2026, 6, 17, 20), 'wednesday'));
    });
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale('de'),
      home: ChartScreen(),
    ));
    await settle(tester);
  }

  List<String> chartEntries(WidgetTester tester) =>
      tester.widget<TimeChartWidget>(find.byType(TimeChartWidget)).assessmentHistory.map((e) => e.id).toList();

  testWidgets('Loads only the selected period and follows navigation (#33)', (tester) async {
    await openChart(tester, range: 'TimeRange.week');
    expect(chartEntries(tester), ['monday morning', 'wednesday']);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await settle(tester);
    expect(chartEntries(tester), ['previous week']);

    // An empty period keeps the controls usable.
    await tester.tap(find.byIcon(Icons.chevron_left));
    await settle(tester);
    expect(chartEntries(tester), isEmpty);

    await tester.tap(find.byIcon(Icons.today));
    await settle(tester);
    expect(chartEntries(tester), ['monday morning', 'wednesday']);
  });

  testWidgets('Filter taps do not reload the history (#33)', (tester) async {
    await openChart(tester, range: 'TimeRange.all');
    final before = tester.widget<TimeChartWidget>(find.byType(TimeChartWidget)).assessmentHistory;
    await tester.tap(find.byType(Checkbox).at(1));
    await settle(tester);
    final after = tester.widget<TimeChartWidget>(find.byType(TimeChartWidget));
    expect(after.selectedQuestions.first, isFalse);
    expect(identical(after.assessmentHistory, before), isTrue);
  });

  testWidgets('Comparison still sees the previous period', (tester) async {
    await openChart(tester, range: 'TimeRange.week', page: 1);
    final bars = tester.widget<BarChart>(find.byType(BarChart)).data.barGroups;
    expect(bars.first.barRods.map((r) => r.toY), everyElement(greaterThan(0)));
  });

  testWidgets('Tapping a chart point highlights its note and vice versa (#60)', (tester) async {
    await openChart(tester, range: 'TimeRange.all');
    Set<String> chartHighlight() => tester.widget<TimeChartWidget>(find.byType(TimeChartWidget)).highlightedEntryIds;
    Set<String> noteHighlight() => tester.widget<NotesCarousel>(find.byType(NotesCarousel).first).highlightedEntryIds;

    // Left edge of the plot area (padding 16 + axis titles 40) = oldest entry.
    final Offset oldestPoint = tester.getTopLeft(find.byType(LineChart)) + const Offset(42, 120);
    await tester.tapAt(oldestPoint);
    await settle(tester);
    expect(noteHighlight(), {'previous week'});

    await tester.tapAt(oldestPoint);
    await settle(tester);
    expect(noteHighlight(), isEmpty);

    // The carousel has scrolled to the oldest note, so that one is visible.
    await tester.tap(find.text('previous week'));
    await settle(tester);
    expect(chartHighlight(), {'previous week'});
  });
}
