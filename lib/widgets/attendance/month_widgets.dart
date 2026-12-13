import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/attendance_view.dart';
import '../common/app_card.dart';
import '../common/app_pressable.dart';
import '../common/app_tag.dart';

/// 달 줄 — ‹ 2026년 12월 ›. 이번 달 다음은 못 간다.
class AttendanceMonthBar extends StatelessWidget {
  const AttendanceMonthBar({
    super.key,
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

/// 요약 3칸 — 일한 날 · 근무 시간 · 퇴근 안 찍음
class AttendanceSummaryCard extends StatelessWidget {
  const AttendanceSummaryCard({super.key, required this.summary});

  final MonthSummary summary;

  @override
  Widget build(BuildContext context) {
    final worked = summary.minutes > 0 ? formatWorked(summary.minutes) : '0분';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space4,
        0,
        AppSpacing.space4,
        AppSpacing.space3,
      ),
      child: AppCard(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.space3),
        child: IntrinsicHeight(
          child: Row(
            children: [
              _Cell(value: '${summary.days}일', label: '일한 날'),
              const VerticalDivider(
                width: 1,
                color: AppSemanticColors.borderSubtle,
              ),
              _Cell(value: worked, label: '근무 시간'),
              const VerticalDivider(
                width: 1,
                color: AppSemanticColors.borderSubtle,
              ),
              _Cell(
                value: '${summary.missed}일',
                label: '퇴근 안 찍음',
                alert: summary.missed > 0,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.value, required this.label, this.alert = false});

  final String value;
  final String label;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        label: '$label $value',
        excludeSemantics: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: AppTypography.heading5.copyWith(
                  color: alert
                      ? AppSemanticColors.statusErrorText
                      : AppSemanticColors.textPrimary,
                ),
              ),
            ),
            Text(
              label,
              style: AppTypography.bodySmall.copyWith(
                color: AppSemanticColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 하루 한 줄에 필요한 값 — 사람별 한 달·내 기록이 같이 쓴다.
class DayLine {
  const DayLine({
    required this.date,
    this.periods = const [],
    this.workedMinutes,
    this.vacation,
    this.note,
    this.manual = false,
    this.place,
    required this.isToday,
    required this.missed,
  });

  final String date;
  final List<String> periods;
  final int? workedMinutes;
  final String? vacation;
  final String? note;
  final bool manual;

  /// "어르신 댁 김순자 → 이정자"
  final String? place;
  final bool isToday;
  final bool missed;
}

/// "하루 두 번" — 구간이 둘 이상일 때
String timesPerDay(int n) {
  const words = {2: '두', 3: '세', 4: '네'};
  final w = words[n];
  return w == null ? '하루 $n번' : '하루 $w 번';
}

/// 한 날 줄 — 왼쪽 날짜, 가운데 구간(+장소·태그·메모), 오른쪽 합계·상태·고치기.
class DayRecordTile extends StatelessWidget {
  const DayRecordTile({
    super.key,
    required this.line,
    required this.spans,
    this.onTap,
    this.onFix,
  });

  final DayLine line;

  /// 구간들 — 비어 있으면 휴가 줄
  final List<({String? inTime, String? outTime})> spans;

  /// 줄 전체를 누를 때(고치기 시트)
  final VoidCallback? onTap;

  /// 퇴근 안 찍음 줄의 '고치기' 단추 — 없으면 단추를 안 보인다
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) {
    final l = line;
    final multi = spans.length > 1;
    final lastOpen = spans.isNotEmpty && spans.last.outTime == null;

    String mainText;
    if (spans.isEmpty) {
      mainText = l.vacation ?? '';
    } else if (multi) {
      mainText = spans
          .map((s) => '${s.inTime ?? ''}–${s.outTime ?? ''}')
          .join(' · ');
    } else {
      mainText = spanText(spans.first.inTime, spans.first.outTime);
    }
    if (l.missed) {
      mainText = spans.isEmpty
          ? '퇴근 안 찍음'
          : multi
          ? '$mainText 퇴근 안 찍음'
          : '${spans.first.inTime ?? ''} – 퇴근 안 찍음';
    }
    // 퇴근 안 찍은 날은 분을 안 보인다('0분' 대신 '–')
    final workedText = l.missed ? '' : formatWorked(l.workedMinutes);

    final mainColor = l.missed
        ? AppSemanticColors.statusErrorText
        : spans.isEmpty
        ? AppSemanticColors.statusInfoText
        : AppSemanticColors.textPrimary;

    Widget right;
    if (l.missed && onFix != null) {
      right = AttendanceFixChip(onPressed: onFix!);
    } else if (l.isToday && lastOpen) {
      right = Text(
        '근무 중',
        style: AppTypography.labelLarge.copyWith(
          color: AppSemanticColors.interactivePrimaryDefault,
          fontWeight: FontWeight.w700,
        ),
      );
    } else if (l.missed) {
      right = Text(
        '–',
        style: AppTypography.bodyMedium.copyWith(
          color: AppSemanticColors.textTertiary,
        ),
      );
    } else if (workedText.isNotEmpty) {
      right = Text(
        workedText,
        style: AppTypography.bodyMedium.copyWith(
          color: AppSemanticColors.textSecondary,
        ),
      );
    } else {
      right = const SizedBox.shrink();
    }

    final semantic = [
      dateLabelOf(l.date),
      if (l.isToday) '오늘',
      mainText,
      if (workedText.isNotEmpty) workedText,
    ].join(', ');

    final body = Container(
      color: l.isToday
          ? AppSemanticColors.surfaceSelected.withValues(alpha: 0.45)
          : null,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space4,
        vertical: AppSpacing.space3,
      ),
      child: Row(
        crossAxisAlignment: l.missed && onFix != null
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dayWeekdayLabel(l.date),
                  style: AppTypography.bodyLarge.copyWith(
                    color: AppSemanticColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (l.isToday)
                  Text(
                    '오늘',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppSemanticColors.interactivePrimaryDefault,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mainText,
                  style: AppTypography.bodyMedium.copyWith(
                    color: mainColor,
                    fontWeight: l.missed || spans.isEmpty
                        ? FontWeight.w700
                        : FontWeight.w400,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (multi)
                  Text(
                    timesPerDay(spans.length),
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
                if (l.place != null)
                  Text(
                    l.place!,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
                if (l.manual)
                  const Padding(
                    padding: EdgeInsets.only(top: AppSpacing.space0_5),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: AppTag(label: '직접 입력', tone: AppTagTone.warning),
                    ),
                  ),
                if (l.note != null)
                  Text(
                    '메모: ${l.note}',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.space2),
          Padding(padding: const EdgeInsets.only(top: 2), child: right),
        ],
      ),
    );

    if (onTap == null) {
      return Semantics(label: semantic, container: true, child: body);
    }
    return AppPressable(
      onTap: onTap,
      semanticLabel: '$semantic. 눌러서 시간 고치기',
      pressedScale: 1,
      child: body,
    );
  }
}

/// 고치기 단추 — 사람 줄에서도 같은 모양
class AttendanceFixChip extends StatelessWidget {
  const AttendanceFixChip({
    super.key,
    required this.onPressed,
    this.label = '고치기',
  });

  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onPressed,
      semanticLabel: label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space3,
          vertical: AppSpacing.space1_5,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppBorderRadius.lg),
          border: Border.all(color: AppSemanticColors.statusSuccessBorder),
        ),
        child: Text(
          label,
          style: AppTypography.labelLarge.copyWith(
            color: AppSemanticColors.interactivePrimaryDefault,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
