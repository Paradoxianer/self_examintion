import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:self_examination/localizations/app_localizations.dart';
import 'package:self_examination/models/assessment_entry.dart';
import 'package:self_examination/utils/assessment_calculator.dart';
import 'package:self_examination/utils/local_storage.dart';
import 'package:self_examination/widgets/chart_control_widget.dart';
import 'package:self_examination/widgets/comparison_chart.dart';
import 'package:self_examination/widgets/radar_chart_widget.dart';
import 'package:self_examination/widgets/time_chart_widget.dart';
import 'package:self_examination/screens/settings_screen.dart';
import 'package:self_examination/widgets/question_set_selection.dart';

/// A screen that displays assessment results through various interactive charts.
/// Supports swiping between Timeline, Comparison, and Radar views.
class ChartScreen extends StatefulWidget {
  const ChartScreen({super.key});

  @override
  _ChartScreenState createState() => _ChartScreenState();
}

class _ChartScreenState extends State<ChartScreen> {
  final LocalStorage _localStorage = LocalStorage();
  late PageController _pageController;

  /// What is on screen; null until the first load has finished.
  _ChartData? _data;
  int _loadId = 0;
  /// Stays set until fresh dates have arrived, even if that load is overtaken.
  bool _datesOutdated = true;
  late String _author;

  List<bool> _selectedQuestions = [];
  // The requested window. It can be briefly ahead of [_data] while loading.
  TimeRange _currentTimeRange = TimeRange.all;
  DateTime? _referenceDate;
  int _currentPage = 0;
  /// Links a chart point and its notes; set by tapping either one (#60).
  Set<String> _highlightedEntryIds = {};

  @override
  void initState() {
    super.initState();
    _author = _localStorage.getCurrentAuthor();
    _currentPage = _localStorage.getInt('lastChartIndex', defaultValue: 0);
    _pageController = PageController(initialPage: _currentPage);
    _loadStoredFilters();
    _loadHistory();
    _localStorage.assessmentNotifier.addListener(_onAssessmentsChanged);
  }

  @override
  void dispose() {
    _localStorage.assessmentNotifier.removeListener(_onAssessmentsChanged);
    _pageController.dispose();
    super.dispose();
  }

  void _onAssessmentsChanged() {
    _datesOutdated = true;
    _loadHistory();
  }

  /// Loads the period that is currently selected, filtered by the database
  /// (#33). Only called when the data or the period changes, never from
  /// build(), so filter taps and page swipes don't touch the database.
  Future<void> _loadHistory() async {
    final int loadId = ++_loadId;
    final String author = _localStorage.getCurrentAuthor();
    final bool authorChanged = author != _author;

    final List<DateTime> dates = _datesOutdated ? await _localStorage.loadAssessmentTimestamps() : _data!.availableDates;
    if (!mounted || loadId != _loadId) return;

    final TimeRange range = _currentTimeRange;
    final DateTime newestDate = dates.isNotEmpty ? dates.last : DateTime.now();
    final DateTime referenceDate = authorChanged ? newestDate : _referenceDate ?? newestDate;
    final List<AssessmentEntry> history = range == TimeRange.all
        ? await _localStorage.loadAssessmentEntries()
        : await _localStorage.loadAssessmentEntriesInRange(
            AssessmentCalculator.getPeriodStart(referenceDate, range),
            AssessmentCalculator.getPeriodEnd(referenceDate, range),
          );
    // A newer request (e.g. fast tapping through weeks) wins.
    if (!mounted || loadId != _loadId) return;

    setState(() {
      _datesOutdated = false;
      _highlightedEntryIds = {};
      if (authorChanged) {
        _author = author;
        _selectedQuestions = [];
      }
      _referenceDate = referenceDate;
      _data = _ChartData(availableDates: dates, history: history, range: range, referenceDate: referenceDate);
      // Without a reference date the newest entry's period is loaded, so the
      // first load of a question set always has an entry to size this by.
      if (_selectedQuestions.isEmpty && history.isNotEmpty) {
        final int length = history.last.values.length + 1;
        final saved = _localStorage.getBoolList('chartSelectedQuestions_$author');
        _selectedQuestions = saved?.length == length ? saved! : List.filled(length, true);
      }
    });
  }

  void _showPeriod(TimeRange range, DateTime? referenceDate) {
    _currentTimeRange = range;
    _referenceDate = referenceDate;
    _loadHistory();
  }

  void _loadStoredFilters() {
    String? savedRange = _localStorage.getString('chartTimeRange');
    if (savedRange != null) {
      _currentTimeRange = TimeRange.values.firstWhere((e) => e.toString() == savedRange, orElse: () => TimeRange.all);
    }
  }

