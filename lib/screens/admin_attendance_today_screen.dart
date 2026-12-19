import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/attendance.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_lines.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/attendance_view.dart';
import '../widgets/attendance/attendance_edit_sheet.dart';
import '../widgets/attendance/attendance_today_widgets.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_empty_state.dart';
import '../widgets/common/app_refresh.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';
import 'admin_attendance_person_screen.dart';
import 'admin_attendance_scans_screen.dart';

/// 관리자 "출퇴근 현황" — 날짜를 넘겨 가며 보고, 걸러 보고, 시간을 고친다.
class AdminAttendanceTodayScreen extends StatefulWidget {
  const AdminAttendanceTodayScreen({super.key, this.apiService, this.today});

  final ApiService? apiService;

  /// 시험용 — "오늘"을 고정한다
  final DateTime? today;

  @override
  State<AdminAttendanceTodayScreen> createState() =>
      _AdminAttendanceTodayScreenState();
}

class _AdminAttendanceTodayScreenState
    extends State<AdminAttendanceTodayScreen> {
  late final ApiService _api = widget.apiService ?? ApiService();
  // 자정을 넘겨도 굳지 않게 getter
  String get _todayKey =>
      widget.today != null ? dateKeyOf(widget.today!) : seoulTodayKey();
  late String _date = _todayKey;
  int _loadSeq = 0;
  AttendanceDaily? _data;
  bool _loading = true;
  bool _failed = false;
  AttendanceFilter _filter = AttendanceFilter.all;
  AttendanceSort _sort = AttendanceSort.vacation;

  bool get _isToday => _date == _todayKey;
  bool get _isPast => _date.compareTo(_todayKey) < 0;

  @override
  void initState() {
    super.initState();
    _load();
    _loadSort();
  }

  /// 고른 정렬은 이 기기에 기억한다
  Future<void> _loadSort() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = parseSort(prefs.getString(attendanceSortKey));
      if (mounted && saved != _sort) setState(() => _sort = saved);
    } catch (e) {
      debugPrint('[Attendance] 정렬 기억 읽기 실패: $e');
    }
  }

  Future<void> _setSort(AttendanceSort s) async {
    setState(() => _sort = s);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(attendanceSortKey, s.name);
    } catch (e) {
      debugPrint('[Attendance] 정렬 기억 저장 실패: $e');
    }
  }

  Future<void> _load({bool keepData = false}) async {
    final asked = _date;
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _failed = false;
      if (!keepData) _data = null;
    });
    try {
      final res = await _api.getAttendanceDaily(asked);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _data = AttendanceDaily.fromJson(res);
        _loading = false;
      });
    } catch (e) {
      debugPrint('[Attendance] 출퇴근 현황 불러오기 실패: $e');
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _goTo(String date) {
    if (date.compareTo(_todayKey) > 0 || date == _date) return;
    setState(() {
      _date = date;
      _filter = AttendanceFilter.all;
    });
    _load();
  }

  Future<void> _pickDate() async {
    final last = parseDateKey(_todayKey) ?? DateTime.now();
    final first = DateTime(last.year - 2, last.month, last.day);
    var current = parseDateKey(_date) ?? last;
    // 2년 넘게 뒤로 갔어도 달력이 터지지 않게 범위 안으로
    if (current.isBefore(first)) current = first;
    if (current.isAfter(last)) current = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: first,
      lastDate: last,
      locale: const Locale('ko', 'KR'),
      helpText: '날짜 고르기',
      cancelText: '취소',
      confirmText: '확인',
    );
    if (!mounted) return;
    if (picked != null) _goTo(dateKeyOf(picked));
  }

  Future<void> _edit(AttendanceRow row) async {
    final saved = await AttendanceEditSheet.show(
      context,
      api: _api,
      target: AttendanceEditTarget(
        memberId: row.memberId.isEmpty ? null : row.memberId,
        personId: row.personId,
        name: row.name,
        date: _date,
        periods: editablePeriods(
          row.periods,
          row.checkInTime,
          row.checkOutTime,
        ),
        checkIn: row.checkInTime,
        checkOut: row.checkOutTime,
        note: row.note,
      ),
    );
    if (saved && mounted) _load(keepData: true);
  }

  Future<void> _openPerson(AttendanceRow row) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminAttendancePersonScreen(
          apiService: _api,
          personKey: row.personKey,
          name: row.name,
          position: row.position,
          team: row.team,
          month: parseDateKey(_date) ?? DateTime.now(),
          today: widget.today,
        ),
      ),
    );
    if (mounted) _load(keepData: true);
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: CareVAppBar(
        title: '출퇴근 현황',
        actions: [
          IconButton(
            tooltip: '찍은 위치 지도',
            icon: const Icon(Icons.map_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AdminAttendanceScansScreen(
                  date: _date,
                  apiService: widget.apiService,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: AppSpacing.space2),
          AttendanceDateBar(
            date: _date,
            isToday: _isToday,
            onPrev: () => _goTo(shiftDateKey(_date, -1)),
            onNext: _isToday ? null : () => _goTo(shiftDateKey(_date, 1)),
            onPickDate: _pickDate,
            onToday: () => _goTo(_todayKey),
          ),
          Expanded(child: _content(data)),
        ],
      ),
    );
  }

  Widget _content(AttendanceDaily? data) {
    if (_loading && data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_failed && data == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '현황을 불러오지 못했어요',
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
    final d = data!;
    final counts = countRows(d.rows, date: _date, todayKey: _todayKey);
    // 보이던 칸이 사라졌으면(고친 뒤 '퇴근 안 찍음'이 0이 되면) 전체로
    final filters = visibleFilters(counts, isPast: _isPast);
    final filter = filters.contains(_filter) ? _filter : AttendanceFilter.all;
    final rows = filterRows(
      d.rows,
      filter,
      date: _date,
      todayKey: _todayKey,
      sort: _sort,
    );
    final groups = groupRejected(d.rejected, d.rows);
    return Column(
      children: [
        AttendanceFilterChips(
          counts: counts,
          selected: filter,
          isPast: _isPast,
          onSelect: (f) => setState(() => _filter = f),
        ),
        AttendanceSortPicker(value: _sort, onChanged: _setSort),
        Expanded(
          child: AppRefreshIndicator(
            onRefresh: () => _load(keepData: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.space4,
                AppSpacing.space1,
                AppSpacing.space4,
                AppSpacing.space6,
              ),
              children: [
                if (d.rows.isEmpty)
                  const AppEmptyState(
                    icon: Icons.groups_outlined,
                    title: '표시할 직원이 없어요',
                  )
                else if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.space8),
                    child: AppEmptyState(
                      icon: Icons.filter_list_rounded,
                      title: '이 조건에 맞는 직원이 없어요',
                    ),
                  )
                else
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: AppLines.between([
                        for (final r in rows) _personRow(r, d),
                      ]),
                    ),
                  ),
                if (_isPast &&
                    filter == AttendanceFilter.missed &&
                    rows.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.space3),
                    child: Text(
                      '지난 날에 퇴근이 없으면 ‘근무 중’ 대신 ‘퇴근 안 찍음’으로 보여요. ‘고치기’를 누르면 그 자리에서 시간을 넣어요.',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppSemanticColors.textSecondary,
                      ),
                    ),
                  ),
                if (groups.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.space5),
                  Padding(
                    padding: const EdgeInsets.only(
                      left: AppSpacing.space1,
                      bottom: AppSpacing.space2,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(
                        rejectedHeader(groups),
                        style: AppTypography.labelLarge.copyWith(
                          color: AppSemanticColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: AppLines.between([
                        for (final g in groups)
                          RejectedGroupRow(
                            group: g,
                            onAddTime: g.canAddTime
                                ? () => _edit(g.row!)
                                : null,
                          ),
                      ]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _personRow(AttendanceRow r, AttendanceDaily d) {
    final status = statusOfRow(r, date: _date, todayKey: _todayKey);
    return AttendancePersonRow(
      row: r,
      status: status,
      isPast: _isPast,
      attempts: r.hasCheckedIn ? 0 : rejectedCountFor(r, d.rejected),
      onTap: () => _openPerson(r),
      onFix: status == AttendanceStatus.missed ? () => _edit(r) : null,
    );
  }
}
