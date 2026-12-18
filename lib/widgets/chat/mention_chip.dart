import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/chat_mention.dart';

/// @호출 칩의 색 — 안1(B): 글자 700, 모서리 4, 좌우 3, 옅은 바탕(CONTRACT F4).
/// 남의 말풍선과 내(틸) 말풍선에서 색이 다르다.
class MentionChipColors {
  const MentionChipColors({required this.foreground, required this.background});

  final Color foreground;
  final Color background;

  /// 어르신 태그 — 진한 갈색 글자 + 꽉 찬 호박 면(대비 6.6:1). 2026-12-18 숲속 원장 "태그 시 조금 더 찐하게".
  /// 그 전(#B45309 글자 위 14% 면)은 본문 속에서 묻혔다. 웹 `.carev-mention[data-kind="elder"]`와 같은 값.
  static const amber = Color(0xFF92400E);
  static const amberWash = Color(0xFFFDE68A);

  /// 내(틸) 말풍선 위 어르신 태그 글자 — 한 단계 더 진하게
  static const amberOnBrand = Color(0xFF78350F);

  static MentionChipColors of(MentionStyleKind kind, {required bool onBrand}) {
    if (onBrand && kind == MentionStyleKind.elder) {
      // 어르신 태그만은 내 말풍선에서도 호박 면 그대로 — 바로 보이게
      return const MentionChipColors(
        foreground: amberOnBrand,
        background: amberWash,
      );
    }
    if (onBrand) {
      // 내 말풍선(틸) 위 — 흰 글자·흰 22% 바탕
      return MentionChipColors(
        foreground: AppSemanticColors.textInverse,
        background: AppSemanticColors.textInverse.withValues(alpha: 0.22),
      );
    }
    switch (kind) {
      case MentionStyleKind.me:
        return const MentionChipColors(
          foreground: AppSemanticColors.textInverse,
          background: AppSemanticColors.interactivePrimaryDefault,
        );
      case MentionStyleKind.elder:
        return const MentionChipColors(
          foreground: amber,
          background: amberWash,
        );
      case MentionStyleKind.team:
      case MentionStyleKind.member:
        return MentionChipColors(
          foreground: AppSemanticColors.interactivePrimaryDefault,
          background: AppSemanticColors.interactivePrimaryDefault.withValues(
            alpha: 0.12,
          ),
        );
    }
  }
}

/// 본문 속 칩 한 개. [WidgetSpan]으로 줄 안에 얹는다 — 둥근 모서리·좌우 여백은 글자 꾸밈만으로는 안 된다.
InlineSpan mentionChipSpan({
  required String text,
  required MentionStyleKind kind,
  required bool onBrand,
}) {
  final colors = MentionChipColors.of(kind, onBrand: onBrand);
  final style = AppTypography.bodyMedium.copyWith(
    color: colors.foreground,
    fontWeight: AppTypography.fontWeightBold,
  );
  return WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: Container(
      key: ValueKey('mention-chip:$text'),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(AppBorderRadius.base),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (kind == MentionStyleKind.team) ...[
            Icon(Icons.groups_rounded, size: 14, color: colors.foreground),
            const SizedBox(width: 2),
          ],
          Text(text, style: style),
        ],
      ),
    ),
  );
}
