import 'package:flutter/material.dart';

import '../../models/approval_flow.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../common/app_card.dart';

/// 공람으로 받은 문서 — 누가 보냈는지 한 줄. (읽음은 열면 서버가 알아서 기록한다)
class CirculationNotice extends StatelessWidget {
  const CirculationNotice({super.key, required this.fromName});

  final String fromName;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$fromName님이 공람으로 보낸 문서',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.space4),
        decoration: BoxDecoration(
          color: AppSemanticColors.statusInfoBackground,
          borderRadius: BorderRadius.circular(AppBorderRadius.xl),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.mark_email_read_outlined,
              size: 22,
              color: AppSemanticColors.statusInfoIcon,
            ),
            const SizedBox(width: AppSpacing.space2_5),
            Expanded(
              child: Text(
                '$fromName님이 공람으로 보낸 문서예요',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppSemanticColors.statusInfoText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 관련 문서 — 읽기 전용 목록. 열람 권한이 없는 문서는 제목을 가리고 누를 수 없다.
class RelatedLinksCard extends StatelessWidget {
  const RelatedLinksCard({
    super.key,
    required this.links,
    required this.onOpen,
  });

  final List<ApprovalLink> links;
  final void Function(ApprovalLink link) onOpen;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              '관련 문서',
              style: AppTypography.heading6.copyWith(
                color: AppSemanticColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.space2),
          for (final l in links) _row(l),
        ],
      ),
    );
  }

  Widget _row(ApprovalLink l) {
    final title = l.accessible
        ? (l.title.isEmpty ? '제목 없음' : l.title)
        : '볼 수 없는 문서예요';
    final sub = [
      if ((l.docNumberDisplay?.isNotEmpty ?? false) && l.accessible)
        l.docNumberDisplay!,
      if (l.statusText != null && l.accessible) l.statusText!,
    ].join(' · ');
    return InkWell(
      onTap: l.accessible ? () => onOpen(l) : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Icon(
              l.accessible ? Icons.link_rounded : Icons.lock_outline_rounded,
              size: 20,
              color: AppSemanticColors.textTertiary,
            ),
            const SizedBox(width: AppSpacing.space2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(
                      color: l.accessible
                          ? AppSemanticColors.textPrimary
                          : AppSemanticColors.textTertiary,
                    ),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppSemanticColors.textTertiary,
                      ),
                    ),
                ],
              ),
            ),
            if (l.accessible)
              const Icon(
                Icons.chevron_right_rounded,
                color: AppSemanticColors.textTertiary,
              ),
          ],
        ),
      ),
    );
  }
}
