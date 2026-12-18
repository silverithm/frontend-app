import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_lines.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../common/app_pressable.dart';

/// 카드·구역 머리 — B안(2026-11-12, 시안 .card-h).
///
/// 제목 16/w700 틸 + (숫자 알약) + 부제 12 회색, 오른쪽에 틸 글자 링크("전체보기 ›"), 그 아래 틸 구분선.
/// 제목 색과 선은 2026-12-18 숲속 원장 요청 — 어디부터 어떤 칸인지 바로 보이게. 머리띠(면)는 두지 않는다.
/// 링크는 높이 48 터치.
class SeedSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 제목 옆 옅은 틸 숫자 알약(예: 처리할 결재 0). null이면 그리지 않는다.
  final int? count;

  /// 제목 앞 작은 아이콘(휴무 신청 상태 등)
  final Widget? leading;

  /// 제목 옆에 붙는 배지(승인·반려 등)
  final Widget? badge;

  /// 제목 아래 틸 선. 바로 밑에 이미 선이 있으면 끈다.
  final bool divider;

  const SeedSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.count,
    this.leading,
    this.badge,
    this.divider = true,
  });

  @override
  Widget build(BuildContext context) {
    if (!divider) return _row(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _row(context),
        const SizedBox(height: AppSpacing.space2_5),
        const AppTitleRule(),
      ],
    );
  }

  Widget _row(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leading != null) ...[
          // 제목 글줄 높이(22)에 맞춰 가운데
          SizedBox(height: 22, child: Center(child: leading)),
          const SizedBox(width: AppSpacing.space2),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.space2,
                runSpacing: AppSpacing.space1,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: AppTypography.heading6.copyWith(
                        color: AppSemanticColors.sectionTitle,
                      ),
                    ),
                  ),
                  if (count != null) SeedCountPill(count: count!),
                  if (badge != null) badge!,
                ],
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.space0_5),
                Text(
                  subtitle!,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppSemanticColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          // 시안: 높이 40 링크를 위·오른쪽으로 살짝 끌어올려 제목 줄과 맞춘다. 터치는 48.
          Transform.translate(
            offset: const Offset(AppSpacing.space2, -AppSpacing.space2),
            child: AppPressable(
              onTap: onAction,
              pressedScale: 0.97,
              semanticLabel: '$title $actionLabel',
              focusBorderRadius: BorderRadius.circular(AppBorderRadius.xl),
              child: Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.space2_5,
                  right: AppSpacing.space1_5,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel!,
                      style: AppTypography.titleSmall.copyWith(
                        color: AppSemanticColors.textLink,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: AppSemanticColors.textLink,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 옅은 틸 숫자 알약(시안 .count) — 제목 옆 건수.
class SeedCountPill extends StatelessWidget {
  const SeedCountPill({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 26, minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space2),
      decoration: BoxDecoration(
        color: AppSemanticColors.brandWeak,
        borderRadius: BorderRadius.circular(AppBorderRadius.full),
      ),
      // `alignment:`로 두면 Wrap 안에서 줄 폭을 다 차지한다 — 내용 크기만큼만 잡는다
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          '$count',
          style: AppTypography.titleSmall.copyWith(
            color: AppSemanticColors.brandWeakForeground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
