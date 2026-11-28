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

/// 공지 첨부를 내려받는 주소 — 서버가 파일 접근을 검사하는 `/v1/files/download`를 거친다
/// (올린 직후 1시간은 올린 사람만, 공지에 연결되면 같은 기관 누구나). 요청에는 로그인 토큰이 필요하다.
String noticeFileDownloadUrl(NoticeAttachment a, {required String baseUrl}) {
  final query = Uri(
    queryParameters: {'path': a.fileUrl, 'fileName': a.fileName},
  ).query;
  return '$baseUrl/v1/files/download?$query';
}
