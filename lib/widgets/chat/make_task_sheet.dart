import 'package:flutter/material.dart';

import '../../models/chat_message.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/chat_task_compose.dart';
import '../../utils/chat_task_strip.dart';
import '../common/app_sheet_frame.dart';
import '../seed/seed_button.dart';
import 'task_due_chips.dart';

/// 길게 누르기 '업무로 만들기' — 글 미리보기(2줄)·기한 칩·공개 범위 안내·[업무로 만들기].
/// 만들면 고른 기한(없으면 null)을 [MakeTaskChoice]로, 닫으면 null을 돌려준다.
class MakeTaskChoice {
  const MakeTaskChoice(this.dueDate);
  final DateTime? dueDate;
}

Future<MakeTaskChoice?> showMakeTaskSheet(
  BuildContext context, {
  required ChatMessage message,
}) {
  return showAppSheet<MakeTaskChoice>(
    context,
    builder: (_) => MakeTaskSheet(preview: message.displayContent),
  );
}

class MakeTaskSheet extends StatefulWidget {
  const MakeTaskSheet({super.key, required this.preview, this.now});

  final String preview;
  final DateTime? now;

  @override
  State<MakeTaskSheet> createState() => _MakeTaskSheetState();
}

class _MakeTaskSheetState extends State<MakeTaskSheet> {
  ChatTaskDuePreset _preset = ChatTaskDuePreset.none;
  DateTime? _custom;

  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    return AppSheetFrame(
      title: '업무로 만들기',
      message: '이 글을 업무진행도에 올려 팀원 누구나 맡을 수 있게 해요.',
      actions: AppSheetActions(
        cancel: SeedButton(
          label: '취소',
          size: SeedButtonSize.large,
          variant: SeedButtonVariant.neutralWeak,
          onPressed: () => Navigator.of(context).pop(),
        ),
        confirm: SeedButton(
          label: '업무로 만들기',
          size: SeedButtonSize.large,
          onPressed: () => Navigator.of(context).pop(
            MakeTaskChoice(resolveChatTaskDue(_preset, now, custom: _custom)),
          ),
        ),
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.space3),
          decoration: BoxDecoration(
            color: AppSemanticColors.fillDefault,
            borderRadius: BorderRadius.circular(AppBorderRadius.control),
          ),
          child: Text(
            widget.preview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodyMedium.copyWith(
              color: AppSemanticColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.space4),
        Text(
          '기한',
          style: AppTypography.labelLarge.copyWith(
            color: AppSemanticColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.space1),
        TaskDueChips(
          preset: _preset,
          custom: _custom,
          now: now,
          onChanged: (p, c) => setState(() {
            _preset = p;
            _custom = c;
          }),
        ),
        const SizedBox(height: AppSpacing.space3),
        Row(
          children: [
            const Icon(
              Icons.visibility_outlined,
              size: 16,
              color: AppSemanticColors.textTertiary,
            ),
            const SizedBox(width: AppSpacing.space1_5),
            Expanded(
              child: Text(
                '업무진행도에 올라가 $kAsTaskPrivacy',
                style: AppTypography.bodySmall.copyWith(
                  color: AppSemanticColors.textTertiary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
