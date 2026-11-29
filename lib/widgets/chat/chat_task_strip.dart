import 'package:flutter/material.dart';

import '../../models/chat_task.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/chat_task_strip.dart';

/// 말풍선 아래 업무 띠 — 팀을 부른 글에만 붙는다. 말풍선 폭 안에서 작게.
///
/// 열림: "요양팀 업무" [내가 할게요] [전달] · 담당: "담당 김OO" [완료] [전달] ·
/// 끝: "완료 · 김OO · 14:20" [되돌리기]. 누르면 [onAction]이 어떤 단추인지 알려준다.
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
    final fg = onBrand
        ? AppSemanticColors.textInverse
        : AppSemanticColors.textPrimary;
    final bg = onBrand
        ? AppSemanticColors.textInverse.withValues(alpha: 0.16)
        : AppSemanticColors.fillDefault;
    final accent = onBrand
        ? AppSemanticColors.textInverse
        : AppSemanticColors.interactivePrimaryDefault;

    return Container(
      key: const ValueKey('chat-task-strip'),
      margin: const EdgeInsets.only(top: AppSpacing.space2),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space2,
        vertical: AppSpacing.space1,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppBorderRadius.lg),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.space1,
        runSpacing: 0,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.space1),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  spec.done
                      ? Icons.check_circle_rounded
                      : Icons.assignment_outlined,
                  size: 16,
                  color: accent,
                  semanticLabel: spec.done ? '완료된 업무' : '업무',
                ),
                const SizedBox(width: AppSpacing.space1),
                Text(
                  spec.label,
                  style: AppTypography.labelStrong.copyWith(color: fg),
                ),
              ],
            ),
          ),
          for (final action in spec.actions)
            _StripButton(
              key: ValueKey('task-action:${action.name}'),
              label: action.label,
              color: accent,
              // 되돌리기는 글자 단추(작게), 나머지는 눌림 영역이 뚜렷한 단추
              quiet: action == ChatTaskAction.reopen ||
                  action == ChatTaskAction.dismiss,
              onTap: () => onAction(action),
            ),
        ],
      ),
    );
  }
}

class _StripButton extends StatelessWidget {
  const _StripButton({
    super.key,
    required this.label,
    required this.color,
    required this.quiet,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool quiet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppBorderRadius.base),
        child: ConstrainedBox(
          // 말풍선 안이라 높이를 줄이되 눌림 영역은 세로 48 가까이 확보
          constraints: const BoxConstraints(minHeight: 40, minWidth: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space2),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: AppTypography.labelStrong.copyWith(
                  color: color,
                  fontWeight: quiet
                      ? AppTypography.fontWeightSemibold
                      : AppTypography.fontWeightBold,
                  decoration: quiet ? TextDecoration.underline : null,
                  decorationColor: color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
