import 'package:flutter/material.dart';

import '../../models/chat_task.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/chat_task_strip.dart';

/// 말풍선 안쪽 아래의 조용한 업무 푸터 — 팀을 부른 글에서 업무로 올린 것에만 붙는다.
///
/// 머리카락 선 하나 아래 한 줄: 왼쪽 [상태 알약], 오른쪽 [작은 단추들]. 회색 상자도 왼쪽 막대도 없다.
/// 단추가 안 들어가면 오른쪽 정렬로 다음 줄에 내려간다. 눌림은 [onAction]이 어떤 단추인지 알려준다.
class ChatTaskStrip extends StatelessWidget {
  const ChatTaskStrip({
    super.key,
    required this.task,
    required this.onAction,
    this.viewer,
    this.onBrand = false,
    this.onOpenWork,
    this.today,
  });

  final ChatTask task;
  final ValueChanged<ChatTaskAction> onAction;

  /// 보는 사람 — 권한에 맞는 단추만 낸다. 없으면 모두
  final ChatTaskViewer? viewer;

  /// 내 말풍선(틸) 위인지 — 글자·바탕 색이 바뀐다
  final bool onBrand;

  /// 알약을 누르면 짝이 된 업무진행도 업무를 연다 — 없으면 알약은 눌리지 않는다
  final VoidCallback? onOpenWork;

  /// 기한 칩의 '오늘' 기준(시험용) — 기본은 지금
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final spec = chatTaskStripSpec(task, viewer: viewer);
    if (spec.hidden) return const SizedBox.shrink();

    final divider = onBrand
        ? AppSemanticColors.textInverse.withValues(alpha: 0.22)
        : AppSemanticColors.borderHairline;

