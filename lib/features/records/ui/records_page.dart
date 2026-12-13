import 'package:flutter/material.dart';

import '../../../core/history/activity_record.dart';
import '../../../core/history/week_summary.dart';
import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/app_type.dart';
import '../../../core/ui/kit/navigation.dart';
import '../../../core/ui/scroll_more_hint.dart';
import '../data/records_repository.dart';
import '../domain/record_text.dart';
import 'record_detail_page.dart';
import 'record_widgets.dart';

enum RecordsTab {
  week('這一週'),
  past('過去紀錄');

  const RecordsTab(this.label);

  final String label;
}

class RecordsPage extends StatefulWidget {
  const RecordsPage({
    super.key,
    this.repository,
    this.now,
    this.initialTab = RecordsTab.week,
  });

  final RecordsRepository? repository;

  final DateTime Function()? now;
  final RecordsTab initialTab;

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> with WidgetsBindingObserver {
  late final RecordsRepository _repository = widget.repository ?? RecordsRepository();
  late RecordsTab _tab = widget.initialTab;

  late DateTime _today = _now();

  List<RecordEntry>? _week;

  late DateTime _month = DateTime.utc(_today.year, _today.month);
  List<RecordEntry>? _monthEntries;
  DateTime? _selected;
  DateTime? _firstMonth;

  DateTime _now() => today((widget.now ?? DateTime.now)());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  Future<void> _reload() async {
    final newDay = _now();
    if (newDay != _today) {
      _today = newDay;
      _month = DateTime.utc(newDay.year, newDay.month);
      _selected = null;
    }
    await Future.wait([_loadWeek(), _loadMonth()]);
  }

  Future<void> _loadWeek() async {
    final monday = mondayOf(_today);
    final entries = await _repository.between(monday, monday.add(const Duration(days: 6)));
    if (mounted) setState(() => _week = entries);
  }

  Future<void> _loadMonth() async {
    final month = _month;
    final months = await _repository.months();
    final entries = await _repository.between(month, DateTime.utc(month.year, month.month + 1, 0));
    if (!mounted || month != _month) return;
    setState(() {
      _firstMonth = months.isEmpty ? null : months.first;
      _monthEntries = entries;
      _selected ??= _defaultDay(entries);
    });
  }

  DateTime? _defaultDay(List<RecordEntry> entries) {
    if (_month.year == _today.year && _month.month == _today.month) return _today;
    if (entries.isEmpty) return null;
    return entries.map((entry) => entry.record.day).reduce((a, b) => a.isAfter(b) ? a : b);
  }

  void _showMonth(DateTime month) {
    setState(() {
      _month = month;
      _monthEntries = null;
      _selected = null;
    });
    _loadMonth();
  }

  Future<void> _open(RecordEntry entry) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => RecordDetailPage(entry: entry, today: _today),
      ),
    );
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Scaffold(
      backgroundColor: kPageBackground,
      body: SafeArea(
        child: ScrollMoreHint(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= 700 && box.maxWidth > box.maxHeight;
              final padding = centeredListPadding(
                box.maxWidth,
                maxWidth: wide ? 1200 : 820,
                padding: 20 * scale,
              );
              return ListView(
                padding: padding.copyWith(bottom: 32 * scale),
                children: [
                  _header(context),
                  SizedBox(height: 18 * scale),
                  RecordsSegments(
                    labels: [for (final tab in RecordsTab.values) tab.label],
                    selected: _tab.index,
                    onSelect: (index) => setState(() => _tab = RecordsTab.values[index]),
                  ),
                  SizedBox(height: 18 * scale),
                  ...switch (_tab) {
                    RecordsTab.week => _weekView(wide, scale),
                    RecordsTab.past => _pastView(wide, scale),
                  },
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final layout = ScreenLayout.of(context);
    final type = AppType.of(context);
    final device = layout.isTablet ? '這台平板' : '這支手機';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('紀錄', style: type.title),
                  const SizedBox(height: 4),
                  Text(
                    layout == ScreenLayout.phonePortrait ? '都存在$device' : '做了什麼、做了多少，都存在$device',
                    style: type.caption.copyWith(color: kInkSoft, fontSize: 18),
                  ),
                ],
              ),
            ),
            const FamilySettingsButton(),
          ],
        ),
      ],
    );
  }

  static const _loading = [
    Padding(
      padding: EdgeInsets.all(40),
      child: Center(child: CircularProgressIndicator()),
    ),
  ];

  List<Widget> _weekView(bool wide, double scale) {
    final entries = _week;
    if (entries == null) return _loading;
    final week = WeekSummary.of(_today, entries.map((entry) => entry.record));
    final card = WeekCard(week: week, today: _today);
    final days = [
      for (final group in groupEntriesByDay(entries))
        DayGroup(
          title: RecordText.dayHeading(group.day, _today),
          entries: group.entries,
          onOpen: _open,
        ),
    ];
    if (!wide) return [card, ...days];
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: card),
          SizedBox(width: 24 * scale),
          Expanded(
            flex: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: days.isEmpty ? [_hint('這週做過的活動會出現在這裡')] : days,
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _pastView(bool wide, double scale) {
    final entries = _monthEntries;
    final month = _month;
    final current = DateTime.utc(_today.year, _today.month);
    final first = _firstMonth;
    final calendar = MonthCalendar(
      month: month,
      activeDays: entries == null
          ? const {}
          : activeDaysInMonth(month, entries.map((entry) => entry.record)),
      today: _today,
      selected: _selected,
      onSelect: (day) => setState(() => _selected = day),
      onPrevious: first != null && month.isAfter(first)
          ? () => _showMonth(DateTime.utc(month.year, month.month - 1))
          : null,
      onNext: month.isBefore(current)
          ? () => _showMonth(DateTime.utc(month.year, month.month + 1))
          : null,
    );

    final selected = _selected;
    final dayEntries = [
      if (entries != null && selected != null)
        for (final entry in entries)
          if (entry.record.day == selected) entry,
    ];
    final List<Widget> day;
    if (entries == null) {
      day = _loading;
    } else if (dayEntries.isEmpty) {
      day = [_hint('點月曆上綠色的日子，看那一天做了什麼')];
    } else {
      day = [
        for (final group in groupEntriesByDay(dayEntries))
          DayGroup(
            title: RecordText.dayHeading(group.day, _today),
            entries: group.entries,
            onOpen: _open,
          ),
      ];
    }

    if (!wide) return [calendar, ...day];
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: calendar),
          SizedBox(width: 24 * scale),
          Expanded(
            flex: 5,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: day),
          ),
        ],
      ),
    ];
  }

  Widget _hint(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kInkMuted),
    ),
  );
}
