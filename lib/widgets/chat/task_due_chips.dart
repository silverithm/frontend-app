import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/chat_task_strip.dart';

/// 업무 기한 칩 줄 — 없음(기본) · 오늘 · 내일 · 이번 주 금 · 날짜…
/// 입력창 '업무로 등록'과 '업무로 만들기' 시트가 같이 쓴다. 고른 날은 [onChanged]로 올린다.
class TaskDueChips extends StatelessWidget {
  const TaskDueChips({
    super.key,
    required this.preset,
    required this.custom,
    required this.onChanged,
    this.now,
  });

  final ChatTaskDuePreset preset;
  final DateTime? custom;
  final void Function(ChatTaskDuePreset preset, DateTime? custom) onChanged;

  /// 시험용 기준 시각
  final DateTime? now;

  Future<void> _pickDate(BuildContext context) async {
    final base = now ?? DateTime.now();
    final today = DateTime(base.year, base.month, base.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: custom ?? today,
      firstDate: today,
      lastDate: DateTime(base.year + 3),
      helpText: '기한',
    );
    if (picked != null) onChanged(ChatTaskDuePreset.custom, picked);
  }

  @override
  Widget build(BuildContext context) {
    final base = now ?? DateTime.now();
    return Wrap(
      spacing: AppSpacing.space1_5,
      runSpacing: AppSpacing.space1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final p in chatTaskDuePresets(base))
          _DueChip(
            label:
                p == ChatTaskDuePreset.custom && custom != null && preset == p
                ? '${custom!.month}/${custom!.day}'
                : p.label,
            selected: p == preset,
            onTap: () {
              if (p == ChatTaskDuePreset.custom) {
                _pickDate(context);
              } else {
                onChanged(p, null);
              }
            },
          ),
      ],
    );
  }
}

class _DueChip extends StatelessWidget {
  const _DueChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const teal = AppSemanticColors.interactivePrimaryDefault;
    final radius = BorderRadius.circular(AppBorderRadius.full);
    return Semantics(
      button: true,
      selected: selected,
      label: '기한 $label',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space3,
              ),
              decoration: BoxDecoration(
                color: selected ? AppSemanticColors.brandWeak : null,
                borderRadius: radius,
                border: Border.all(
                  color: selected ? teal : AppSemanticColors.borderDefault,
                ),
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: AppTypography.labelMedium.copyWith(
                    color: selected ? teal : AppSemanticColors.textSecondary,
                    fontWeight: selected
                        ? AppTypography.fontWeightSemibold
                        : AppTypography.fontWeightMedium,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
