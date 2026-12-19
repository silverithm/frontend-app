import 'package:flutter/material.dart';

import '../../models/attendance.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/attendance_view.dart';
import '../common/app_pressable.dart';
import '../common/app_tag.dart';
import 'month_widgets.dart';

/// 날짜 줄 — ‹ 12월 11일 (금) [오늘] [달력] › . 오늘 이후로는 못 가고, 지난 날이면 '오늘로'.
class AttendanceDateBar extends StatelessWidget {
  const AttendanceDateBar({
    super.key,
    required this.date,
    required this.isToday,
    required this.onPrev,
    required this.onNext,
    required this.onPickDate,
    required this.onToday,
  });

  final String date;
  final bool isToday;
  final VoidCallback onPrev;
  final VoidCallback? onNext;
  final VoidCallback onPickDate;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space1),
      child: Row(
        children: [
          IconButton(
            tooltip: '전날',
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left_rounded, semanticLabel: '전날'),
          ),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.space2,
              runSpacing: AppSpacing.space1,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    dateLabelOf(date),
                    style: AppTypography.heading5.copyWith(
                      color: AppSemanticColors.textPrimary,
                    ),
                  ),
                ),
                if (isToday)
                  const AppTag(label: '오늘', tone: AppTagTone.accent)
                else
                  _PillButton(label: '오늘로', onTap: onToday, strong: true),
                _PillButton(label: '달력', onTap: onPickDate),
              ],
            ),
          ),
          IconButton(
            tooltip: '다음날',
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded, semanticLabel: '다음날'),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.onTap,
    this.strong = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      semanticLabel: label == '달력' ? '날짜 고르기' : label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space3,
          vertical: AppSpacing.space1,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppBorderRadius.full),
          border: Border.all(
            color: strong
                ? AppSemanticColors.statusSuccessBorder
                : AppSemanticColors.borderDefault,
          ),
          color: AppSemanticColors.surfaceDefault,
        ),
        child: Text(
          label,
          style: AppTypography.labelMedium.copyWith(
            color: strong
                ? AppSemanticColors.interactivePrimaryDefault
                : AppSemanticColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// 정렬 고르기 — "정렬 휴무자 먼저 ▾". 고른 값은 화면이 기기에 기억한다
class AttendanceSortPicker extends StatelessWidget {
  const AttendanceSortPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final AttendanceSort value;
  final ValueChanged<AttendanceSort> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space4,
        0,
        AppSpacing.space4,
        AppSpacing.space1,
      ),
      child: Align(
        alignment: Alignment.centerRight,
        child: PopupMenuButton<AttendanceSort>(
          tooltip: '정렬 고르기',
          initialValue: value,
          onSelected: onChanged,
          itemBuilder: (_) => [
            for (final s in AttendanceSort.values)
              PopupMenuItem(value: s, child: Text(sortLabel(s))),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Semantics(
              button: true,
              label: '정렬 ${sortLabel(value)}. 눌러서 바꾸기',
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '정렬',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textTertiary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.space1_5),
                  Text(
                    sortLabel(value),
                    style: AppTypography.labelLarge.copyWith(
                      color: AppSemanticColors.textPrimary,
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 22,
                    color: AppSemanticColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 걸러 보기 칩 줄(가로 스크롤)
class AttendanceFilterChips extends StatelessWidget {
  const AttendanceFilterChips({
    super.key,
    required this.counts,
    required this.selected,
    required this.isPast,
    required this.onSelect,
  });

  final AttendanceFilterCounts counts;
  final AttendanceFilter selected;
  final bool isPast;
  final ValueChanged<AttendanceFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    final filters = visibleFilters(counts, isPast: isPast);
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space4),
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.space1_5),
        itemBuilder: (_, i) {
          final f = filters[i];
          return Center(
            child: _FilterChip(
              label: filterLabel(f, isPast: isPast),
              count: counts.of(f),
              selected: f == selected,
              warn: f == AttendanceFilter.missed,
              onTap: () => onSelect(f),
            ),
          );
        },
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.warn,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final bool warn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? (warn
              ? AppSemanticColors.statusWarningText
              : AppSemanticColors.interactivePrimaryDefault)
        : AppSemanticColors.surfaceDefault;
    final fg = selected
        ? AppSemanticColors.textInverse
        : (warn
              ? AppSemanticColors.statusWarningText
              : AppSemanticColors.textPrimary);
    return Semantics(
      selected: selected,
      button: true,
      label: '$label $count명',
      excludeSemantics: true,
      child: AppPressable(
        onTap: onTap,
        isButton: false,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppBorderRadius.full),
            border: Border.all(
              color: selected
                  ? bg
                  : (warn
                        ? AppSemanticColors.statusWarningBorder
                        : AppSemanticColors.borderDefault),
            ),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$label '),
                TextSpan(
                  text: '$count',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            style: AppTypography.labelLarge.copyWith(color: fg),
          ),
        ),
      ),
    );
  }
}

/// 사람 줄 — 이름(+관리자)·팀·직책 / 오른쪽 '상태 시간' 한 줄 + 장소·구간 둘째 줄 / ›(퇴근 안 찍음은 '고치기')
class AttendancePersonRow extends StatelessWidget {
  const AttendancePersonRow({
    super.key,
    required this.row,
    required this.status,
    required this.isPast,
    this.attempts = 0,
    required this.onTap,
    this.onFix,
  });

  final AttendanceRow row;
  final AttendanceStatus status;
  final bool isPast;

  /// 출근 기록이 없는 사람의 인정 안 된 시도 횟수
  final int attempts;
  final VoidCallback onTap;

  /// 퇴근 안 찍음 줄에서 바로 고치기 시트를 연다
  final VoidCallback? onFix;

  /// 구간 — periods가 없으면(옛 서버) 첫 출근~마지막 퇴근 하나
  List<AttendancePeriod> get _periods => row.periods.isNotEmpty
      ? row.periods
      : [
          if (row.checkInTime != null)
            AttendancePeriod(
              inTime: row.checkInTime,
              outTime: row.checkOutTime,
            ),
        ];

  /// "근무 8시간 13분 · 휴게 1시간 뺌" — 휴게 자동 빼기를 켠 기관에서 뺀 줄만
  String? get _breakNote {
    final b = row.breakMinutes;
    if (b == null || b <= 0) return null;
    final worked = formatWorked(workedOr(row.workedMinutes, _periods));
    return worked.isEmpty
        ? '휴게 ${formatWorked(b)} 뺌'
        : '근무 $worked · 휴게 ${formatWorked(b)} 뺌';
  }

  ({String word, String? time, String? sub, Color color, bool subError})
  _texts() {
    final periods = _periods;
    final multi = periods.length > 1;
    final place = placeSummary(
      inMethod: row.checkInMethod,
      inPlace: row.checkInPlace,
      inElderName: row.checkInElderName,
      outMethod: row.checkOutMethod,
      outPlace: row.checkOutPlace,
      outElderName: row.checkOutElderName,
      open: status == AttendanceStatus.working,
    );
    final word = statusWord(status, vacation: row.vacation, isPast: isPast);
    switch (status) {
      case AttendanceStatus.vacation:
        return (
          word: word,
          time: null,
          sub: null,
          color: AppSemanticColors.statusInfoText,
          subError: false,
        );
      case AttendanceStatus.missed:
        return (
          word: word,
          time: null,
          sub: multi ? periodsText(periods) : spanText(row.checkInTime, null),
          color: AppSemanticColors.statusErrorText,
          subError: false,
        );
      case AttendanceStatus.working:
        return (
          word: word,
          time: multi ? '${periods.length}번째' : spanText(row.checkInTime, null),
          sub: multi ? periodsText(periods) : place,
          color: AppSemanticColors.interactivePrimaryDefault,
          subError: false,
        );
      case AttendanceStatus.done:
        return (
          word: word,
          time: multi
              ? (formatWorked(workedOr(row.workedMinutes, periods)).isEmpty
                    ? '–'
                    : formatWorked(workedOr(row.workedMinutes, periods)))
              : spanText(row.checkInTime, row.checkOutTime),
          sub: multi ? periodsText(periods) : place,
          color: AppSemanticColors.textPrimary,
          subError: false,
        );
      case AttendanceStatus.notYet:
        return (
          word: word,
          time: null,
          sub: attempts > 0 ? '인정 안 된 시도 $attempts번' : null,
          color: AppSemanticColors.textTertiary,
          subError: attempts > 0,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = [
      if (row.team != null) row.team!,
      if (row.position != null) row.position!,
    ].join(' · ');
    final t = _texts();
    final summary = [
      row.name,
      if (row.admin) '관리자',
      t.word,
      if (t.time != null) t.time!,
      if (t.sub != null) t.sub!,
      if (_breakNote != null) _breakNote!,
      if (row.closed) '마감',
    ].join(', ');
    return AppPressable(
      onTap: onTap,
      semanticLabel: '$summary. 눌러서 한 달 기록 보기',
      pressedScale: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: row.closed
                ? AppSemanticColors.statusSuccessBackground
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.space4,
              right: AppSpacing.space2,
              top: AppSpacing.space2,
              bottom: AppSpacing.space2,
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (row.closed) ...[
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppSemanticColors.statusSuccessIcon,
                            ),
                            const SizedBox(width: AppSpacing.space1),
                          ],
                          Flexible(
                            child: Text(
                              row.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyLarge.copyWith(
                                color: AppSemanticColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (row.admin) ...[
                            const SizedBox(width: AppSpacing.space1_5),
                            const AppTag(label: '관리자'),
                          ],
                        ],
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppSemanticColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.space2),
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: t.word,
                              style: TextStyle(
                                color: t.color,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (t.time != null)
                              TextSpan(
                                text: ' ${t.time}',
                                style: const TextStyle(
                                  color: AppSemanticColors.textPrimary,
                                ),
                              ),
                          ],
                        ),
                        textAlign: TextAlign.end,
                        style: AppTypography.bodyMedium.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (t.sub != null)
                        Text(
                          t.sub!,
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall.copyWith(
                            color: t.subError
                                ? AppSemanticColors.statusErrorText
                                : AppSemanticColors.textSecondary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      if (_breakNote != null)
                        Text(
                          _breakNote!,
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppSemanticColors.textTertiary,
                          ),
                        ),
                    ],
                  ),
                ),
                if (onFix != null)
                  Padding(
                    padding: const EdgeInsets.only(left: AppSpacing.space2),
                    child: AttendanceFixChip(onPressed: onFix!),
                  )
                else
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: AppSemanticColors.textDisabled,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// '인정 안 된 시도 · N명 M번' 묶음 카드 한 줄 — "이수아 9번 · 07:58~08:14 · 김순자 어르신 댁에서 182~262m"
class RejectedGroupRow extends StatelessWidget {
  const RejectedGroupRow({super.key, required this.group, this.onAddTime});

  final RejectedGroup group;

  /// '시간 넣기' — 출근 기록이 없는 사람만
  final VoidCallback? onAddTime;

  @override
  Widget build(BuildContext context) {
    final reasonText = [
      if (group.timeText.isNotEmpty) group.timeText,
      group.reason,
    ].join(' · ');
    final reason = Text(
      reasonText,
      textAlign: onAddTime != null ? TextAlign.start : TextAlign.end,
      style: AppTypography.bodySmall.copyWith(
        color: AppSemanticColors.statusErrorText,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final stacked = onAddTime != null;
    return Semantics(
      label: '${group.name} ${group.count}번, $reasonText',
      container: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space4,
            vertical: AppSpacing.space2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Flexible(
                    flex: stacked ? 1 : 0,
                    child: Text(
                      group.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyLarge.copyWith(
                        color: AppSemanticColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.space1_5),
                  AppTag(label: '${group.count}번', tone: AppTagTone.error),
                  if (stacked) ...[
                    const Spacer(),
                    AttendanceFixChip(onPressed: onAddTime!, label: '시간 넣기'),
                  ] else ...[
                    const SizedBox(width: AppSpacing.space2),
                    Expanded(child: reason),
                  ],
                ],
              ),
              if (stacked) reason,
            ],
          ),
        ),
      ),
    );
  }
}
