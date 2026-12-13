import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/doc_editor.dart';
import '../seed/seed_button.dart';
import 'carev_doc_view.dart';

/// 문서형 본문을 읽기 전용으로 그린다(웹뷰 `mode=view`).
/// 웹뷰는 스스로 세로 스크롤하지 않고 문서 높이만큼 늘어나며, 넓은 표는 웹뷰 안에서 가로로만 밀린다.
class DocBodyView extends StatelessWidget {
  const DocBodyView({
    super.key,
    required this.html,
    this.orientation = 'portrait',
    this.semanticLabel = '결재 문서 본문',
  });

  final String html;
  final String orientation;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return CarevDocView(
      autoHeight: true,
      semanticLabel: semanticLabel,
      payload: docInitPayload(
        edit: false,
        html: html,
        orientation: orientation,
        protectHeaders: true,
      ),
    );
  }
}

/// 구버전 앱·권한 문제로 서버가 본문을 가렸을 때의 안내 카드.
/// 이 카드가 보이는 문서에서는 승인·반려 단추를 만들지 않는다([ApprovalRequest.isDocBlocked]).
class DocBlockedCard extends StatelessWidget {
  const DocBlockedCard({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: message,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.space4),
        decoration: BoxDecoration(
          color: AppSemanticColors.statusInfoBackground,
          borderRadius: BorderRadius.circular(AppBorderRadius.xl),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.space0_5),
              child: Icon(
                Icons.info_outline,
                size: 22,
                color: AppSemanticColors.statusInfoIcon,
              ),
            ),
            const SizedBox(width: AppSpacing.space2_5),
            Expanded(
              child: Text(
                message,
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

/// 문서형 결재인데 본문이 오지 않았을 때 — 뼈대만 계속 보이지 않게 알리고 다시 불러오게 한다.
class DocLoadFailedCard extends StatelessWidget {
  const DocLoadFailedCard({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '문서 본문을 불러오지 못했어요',
          textAlign: TextAlign.center,
          style: AppTypography.bodyLarge.copyWith(
            color: AppSemanticColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.space3),
        SeedButton(
          label: '다시 불러오기',
          variant: SeedButtonVariant.brandWeak,
          size: SeedButtonSize.large,
          onPressed: onRetry,
        ),
      ],
    );
  }
}
