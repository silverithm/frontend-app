import 'package:flutter/material.dart';

import '../../models/notice.dart';
import '../../theme/app_spacing.dart';
import 'notice_image.dart';

/// 공지 상세의 사진 격자 — 세 칸, 정사각 썸네일. 누르면 [onTap]에 몇 번째인지 알려 준다.
class NoticeImageGrid extends StatelessWidget {
  const NoticeImageGrid({
    super.key,
    required this.images,
    required this.onTap,
    this.urlOf,
    this.headers,
  });

  final List<NoticeAttachment> images;
  final ValueChanged<int> onTap;

  /// 주소를 바꿔 쓸 때(서버 안 경로 → 전체 주소)
  final String Function(NoticeAttachment)? urlOf;

  /// 내려받기 경로에 싣는 로그인 머리말
  final Map<String, String>? headers;

  static const int columns = 3;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: images.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: AppSpacing.space1_5,
        crossAxisSpacing: AppSpacing.space1_5,
      ),
      itemBuilder: (context, i) {
        final a = images[i];
        return Semantics(
          button: true,
          label: '사진 ${i + 1}/${images.length} 크게 보기',
          excludeSemantics: true,
          child: GestureDetector(
            key: ValueKey('notice-image-$i'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap(i),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppBorderRadius.lg),
              child: NoticeImage(
                url: urlOf == null ? a.fileUrl : urlOf!(a),
                headers: headers,
                cacheKey: a.fileUrl,
              ),
            ),
          ),
        );
      },
    );
  }
}