    return Semantics(
      container: true,
      label: '업무',
      child: Padding(
        key: const ValueKey('chat-task-strip'),
        padding: const EdgeInsets.only(top: AppSpacing.space2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(height: 1, color: divider),
            const SizedBox(height: AppSpacing.space2),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runAlignment: WrapAlignment.end,
              spacing: AppSpacing.space2,
              runSpacing: AppSpacing.space1,
              children: [
                Wrap(
                  spacing: AppSpacing.space1,
                  runSpacing: AppSpacing.space1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Flexible(
                      child: _StatusPill(
                        spec: spec,
                        onBrand: onBrand,
                        onTap: task.workTaskId != null ? onOpenWork : null,
                      ),
                    ),
                    if (chatTaskDueChip(task, today ?? DateTime.now())
                        case final due?) ...[
                      _DueChip(
                        text: due.text,
                        overdue: due.overdue,
                        onBrand: onBrand,
                      ),
                    ],
                  ],
                ),
                if (spec.actions.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, action) in spec.actions.indexed) ...[
                        if (i > 0) const SizedBox(width: AppSpacing.space1),
                        _FooterButton(
                          key: ValueKey('task-action:${action.name}'),
                          label: action.label,
                          kind: _kindOf(action, i),
                          onBrand: onBrand,
                          onTap: () => onAction(action),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 첫 단추(내가 할게요·완료)는 채움, 전달은 윤곽, 되돌리기·업무 아님은 글자만
  static _ButtonKind _kindOf(ChatTaskAction action, int index) {
    switch (action) {
      case ChatTaskAction.take:
      case ChatTaskAction.complete:
        return _ButtonKind.primary;
      case ChatTaskAction.assign:
        return _ButtonKind.secondary;
      case ChatTaskAction.reopen:
      case ChatTaskAction.dismiss:
        return _ButtonKind.quiet;
    }
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.spec, required this.onBrand, this.onTap});

  final ChatTaskStripSpec spec;
  final bool onBrand;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, IconData icon) = onBrand
        ? (
            AppSemanticColors.textInverse.withValues(alpha: 0.18),
            AppSemanticColors.textInverse,
            _icon(spec.pill),
          )
        : switch (spec.pill) {
            ChatTaskPill.waiting => (
              AppSemanticColors.backgroundTertiary,
              AppSemanticColors.textSecondary,
              _icon(spec.pill),
            ),
            ChatTaskPill.assigned => (
              AppSemanticColors.brandWeak,
              AppSemanticColors.interactivePrimaryDefault,
              _icon(spec.pill),
            ),
            ChatTaskPill.done => (
              AppSemanticColors.statusSuccessBackground,
              AppSemanticColors.statusSuccessText,
              _icon(spec.pill),
            ),
          };
    final radius = BorderRadius.circular(AppBorderRadius.full);
    return Semantics(
      label: '업무 상태: ${spec.label}',
      hint: onTap != null ? '눌러서 업무진행도 열기' : null,
      button: onTap != null,
      excludeSemantics: true,
      child: Material(
        color: bg,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 24),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: AppSpacing.space1),
                Flexible(
                  child: Text(
                    spec.label,
                    style: AppTypography.labelMedium.copyWith(
                      color: fg,
                      fontWeight: AppTypography.fontWeightSemibold,
                    ),
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 14, color: fg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static IconData _icon(ChatTaskPill pill) => switch (pill) {
    ChatTaskPill.waiting => Icons.assignment_outlined,
    ChatTaskPill.assigned => Icons.person_outline_rounded,
    ChatTaskPill.done => Icons.check_circle_rounded,
  };
}

/// 기한 칩 — "~11/30"(보통) · "기한 지남"(빨강)
class _DueChip extends StatelessWidget {
  const _DueChip({
    required this.text,
    required this.overdue,
    required this.onBrand,
  });

  final String text;
  final bool overdue;
  final bool onBrand;

  @override
  Widget build(BuildContext context) {
    final Color fg = onBrand
        ? AppSemanticColors.textInverse
        : (overdue
              ? AppSemanticColors.statusErrorText
              : AppSemanticColors.textSecondary);
    final Color? bg = overdue && !onBrand
        ? AppSemanticColors.statusErrorBackground
        : null;
    return Semantics(
      label: overdue ? '기한 지남' : '기한 ${text.substring(1)}',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppBorderRadius.full),
          border: bg == null
              ? Border.all(color: fg.withValues(alpha: onBrand ? 0.5 : 0.4))
              : null,
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            text,
            style: AppTypography.labelMedium.copyWith(
              color: fg,
              fontWeight: AppTypography.fontWeightSemibold,
            ),
          ),
        ),
      ),
    );
  }
}

enum _ButtonKind { primary, secondary, quiet }

class _FooterButton extends StatelessWidget {
  const _FooterButton({
    super.key,
    required this.label,
    required this.kind,
    required this.onBrand,
    required this.onTap,
  });

  final String label;
  final _ButtonKind kind;
  final bool onBrand;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const teal = AppSemanticColors.interactivePrimaryDefault;
    const white = AppSemanticColors.textInverse;
    final accent = onBrand ? white : teal;
    final fill = kind == _ButtonKind.primary ? (onBrand ? white : teal) : null;
    final textColor = switch (kind) {
      _ButtonKind.primary => onBrand ? teal : white,
      _ButtonKind.secondary => accent,
      _ButtonKind.quiet =>
        onBrand
            ? white.withValues(alpha: 0.85)
            : AppSemanticColors.textSecondary,
    };
    final radius = BorderRadius.circular(AppBorderRadius.full);

    // 눌림 영역은 세로 44 가까이 — 눈에 보이는 단추는 32
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space3,
              ),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: radius,
                border: kind == _ButtonKind.secondary
                    ? Border.all(color: accent, width: 1)
                    : null,
              ),
              child: Text(
                label,
                style: AppTypography.labelMedium.copyWith(
                  color: textColor,
                  fontWeight: AppTypography.fontWeightSemibold,
                  decoration: kind == _ButtonKind.quiet
                      ? TextDecoration.underline
                      : null,
                  decorationColor: textColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
