import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/attendance.dart';
import '../providers/attendance_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/attendance_qr.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_empty_state.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';

/// 내 출퇴근 기록 — 한 달 단위, 최근 날짜가 위.
class MyAttendanceScreen extends StatefulWidget {
  const MyAttendanceScreen({super.key, this.initialMonth});

  final DateTime? initialMonth;

  @override
  State<MyAttendanceScreen> createState() => _MyAttendanceScreenState();
}

class _MyAttendanceScreenState extends State<MyAttendanceScreen> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = widget.initialMonth ?? DateTime.now();
    _month = DateTime(now.year, now.month);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    await context.read<AttendanceProvider>().loadMonth(_month);
  }

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _month.year == now.year && _month.month == now.month;
  }

  void _shift(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AttendanceProvider>();
    final status = provider.recordsStatus;
    final records = provider.records;
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: const CareVAppBar(title: '내 출퇴근 기록'),
      body: Column(
        children: [
          _MonthBar(
            month: _month,
            canGoNext: !_isCurrentMonth,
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
                    : _RecordList(records: records),
            },
          ),
        ],
      ),
    );
  }
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({
    required this.month,
    required this.canGoNext,
    required this.onPrev,
    required this.onNext,
  });

  final DateTime month;
  final bool canGoNext;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space2,
        vertical: AppSpacing.space1,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: '이전 달',
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left_rounded, semanticLabel: '이전 달'),
          ),
          SizedBox(
            width: 140,
            child: Text(
              '${month.year}년 ${month.month}월',
              textAlign: TextAlign.center,
              style: AppTypography.heading5.copyWith(
                color: AppSemanticColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: '다음 달',
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            onPressed: canGoNext ? onNext : null,
            icon: const Icon(
              Icons.chevron_right_rounded,
              semanticLabel: '다음 달',
            ),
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

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// "2026-11-28" → "11월 28일 (토)"
String recordDateLabel(String date) {
  final d = DateTime.tryParse(date);
  if (d == null) return date;
  return '${d.month}월 ${d.day}일 (${_weekdays[d.weekday - 1]})';
}

class _RecordList extends StatelessWidget {
  const _RecordList({required this.records});

  final List<AttendanceDay> records;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.space4),
      itemCount: records.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.cardGap),
      itemBuilder: (_, i) => _RecordTile(record: records[i]),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record});

  final AttendanceDay record;

  @override
  Widget build(BuildContext context) {
    final manual =
        record.checkInMethod == 'MANUAL' || record.checkOutMethod == 'MANUAL';
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space4,
        vertical: AppSpacing.space3,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recordDateLabel(record.date),
                  style: AppTypography.bodyLarge.copyWith(
                    color: AppSemanticColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (record.homePlaceLine != null)
                  Text(
                    record.homePlaceLine!,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
                if (manual)
                  Text(
                    '관리자가 고친 기록이 있어요',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textTertiary,
                    ),
                  ),
              ],
            ),
          ),
          _TimeCell(label: '출근', time: record.checkInTime),
          const SizedBox(width: AppSpacing.space4),
          _TimeCell(label: '퇴근', time: record.checkOutTime),
        ],
      ),
    );
  }
}

class _TimeCell extends StatelessWidget {
  const _TimeCell({required this.label, required this.time});

  final String label;
  final String? time;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label ${time == null ? '기록 없음' : clockLabel(time)}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            label,
            style: AppTypography.bodySmall.copyWith(
              color: AppSemanticColors.textSecondary,
            ),
          ),
          Text(
            time ?? '--:--',
            style: AppTypography.bodyLarge.copyWith(
              color: time == null
                  ? AppSemanticColors.textDisabled
                  : AppSemanticColors.textPrimary,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
