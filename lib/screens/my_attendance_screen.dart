import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/attendance.dart';
import '../providers/attendance_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_lines.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/attendance_view.dart';
import '../widgets/attendance/month_widgets.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_empty_state.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';

/// 내 출퇴근 기록 — 한 달 단위, 최근 날짜가 위.
class MyAttendanceScreen extends StatefulWidget {
  const MyAttendanceScreen({super.key, this.initialMonth, this.today});

  final DateTime? initialMonth;

  /// 시험용 — "오늘"을 고정한다
  final DateTime? today;

  @override
  State<MyAttendanceScreen> createState() => _MyAttendanceScreenState();
}

class _MyAttendanceScreenState extends State<MyAttendanceScreen> {
  late DateTime _month;
  // 자정을 넘겨도 굳지 않게 getter
  String get _todayKey =>
      widget.today != null ? dateKeyOf(widget.today!) : seoulTodayKey();

  @override
  void initState() {
    super.initState();
    // 기기 시간대와 상관없이 서울 오늘이 기준
    final now =
        widget.initialMonth ?? parseDateKey(_todayKey) ?? DateTime.now();
    _month = DateTime(now.year, now.month);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    await context.read<AttendanceProvider>().loadMonth(_month);
  }

  /// 서울 이번 달보다 앞일 때만 다음 달로 갈 수 있다
  bool get _canGoNext =>
      monthKeyOf(_month).compareTo(_todayKey.substring(0, 7)) < 0;

  void _shift(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AttendanceProvider>();
    final status = provider.recordsStatus;
    // 이번 달이면 오늘 줄(근무 중)도 함께 — 서버는 오늘을 records 밖 today로 준다
    final today = provider.today;
    final records = [
      if (today != null &&
          today.hasCheckedIn &&
          today.date.startsWith(monthKeyOf(_month)) &&
          !provider.records.any((r) => r.date == today.date))
        today,
      ...provider.records,
    ];
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: const CareVAppBar(title: '내 출퇴근 기록'),
      body: Column(
        children: [
          AttendanceMonthBar(
            month: _month,
            canGoNext: _canGoNext,
            onPrev: () => _shift(-1),
            onNext: () => _shift(1),
          ),
          Expanded(
            child: switch (status) {
              AttendanceLoadStatus.loading || AttendanceLoadStatus.idle =>
                const Center(child: CircularProgressIndicator()),
              AttendanceLoadStatus.error => _ErrorView(onRetry: _load),
              AttendanceLoadStatus.loaded =>
                records.isEmpty
                    ? const AppEmptyState(
                        icon: Icons.event_available_outlined,
                        title: '이 달 기록이 없어요',
                        description: 'QR을 찍어 출근하면 여기에 쌓여요.',
                      )
                    : _RecordList(records: records, todayKey: _todayKey),
            },
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space6),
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
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

/// "2026-11-28" → "11월 28일 (토)"
String recordDateLabel(String date) => dateLabelOf(date);

class _RecordList extends StatelessWidget {
  const _RecordList({required this.records, required this.todayKey});

  final List<AttendanceDay> records;
  final String todayKey;

  @override
  Widget build(BuildContext context) {
    final summary = summarizeMine(records, todayKey: todayKey);
    final notice = missedNotice(missedDatesOfMine(records, todayKey: todayKey));
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.space6),
      children: [
        AttendanceSummaryCard(summary: summary),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.space4,
              0,
              AppSpacing.space4,
              AppSpacing.space3,
            ),
            child: _MissedNotice(title: notice.title, body: notice.body),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space4),
          child: AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: AppLines.between([for (final r in records) _tile(r)]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tile(AttendanceDay r) {
    final periods = r.periods.isNotEmpty
        ? r.periods
        : [
            if (r.checkInTime != null)
              AttendancePeriod(inTime: r.checkInTime, outTime: r.checkOutTime),
          ];
    final missed = isMissedCheckout(
      date: r.date,
      todayKey: todayKey,
      hasCheckedIn: r.hasCheckedIn,
      periods: r.periods,
      checkOutTime: r.checkOutTime,
    );
    final manual =
        r.checkInMethod == 'MANUAL' ||
        r.checkOutMethod == 'MANUAL' ||
        r.periods.any((p) => p.isManual);
    return DayRecordTile(
      line: DayLine(
        date: r.date,
        workedMinutes: workedOr(r.workedMinutes, periods),
        manual: manual,
        place: placeSummary(
          inMethod: r.checkInMethod,
          inPlace: r.checkInPlace,
          inElderName: r.checkInElderName,
          outMethod: r.checkOutMethod,
          outPlace: r.checkOutPlace,
          outElderName: r.checkOutElderName,
          open: periods.isNotEmpty && periods.last.outTime == null,
        ),
        isToday: r.date == todayKey,
        missed: missed,
      ),
      spans: [for (final p in periods) (inTime: p.inTime, outTime: p.outTime)],
    );
  }
}

class _MissedNotice extends StatelessWidget {
  const _MissedNotice({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$title. $body',
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space4,
            vertical: AppSpacing.space3,
          ),
          decoration: BoxDecoration(
            color: AppSemanticColors.statusErrorBackground,
            borderRadius: BorderRadius.circular(AppBorderRadius.xl),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.labelLarge.copyWith(
                  color: AppSemanticColors.statusErrorText,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                body,
                style: AppTypography.bodySmall.copyWith(
                  color: AppSemanticColors.statusErrorText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
