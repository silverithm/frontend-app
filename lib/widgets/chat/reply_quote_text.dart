import 'package:flutter/material.dart';

import '../../utils/korean_keep_all.dart';

/// 답장 원문 줄 수 — 길고 긴 글을 통째로 끌고 오지 않는다(CONTRACT F5).
const kReplyQuoteBubbleMaxLines = 3;
const kReplyQuoteComposerMaxLines = 2;

/// 답장 인용 글 — 말풍선 안(3줄)과 입력창 위 미리보기(2줄)가 같은 모양으로 쓴다.
class ReplyQuoteText extends StatelessWidget {
  const ReplyQuoteText(
    this.text, {
    super.key,
    required this.maxLines,
    this.style,
  });

  final String text;
  final int maxLines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Text(
      keepAll(text),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}
