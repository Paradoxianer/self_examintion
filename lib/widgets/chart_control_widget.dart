import 'package:flutter/material.dart';
import 'package:self_examination/localizations/app_localizations.dart';
import 'package:self_examination/models/assessment_entry.dart';
import 'package:self_examination/utils/assessment_calculator.dart';
import 'package:self_examination/utils/globals.dart';
import 'package:self_examination/utils/local_storage.dart';
import 'package:self_examination/widgets/notes_carousel.dart';

/// Defines the available time intervals for chart filtering.
enum TimeRange { twoDays, week, month, year, all }

/// A unified control panel for all charts, providing question filtering,
/// time range selection, and a scrollable carousel of historical notes.
class ChartControlWidget extends StatelessWidget {
  final List<AssessmentEntry> assessmentHistory;
  final List<bool> selectedQuestions;
  final TimeRange currentTimeRange;
  final DateTime referenceDate;
  final Function(int, bool) onQuestionToggle;
  final Function(bool) onToggleAll;
  final Function(TimeRange) onTimeRangeChange;
  final Function(bool next) onNavigateTime;
  final VoidCallback onTodayPressed;
  final bool showAverage;
  /// Entries whose notes are emphasized and scrolled into view (#60).
  final Set<String> highlightedEntryIds;
  final ValueChanged<String>? onNoteTap;

  const ChartControlWidget({
    super.key,
    required this.assessmentHistory,
    required this.selectedQuestions,
    required this.currentTimeRange,
    required this.referenceDate,
    required this.onQuestionToggle,
    required this.onToggleAll,
    required this.onTimeRangeChange,
    required this.onNavigateTime,
    required this.onTodayPressed,
    this.showAverage = false,
    this.highlightedEntryIds = const {},
    this.onNoteTap,
  });

