import 'package:flutter/material.dart';

import '../../models/notice.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import 'notice_image.dart';

/// 공지 사진을 크게 본다 — 확대·축소(핀치)와 좌우로 넘기기. 채팅 사진 보기와 같은 검은 바탕.
/// 채팅 보기 화면은 요청 머리말(토큰)을 못 싣는 이미지 캐시를 써서, 로그인이 필요한
/// 공지 첨부 내려받기 경로에는 못 쓴다 — 그래서 같은 동작의 작은 보기 화면을 따로 둔다.
class NoticeImageViewer extends StatefulWidget {
  const NoticeImageViewer({
    super.key,
    required this.images,
    required this.urlOf,
    this.headers,
    this.initialIndex = 0,
  });

  final List<NoticeAttachment> images;
  final String Function(NoticeAttachment) urlOf;
  final Map<String, String>? headers;
  final int initialIndex;

  static Future<void> open(
    BuildContext context, {
    required List<NoticeAttachment> images,
    required String Function(NoticeAttachment) urlOf,
    Map<String, String>? headers,
    int initialIndex = 0,
  }) {
    if (images.isEmpty) return Future.value();
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => NoticeImageViewer(
          images: images,
          urlOf: urlOf,
          headers: headers,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  @override
  State<NoticeImageViewer> createState() => _NoticeImageViewerState();
}

class _NoticeImageViewerState extends State<NoticeImageViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.images.length;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: AppSemanticColors.textInverse,
        elevation: 0,
        title: Text(
          '${_index + 1} / $total',
          style: AppTypography.bodyMedium.copyWith(
            color: AppSemanticColors.textInverse,
          ),
        ),
        leading: IconButton(
          tooltip: '닫기',
          constraints: const BoxConstraints(
            minWidth: AppSpacing.minTouchTarget,
            minHeight: AppSpacing.minTouchTarget,
          ),
          icon: const Icon(Icons.close_rounded, semanticLabel: '닫기'),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: PageView.builder(
        key: const ValueKey('notice-image-pages'),
        controller: _controller,
        itemCount: total,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) {
          final a = widget.images[i];
          return InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: NoticeImage(
                url: widget.urlOf(a),
                headers: widget.headers,
                cacheKey: a.fileUrl,
                fit: BoxFit.contain,
              ),
            ),
          );
        },
      ),
    );
  }
}
