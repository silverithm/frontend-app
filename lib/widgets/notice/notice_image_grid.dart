import 'package:flutter/material.dart';

import '../../models/notice.dart';
import '../../theme/app_spacing.dart';
import 'notice_image.dart';

/// 공지 상세의 사진 격자 — 정사각 썸네일. 누르면 [onTap]에 몇 번째인지 알려 준다.
/// 칸 수는 [columnsFor]: 한 장은 넓게, 2·4장은 두 칸(4장이 3칸이면 마지막 줄에 한 장만 남는다), 그 밖은 세 칸.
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

  static int columnsFor(int count) {
    if (count <= 1) return 1;
    if (count == 2 || count == 4) return 2;
    return 3;
  }

  @override
  Widget build(BuildContext context) {
    final columns = columnsFor(images.length);
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // 비워 두면 화면 아래 안전 여백(홈 표시줄 34)이 격자 밑에 붙어 '첨부파일' 제목과 크게 벌어진다
      padding: EdgeInsets.zero,
      itemCount: images.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: AppSpacing.space1_5,
        crossAxisSpacing: AppSpacing.space1_5,
        // 한 장일 때 정사각이면 화면 높이를 다 먹는다 — 4:3으로 눕힌다
        childAspectRatio: columns == 1 ? 4 / 3 : 1,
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