  /// The subset of [assessmentHistory] that falls within the currently
  /// selected time range/reference date — the same window the charts
  /// themselves render, so the notes shown here don't contradict it.
  List<AssessmentEntry> get _visibleHistory {
    if (currentTimeRange == TimeRange.all) return assessmentHistory;
    final start = AssessmentCalculator.getPeriodStart(referenceDate, currentTimeRange);
    final end = AssessmentCalculator.getPeriodEnd(referenceDate, currentTimeRange);
    return assessmentHistory
        .where((entry) => !entry.timestamp.isBefore(start) && !entry.timestamp.isAfter(end))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final localization = AppLocalizations.of(context)!;
    final authorKey = LocalStorage().getCurrentAuthor();
    final questionSet = localization.questionMap[authorKey];

    if (questionSet == null) return const SizedBox.shrink();

    // Computed once per build and shared by all cards; each card used to
    // re-filter the full history itself.
    final visibleHistory = _visibleHistory;
    final int questionCount = questionSet.questions.length;
    final int itemCount = showAverage ? questionCount + 1 : questionCount;

    return Column(
      children: [
        _buildTimeRangeSelector(context, localization),
        const Divider(height: 1),
        _buildSelectionControls(context, localization),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 8, bottom: 80),
            itemCount: itemCount,
            itemBuilder: (context, index) {
              if (showAverage && index == questionCount) {
                return _buildAverageCard(context, localization, index, visibleHistory);
              }
              // Safety check to prevent index out of bounds during set transitions
              if (index >= questionCount) return const SizedBox.shrink();
              
              return _buildQuestionCard(context, index, questionSet.questions[index].text, visibleHistory);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSelectionControls(BuildContext context, AppLocalizations localization) {
    // Determine the tristate value
    bool? tristateValue;
    if (selectedQuestions.isEmpty) {
      tristateValue = false;
    } else {
      final bool allSelected = selectedQuestions.every((q) => q);
      final bool noneSelected = selectedQuestions.every((q) => !q);
      
      if (allSelected) {
        tristateValue = true;
      } else if (noneSelected) {
        tristateValue = false;
      } else {
        tristateValue = null; // Indeterminate state
      }
    }

    final primaryColor = Theme.of(context).primaryColor;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          Container(
            width: 50,
            alignment: Alignment.center,
            child: Checkbox(
              value: tristateValue,
              tristate: true,
              activeColor: primaryColor,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (_) {
                // If currently all are selected, deselect all.
                // In all other cases (none or partial), select all.
                onToggleAll(tristateValue != true);
              },
            ),
          ),
          const SizedBox(width: 12),
          Text(
            localization.all,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: tristateValue == true ? primaryColor : Colors.grey[700],
            ),
          ),
          const Spacer(),
          Text(
            localization.filterQuestions,
            style: TextStyle(fontSize: 11, color: Colors.grey[600], fontStyle: FontStyle.italic),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildQuestionCard(BuildContext context, int qIndex, String questionText, List<AssessmentEntry> visibleHistory) {
    final color = globalColorMap[qIndex + 1] ?? Colors.grey;
    final isSelected = qIndex < selectedQuestions.length ? selectedQuestions[qIndex] : false;

    final questionNotes = visibleHistory
        .where((entry) =>
            qIndex < entry.questionNotes.length &&
            entry.questionNotes[qIndex] != null &&
            entry.questionNotes[qIndex]!.isNotEmpty)
        .map((entry) => (entryId: entry.id, date: entry.timestamp, text: entry.questionNotes[qIndex]!))
        .toList();

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      elevation: isSelected ? 2 : 0,
      color: isSelected ? null : Theme.of(context).disabledColor.withValues(alpha: 0.05),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 50,
                decoration: BoxDecoration(
                  color: isSelected ? color.withValues(alpha: 0.5) : Colors.grey.withValues(alpha: 0.2),
                  borderRadius: const BorderRadius.only(bottomRight: Radius.circular(20)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 8),
                    Text(
                      "${qIndex + 1}",
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Checkbox(
                      value: isSelected,
                      activeColor: color,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (val) => onQuestionToggle(qIndex, val ?? false),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 4.0),
                  child: Text(
                    questionText,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? null : Colors.grey,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (isSelected && questionNotes.isNotEmpty)
            NotesCarousel(
              notes: questionNotes,
              color: color,
              highlightedEntryIds: highlightedEntryIds,
              onNoteTap: onNoteTap,
            ),
        ],
      ),
    );
  }

  Widget _buildAverageCard(BuildContext context, AppLocalizations localization, int avgIndex, List<AssessmentEntry> visibleHistory) {
    final bool isSelected = avgIndex < selectedQuestions.length ? selectedQuestions[avgIndex] : false;
    const color = Colors.red;

    final generalNotes = visibleHistory
        .where((entry) => entry.note != null && entry.note!.isNotEmpty)
        .map((entry) => (entryId: entry.id, date: entry.timestamp, text: entry.note!))
        .toList();

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      elevation: isSelected ? 2 : 0,
      color: isSelected ? color.withValues(alpha: 0.1) : Theme.of(context).disabledColor.withValues(alpha: 0.05),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 50,
                decoration: BoxDecoration(
                  color: isSelected ? color.withValues(alpha: 0.5) : Colors.grey.withValues(alpha: 0.2),
                  borderRadius: const BorderRadius.only(bottomRight: Radius.circular(20)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 8),
                    const Icon(Icons.functions, size: 20),
                    const SizedBox(height: 4),
                    Checkbox(
                      value: isSelected,
                      activeColor: color, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (val) => onQuestionToggle(avgIndex, val ?? false),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  child: Text(
                    localization.total,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? color : Colors.grey,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (isSelected && generalNotes.isNotEmpty)
            NotesCarousel(
              notes: generalNotes,
              color: color,
              highlightedEntryIds: highlightedEntryIds,
              onNoteTap: onNoteTap,
            ),
        ],
      ),
    );
  }

  Widget _buildTimeRangeSelector(BuildContext context, AppLocalizations localization) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildCompactIconButton(
                    icon: Icons.today,
                    onPressed: onTodayPressed,
                    color: Theme.of(context).primaryColor,
                    tooltip: localization.today,
                  ),
                  const SizedBox(width: 2),
                  _buildCompactIconButton(
                    icon: Icons.chevron_left,
                    onPressed: () => onNavigateTime(false),
                  ),
                  const SizedBox(width: 4),
                  // Wrap chips in a row without too much spacing
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: TimeRange.values.map((range) {
                      final isSelected = range == currentTimeRange;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.0),
                        child: ChoiceChip(
                          label: Text(
                            localization.timeRangeShort[range.index], 
                            style: const TextStyle(fontSize: 10)
                          ),
                          selected: isSelected,
                          onSelected: (_) => onTimeRangeChange(range),
                          visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          selectedColor: Theme.of(context).primaryColor,
                          labelStyle: TextStyle(
                            color: isSelected ? Colors.white : null,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(width: 4),
                  _buildCompactIconButton(
                    icon: Icons.chevron_right,
                    onPressed: () => onNavigateTime(true),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCompactIconButton({
    required IconData icon,
    required VoidCallback onPressed,
    Color? color,
    String? tooltip,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(6.0),
        child: Icon(icon, size: 24, color: color),
      ),
    );
  }
}
