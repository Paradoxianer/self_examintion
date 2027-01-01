import 'dart:math';
import 'package:self_examination/models/assessment_entry.dart';
import 'package:self_examination/data/self_assesment_questions.dart';
import 'package:self_examination/widgets/chart_control_widget.dart';

class AssessmentCalculator {
  /// Calculates the display value for a question based on its polarity.
  static double getChartValue(double rawValue, bool isPositive) {
    if (rawValue == -1.0) return 0.0;
    return isPositive ? 1.0 - rawValue : rawValue;
  }

  /// Calculates the average score for a single entry.
  static double calculateAverage(AssessmentEntry entry, SelfAssessmentQuestionSet? questionSet) {
    if (entry.values.isEmpty) return 0.0;
    double sum = 0;
    int count = 0;
    for (int i = 0; i < entry.values.length; i++) {
      double val = entry.values[i];
      if (val != -1.0) {
        bool isPositive = false;
        if (questionSet != null && i < questionSet.questions.length) {
          isPositive = questionSet.questions[i].isPositive;
        }
        sum += getChartValue(val, isPositive);
        count++;
      }
    }
    return count > 0 ? sum / count : 0.0;
  }

  /// Splits [history] into the groups that each become one timeline point:
  /// one per month for a year, at most ten for "all", else one per entry.
  /// Keeping the members allows mapping a point back to its notes (#60).
  static List<List<AssessmentEntry>> groupForTimeline(
      List<AssessmentEntry> history, TimeRange range, DateTime referenceDate) {
    switch (range) {
      case TimeRange.year:
        return _groupByMonth(history, referenceDate.year);
      case TimeRange.all:
        return _split(history, 10);
      case TimeRange.twoDays:
      case TimeRange.week:
      case TimeRange.month:
        final start = getPeriodStart(referenceDate, range);
        final end = getPeriodEnd(referenceDate, range);
        return [
          for (final entry in history)
            if (!entry.timestamp.isBefore(start) && !entry.timestamp.isAfter(end)) [entry],
        ];
    }
  }

  /// Generic aggregation function that splits a history into a fixed number of data points.
  /// Used for long-term views like "All Time" to keep the chart readable.
  static List<AssessmentEntry> aggregate(List<AssessmentEntry> history, int divisions) =>
      _split(history, divisions).map(averageEntry).toList();

  /// Specific aggregation for months in a year.
  static List<AssessmentEntry> aggregateByMonth(List<AssessmentEntry> history, int year) =>
      _groupByMonth(history, year).map(averageEntry).toList();

  static List<List<AssessmentEntry>> _split(List<AssessmentEntry> history, int divisions) {
    if (history.length <= divisions) return [for (final entry in history) [entry]];
    final double step = history.length / divisions;
    return [
      for (int i = 0; i < divisions; i++)
        history.sublist((i * step).floor(), i == divisions - 1 ? history.length : ((i + 1) * step).floor()),
    ];
  }

  static List<List<AssessmentEntry>> _groupByMonth(List<AssessmentEntry> history, int year) {
    final months = List.generate(12, (_) => <AssessmentEntry>[]);
    for (final entry in history) {
      if (entry.timestamp.year == year) months[entry.timestamp.month - 1].add(entry);
    }
    return months.where((month) => month.isNotEmpty).toList();
  }

  /// Merges a non-empty group into one entry holding the average per question.
  static AssessmentEntry averageEntry(List<AssessmentEntry> group) {
    if (group.length == 1) return group.first;

    // Entries can differ in length if a question set was changed over time.
    final int questionCount = group.map((e) => e.values.length).reduce(max);
    final List<double> averages = List.generate(questionCount, (q) {
      final answered = [
        for (final entry in group)
          if (q < entry.values.length && entry.values[q] != -1.0) entry.values[q],
      ];
      return answered.isEmpty ? -1.0 : answered.reduce((a, b) => a + b) / answered.length;
    });

    return AssessmentEntry(
      timestamp: group[group.length ~/ 2].timestamp, // Middle timestamp of the group
      questionSet: group.first.questionSet,
      values: averages,
      questionNotes: List.filled(questionCount, null),
    );
  }

  static DateTime getPeriodStart(DateTime d, TimeRange range) {
    switch (range) {
      case TimeRange.twoDays: return DateTime(d.year, d.month, d.day - 1);
      case TimeRange.week: return DateTime(d.year, d.month, d.day - (d.weekday - 1));
      case TimeRange.month: return DateTime(d.year, d.month, 1);
      case TimeRange.year: return DateTime(d.year, 1, 1);
      case TimeRange.all: return DateTime(2000); 
    }
  }

  static DateTime getPeriodEnd(DateTime d, TimeRange range) {
    final start = getPeriodStart(d, range);
    switch (range) {
      case TimeRange.twoDays: return DateTime(d.year, d.month, d.day, 23, 59, 59, 999, 999);
      case TimeRange.week: return DateTime(start.year, start.month, start.day + 6, 23, 59, 59, 999, 999);
      case TimeRange.month: return DateTime(d.year, d.month + 1, 0, 23, 59, 59, 999, 999);
      case TimeRange.year: return DateTime(d.year, 12, 31, 23, 59, 59, 999, 999);
      case TimeRange.all: return DateTime.now();
    }
  }

  /// ISO 8601 week number: a week belongs to the year its Thursday falls in.
  /// Uses UTC so daylight saving changes can't shorten a day.
  static int getIsoWeek(DateTime date) {
    final thursday = DateTime.utc(date.year, date.month, date.day + 4 - date.weekday);
    return thursday.difference(DateTime.utc(thursday.year, 1, 1)).inDays ~/ 7 + 1;
  }

  /// Escapes CSV special characters in user notes.
  static String escapeCsvField(String? field) {
    if (field == null) return "";
    return field.replaceAll(';', ',').replaceAll('\n', ' ').trim();
  }
}
