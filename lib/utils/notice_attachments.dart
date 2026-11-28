import '../models/notice.dart';

/// 공지 첨부 한도(CONTRACT F6) — 한 공지에 10개, 파일당 20MB.
const kNoticeAttachmentMax = 10;
const kNoticeAttachmentMaxBytes = 20 * 1024 * 1024;

/// 사진과 그 밖 파일을 가른다. 사진은 격자로, 파일은 목록으로 보인다.
({List<NoticeAttachment> images, List<NoticeAttachment> files})
splitNoticeAttachments(List<NoticeAttachment> all) {
  return (
    images: [
      for (final a in all)
        if (a.isImage) a,
    ],
    files: [
      for (final a in all)
        if (!a.isImage) a,
    ],
  );
}

/// 앞으로 더 붙일 수 있는 개수
int noticeAttachmentRoom(int current) =>
    (kNoticeAttachmentMax - current).clamp(0, kNoticeAttachmentMax);

/// 파일 주소 — 절대 주소는 그대로, 서버 안 경로("/…")면 서버 주소를 앞에 붙인다.
String resolveNoticeFileUrl(String url, {required String baseUrl}) {
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  final origin = Uri.parse(baseUrl).origin;
  return url.startsWith('/') ? '$origin$url' : '$origin/$url';
}
