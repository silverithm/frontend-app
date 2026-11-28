import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// 공지 사진 한 장 — 디스크 캐시를 쓰는 네트워크 이미지.
/// 주소는 로그인이 필요한 내려받기 경로라서 [headers]로 토큰을 싣는다. 캐시 이름은 토큰이 바뀌어도
/// 같도록 [cacheKey]로 따로 준다.
/// 위젯 시험에는 캐시 플러그인이 없어서 [debugBuilder]로 바꿔 끼운다.
class NoticeImage extends StatelessWidget {
  const NoticeImage({
    super.key,
    required this.url,
    this.headers,
    this.cacheKey,
    this.fit = BoxFit.cover,
  });

  final String url;
  final Map<String, String>? headers;
  final String? cacheKey;
  final BoxFit fit;

  static Widget Function(String url)? debugBuilder;

  @override
  Widget build(BuildContext context) {
    final override = debugBuilder;
    if (override != null) return override(url);
    return CachedNetworkImage(
      imageUrl: url,
      httpHeaders: headers,
      cacheKey: cacheKey,
      fit: fit,
      placeholder: (_, __) =>
          const ColoredBox(color: AppSemanticColors.backgroundTertiary),
      errorWidget: (_, __, ___) => const ColoredBox(
        color: AppSemanticColors.backgroundTertiary,
        child: Icon(Icons.broken_image_outlined),
      ),
    );
  }
}