  /// Saves the current chart configuration to local storage using author-specific keys.
  void _saveSettings() {
    final authorKey = _localStorage.getCurrentAuthor();
    _localStorage.setBoolList('chartSelectedQuestions_$authorKey', _selectedQuestions);
    _localStorage.setString('chartTimeRange', _currentTimeRange.toString());
    _localStorage.setInt('lastChartIndex', _currentPage);
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (data.availableDates.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const QuestionSetSelection()),
        body: Center(child: Text(AppLocalizations.of(context)!.noHistory)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const QuestionSetSelection(),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: OrientationBuilder(
        builder: (context, orientation) {
          return orientation == Orientation.portrait
              ? Column(
                  children: [
                    _buildChartCarousel(data),
                    _buildPageIndicator(),
                    const Divider(height: 1),
                    Expanded(flex: 3, child: _buildControls(data)),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: Column(
                        children: [
                          Expanded(child: _buildChartCarousel(data)),
                          _buildPageIndicator(),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 4, child: _buildControls(data)),
                  ],
                );
        },
      ),
    );
  }

  Widget _buildChartCarousel(_ChartData data) {
    return SizedBox(
      height: 300,
      child: Stack(
        children: [
          PageView(
            controller: _pageController,
            onPageChanged: (index) {
              setState(() => _currentPage = index);
              _saveSettings();
            },
            children: [
              TimeChartWidget(
                assessmentHistory: data.history,
                selectedQuestions: _selectedQuestions,
                currentTimeRange: data.range,
                referenceDate: data.referenceDate,
                highlightedEntryIds: _highlightedEntryIds,
                // Tapping the highlighted point again clears it.
                onPointTap: (ids) =>
                    setState(() => _highlightedEntryIds = setEquals(ids, _highlightedEntryIds) ? {} : ids),
              ),
              ComparisonChartWidget(
                availableDates: data.availableDates,
                loadRange: _localStorage.loadAssessmentEntriesInRange,
                selectedQuestions: _selectedQuestions,
                currentTimeRange: data.range,
                referenceDate: data.referenceDate,
              ),
              RadarChartWidget(
                assessmentHistory: data.history,
                selectedQuestions: _selectedQuestions,
                currentTimeRange: data.range,
                referenceDate: data.referenceDate,
              ),
            ],
          ),
          // Navigation arrows remain the same...
          if (_currentPage > 0)
            _buildNavArrow(
                Icons.chevron_left,
                Alignment.centerLeft,
                () => _pageController.previousPage(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                    )),
          if (_currentPage < 2)
            _buildNavArrow(
                Icons.chevron_right,
                Alignment.centerRight,
                () => _pageController.nextPage(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                    )),
        ],
      ),
    );
  }

  Widget _buildNavArrow(IconData icon, Alignment alignment, VoidCallback onPressed) {
    return Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0),
        child: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.surface.withValues(alpha: 0.5),
          child: IconButton(
            icon: Icon(icon),
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }

  Widget _buildPageIndicator() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(
            3,
            (index) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _currentPage == index ? Theme.of(context).primaryColor : Colors.grey.shade300,
                  ),
                )),
      ),
    );
  }

  Widget _buildControls(_ChartData data) {
    return ChartControlWidget(
      assessmentHistory: data.history,
      selectedQuestions: _selectedQuestions,
      currentTimeRange: data.range,
      referenceDate: data.referenceDate,
      showAverage: true,
      highlightedEntryIds: _highlightedEntryIds,
      onNoteTap: (id) => setState(() => _highlightedEntryIds = {id}),
      onQuestionToggle: (index, value) {
        setState(() => _selectedQuestions[index] = value);
        _saveSettings();
      },
      onToggleAll: (value) {
        setState(() {
          for (int i = 0; i < _selectedQuestions.length; i++) {
            _selectedQuestions[i] = value;
          }
        });
        _saveSettings();
      },
      onTimeRangeChange: (range) {
        _showPeriod(range, null);
        _saveSettings();
      },
      onNavigateTime: (next) {
        final int step = next ? 1 : -1;
        final DateTime date = _referenceDate ?? data.referenceDate;
        switch (_currentTimeRange) {
          case TimeRange.twoDays:
            _showPeriod(_currentTimeRange, DateTime(date.year, date.month, date.day + 2 * step));
          case TimeRange.week:
            _showPeriod(_currentTimeRange, DateTime(date.year, date.month, date.day + 7 * step));
          case TimeRange.month:
            _showPeriod(_currentTimeRange, DateTime(date.year, date.month + step, 1));
          case TimeRange.year:
            _showPeriod(_currentTimeRange, DateTime(date.year + step, 1, 1));
          case TimeRange.all:
            break;
        }
      },
      onTodayPressed: () => _showPeriod(_currentTimeRange, null),
    );
  }
}

/// A loaded period together with the filter it was loaded for, so charts
/// never render entries of one period with the axes of another.
class _ChartData {
  final List<DateTime> availableDates;
  final List<AssessmentEntry> history;
  final TimeRange range;
  final DateTime referenceDate;

  const _ChartData({
    required this.availableDates,
    required this.history,
    required this.range,
    required this.referenceDate,
  });
}
