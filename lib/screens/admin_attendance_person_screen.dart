import 'package:flutter/material.dart';

import '../models/attendance.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_lines.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/attendance_view.dart';
import '../widgets/attendance/attendance_edit_sheet.dart';
import '../widgets/attendance/month_widgets.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_empty_state.dart';
import '../widgets/common/app_refresh.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';

/// 관리자 — 한 사람의 한 달 출퇴근. 줄을 누르면 그날 시간을 고친다.
class AdminAttendancePersonScreen extends StatefulWidget {
  const AdminAttendancePersonScreen({
    super.key,
    this.apiService,
    required this.personKey,
    required this.name,
    this.position,
    this.team,
    required this.month,
    this.today,
  });

  final ApiService? apiService;

  /// personId(없으면 memberId·이름)
  final String personKey;
  final String name;
  final String? position;
  final String? team;
  final DateTime month;

  /// 시험용 — "오늘"을 고정한다
  final DateTime? today;

  @override
  State<AdminAttendancePersonScreen> createState() =>
      _AdminAttendancePersonScreenState();
}

class _AdminAttendancePersonScreenState
    extends State<AdminAttendancePersonScreen> {
  late final ApiService _api = widget.apiService ?? ApiService();
  // 자정을 넘겨도 굳지 않게 getter
  String get _todayKey =>
      widget.today != null ? dateKeyOf(widget.today!) : seoulTodayKey();
  late DateTime _month = DateTime(widget.month.year, widget.month.month);
  MonthMember? _member;
  bool _loading = true;
  bool _failed = false;

  /// 서울 이번 달보다 앞일 때만 다음 달로 갈 수 있다
  bool get _canGoNext =>
      monthKeyOf(_month).compareTo(_todayKey.substring(0, 7)) < 0;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool keepData = false}) async {
    final asked = monthKeyOf(_month);
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _failed = false;
      if (!keepData) _member = null;
    });
    try {
      final res = await _api.getAttendanceMonthly(asked);
      if (!mounted || seq != _loadSeq) return;
      final monthly = AttendanceMonthly.fromJson(res);
      setState(() {
        _member = findMonthMember(monthly, widget.personKey, widget.name);
        _loading = false;
      });
    } catch (e) {
      debugPrint('[Attendance] 사람별 한 달 불러오기 실패: $e');
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _shift(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
    _load();
  }

  Future<void> _edit(MonthDay day) async {
    final m = _member;
    final saved = await AttendanceEditSheet.show(
      context,
      api: _api,
      target: AttendanceEditTarget(
        memberId: m != null && m.personId == null && m.memberId.isNotEmpty
            ? m.memberId
            : null,
        personId: m?.personId ?? (m == null ? widget.personKey : null),
        name: widget.name,
        date: day.date,
        periods: editablePeriods(day.periods, day.inTime, day.outTime),
        checkIn: day.inTime,
        checkOut: day.outTime,
        note: day.note,
      ),
    );
    if (saved && mounted) _load(keepData: true);
  }

  @override
  Widget build(BuildContext context) {
    final sub = [
      if (widget.team != null) widget.team!,
      if (widget.position != null) widget.position!,
    ].join(' · ');
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: CareVAppBar(title: '${widget.name} 출퇴근'),
      body: Column(
        children: [
          if (sub.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.space4,
                AppSpacing.space3,
                AppSpacing.space4,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  sub,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppSemanticColors.textSecondary,
                  ),
                ),
              ),
            ),
          AttendanceMonthBar(
            month: _month,
            canGoNext: _canGoNext,
            onPrev: () => _shift(-1),
            onNext: () => _shift(1),
          ),
          Expanded(child: _content()),
        ],
      ),
    );
  }

  Widget _content() {
    if (_loading && _member == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_failed && _member == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '기록을 불러오지 못했어요',
              style: AppTypography.bodyLarge.copyWith(
                color: AppSemanticColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.space3),
            SeedButton(
              label: '다시 불러오기',
              variant: SeedButtonVariant.neutralWeak,
              onPressed: _load,
            ),
          ],
        ),
      );
    }
    final m = _member;
    final days = <MonthDay>[
      if (m != null)
        for (final d in m.days.values)
          if (d.hasRecord || d.vacation != null) d,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final summary = summarizeMonth(
      m?.days.values ?? const [],
      todayKey: _todayKey,
    );
    return AppRefreshIndicator(
      onRefresh: () => _load(keepData: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: AppSpacing.space6),
        children: [
          AttendanceSummaryCard(summary: summary),
          if (days.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.space8),
              child: AppEmptyState(
                icon: Icons.event_available_outlined,
                title: '이 달 기록이 없어요',
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space4,
              ),
              child: AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: AppLines.between([for (final d in days) _tile(d)]),
                ),
              ),
            ),
          if (days.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.space5,
                AppSpacing.space3,
                AppSpacing.space5,
                0,
              ),
              child: Text(
                '날짜를 누르면 그날 시간을 고칠 수 있어요. 쉬는 날(주말)은 기록이 있을 때만 보여요.',
                style: AppTypography.bodySmall.copyWith(
                  color: AppSemanticColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(MonthDay d) {
    final periods = d.effectivePeriods;
    final missed = isMissedCheckout(
      date: d.date,
      todayKey: _todayKey,
      hasCheckedIn: d.hasRecord,
      periods: d.periods,
      checkOutTime: d.outTime,
    );
    final last = periods.isEmpty ? null : periods.last;
    return DayRecordTile(
      line: DayLine(
        date: d.date,
        workedMinutes: workedOr(d.workedMinutes, periods),
        vacation: d.hasRecord ? null : d.vacation,
        note: d.note,
        manual: d.isManual,
        place: placeSummary(
          inMethod: d.inMethod,
          inPlace: d.inPlace,
          inElderName: d.inElderName,
          outMethod: d.outMethod,
          outPlace: d.outPlace,
          outElderName: d.outElderName,
          open: last?.outTime == null,
        ),
        isToday: d.date == _todayKey,
        missed: missed,
      ),
      spans: [for (final p in periods) (inTime: p.inTime, outTime: p.outTime)],
      onTap: () => _edit(d),
      onFix: missed ? () => _edit(d) : null,
    );
  }
}
