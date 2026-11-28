import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// 공지 사진 한 장(썸네일) — 디스크 캐시를 쓰는 네트워크 이미지.
/// 위젯 시험에는 캐시 플러그인이 없어서 [debugBuilder]로 바꿔 끼운다.
class NoticeImage extends StatelessWidget {
  const NoticeImage({super.key, required this.url});

  final String url;

  @visibleForTesting
  static Widget Function(String url)? debugBuilder;

  @override
  Widget build(BuildContext context) {
    final override = debugBuilder;
    if (override != null) return override(url);
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (_, __) =>
          const ColoredBox(color: AppSemanticColors.backgroundTertiary),
      errorWidget: (_, __, ___) => const ColoredBox(
        color: AppSemanticColors.backgroundTertiary,
        child: Icon(Icons.broken_image_outlined),
      ),
    );
  }
}
