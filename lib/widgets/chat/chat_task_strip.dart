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
  });

  final ChatTask task;
  final ValueChanged<ChatTaskAction> onAction;

  /// 보는 사람 — 권한에 맞는 단추만 낸다. 없으면 모두
  final ChatTaskViewer? viewer;

  /// 내 말풍선(틸) 위인지 — 글자·바탕 색이 바뀐다
  final bool onBrand;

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
                _StatusPill(spec: spec, onBrand: onBrand),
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
  const _StatusPill({required this.spec, required this.onBrand});

  final ChatTaskStripSpec spec;
  final bool onBrand;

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
    return Semantics(
      label: '업무 상태: ${spec.label}',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppBorderRadius.full),
        ),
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
          ],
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
    final fill = kind == _ButtonKind.primary
        ? (onBrand ? white : teal)
        : null;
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
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space3),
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
