import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/notice.dart';
import 'package:frontend_app/utils/notice_attachments.dart';
import 'package:frontend_app/widgets/notice/notice_attachment_tray.dart';
import 'package:frontend_app/widgets/notice/notice_image.dart';
import 'package:frontend_app/widgets/notice/notice_image_grid.dart';
import 'package:frontend_app/widgets/notice/notice_image_viewer.dart';

Map<String, dynamic> _a(
  int id,
  String name, {
  String? kind,
  String? mime,
  int size = 1024,
}) => {
  'id': id,
  'fileUrl': 'https://files.carev.kr/n/$id',
  'fileName': name,
  'fileSize': size,
  'mimeType': mime,
  'kind': kind,
};

NoticeAttachment _att(Map<String, dynamic> j) => NoticeAttachment.fromJson(j);

void main() {
  setUp(
    () =>
        NoticeImage.debugBuilder = (_) => const ColoredBox(color: Colors.grey),
  );
  tearDown(() => NoticeImage.debugBuilder = null);

  group('NoticeAttachment JSON', () {
    test('서버 계약 모양을 읽는다', () {
      final a = _att(_a(1, '현장.jpg', kind: 'IMAGE', mime: 'image/jpeg'));
      expect(a.id, 1);
      expect(a.kind, 'IMAGE');
      expect(a.mimeType, 'image/jpeg');
      expect(a.isImage, isTrue);
      expect(a.fileSize, 1024);
    });

    test('kind가 없으면 mimeType → 확장자 순으로 가른다', () {
      expect(_att(_a(2, 'x.bin', mime: 'image/png')).isImage, isTrue);
      expect(_att(_a(3, 'photo.PNG')).isImage, isTrue);
      expect(_att(_a(4, '안내문.pdf')).isImage, isFalse);
    });

    test('kind가 FILE이면 확장자가 사진이어도 파일', () {
      expect(_att(_a(5, 'x.jpg', kind: 'FILE')).isImage, isFalse);
    });

    test('저장 요청 모양 — id 없이 파일 정보만', () {
      final j = _att(_a(1, '현장.jpg', mime: 'image/jpeg')).toRequestJson();
      expect(j.keys.toSet(), {
        'fileUrl',
        'fileName',
        'fileSize',
        'mimeType',
        'kind',
      });
      expect(j['kind'], 'IMAGE');
      expect(_att(_a(2, '안내문.pdf')).toRequestJson()['kind'], 'FILE');
    });

    test('Notice가 attachments를 읽고, 없으면 빈 목록', () {
      final base = {
        'id': 7,
        'companyId': 1,
        'title': 't',
        'content': 'c',
        'authorId': '1',
        'authorName': '원장',
        'priority': 'NORMAL',
        'status': 'PUBLISHED',
        'createdAt': '2026-11-28T09:00:00',
        'updatedAt': '2026-11-28T09:00:00',
      };
      final withFiles = Notice.fromJson({
        ...base,
        'attachments': [
          _a(1, 'a.jpg', kind: 'IMAGE'),
          _a(2, 'b.pdf', kind: 'FILE'),
        ],
      });
      expect(withFiles.attachments.length, 2);
      expect(Notice.fromJson(base).attachments, isEmpty);
    });

    test('splitNoticeAttachments — 사진은 격자, 나머지는 파일 목록', () {
      final all = [
        _att(_a(1, 'a.jpg', kind: 'IMAGE')),
        _att(_a(2, 'b.pdf', kind: 'FILE')),
        _att(_a(3, 'c.png')),
      ];
      final s = splitNoticeAttachments(all);
      expect(s.images.map((a) => a.id), [1, 3]);
      expect(s.files.map((a) => a.id), [2]);
    });
  });

  group('한도·주소', () {
    test('남은 자리', () {
      expect(noticeAttachmentRoom(0), 10);
      expect(noticeAttachmentRoom(7), 3);
      expect(noticeAttachmentRoom(12), 0);
    });

    test('내려받기 주소는 files/download에 path·fileName을 싣는다', () {
      final a = _att({
        'id': 1,
        'fileUrl': 'https://s3.x/notices/a b.png',
        'fileName': '현장 사진.png',
      });
      final url = noticeFileDownloadUrl(
        a,
        baseUrl: 'https://silverithm.site/api',
      );
      final uri = Uri.parse(url);
      expect(uri.path, '/api/v1/files/download');
      expect(uri.queryParameters['path'], 'https://s3.x/notices/a b.png');
      expect(uri.queryParameters['fileName'], '현장 사진.png');
    });
  });

  group('첨부 트레이', () {
    Widget host({
      required List<NoticeAttachment> attachments,
      int uploading = 0,
      VoidCallback? onAdd,
      ValueChanged<NoticeAttachment>? onRemove,
    }) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: NoticeAttachmentTray(
            attachments: attachments,
            uploadingCount: uploading,
            onAddPhotos: onAdd ?? () {},
            onRemove: onRemove ?? (_) {},
          ),
        ),
      ),
    );

    testWidgets('사진 추가 단추와 개수', (tester) async {
      var added = 0;
      await tester.pumpWidget(
        host(
          attachments: [_att(_a(2, '안내문.pdf'))],
          uploading: 2,
          onAdd: () => added++,
        ),
      );
      expect(find.text('3/10'), findsOneWidget);
      expect(find.byKey(const ValueKey('notice-uploading')), findsNWidgets(2));
      await tester.tap(find.text('사진 추가'));
      expect(added, 1);
    });

    testWidgets('파일 줄의 빼기 단추 — 48px 눌림 자리와 이름 라벨', (tester) async {
      final removed = <int>[];
      final file = _att(_a(2, '안내문.pdf'));
      await tester.pumpWidget(
        host(attachments: [file], onRemove: (a) => removed.add(a.id)),
      );
      final remove = find.bySemanticsLabel('안내문.pdf 빼기');
      expect(remove, findsOneWidget);
      expect(tester.getSize(remove).width, greaterThanOrEqualTo(48));
      await tester.tap(remove);
      expect(removed, [2]);
    });

    testWidgets('열 개가 차면 추가 단추가 막힌다', (tester) async {
      var added = 0;
      await tester.pumpWidget(
        host(
          attachments: [for (var i = 0; i < 10; i++) _att(_a(i, 'f$i.pdf'))],
          onAdd: () => added++,
        ),
      );
      expect(find.textContaining('10개까지'), findsOneWidget);
      await tester.tap(find.text('사진 추가'));
      expect(added, 0);
    });
  });

  group('사진 격자', () {
    testWidgets('누르면 몇 번째인지 알려 준다', (tester) async {
      final tapped = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoticeImageGrid(
              images: [
                for (var i = 0; i < 4; i++)
                  _att(_a(i, 'p$i.jpg', kind: 'IMAGE')),
              ],
              onTap: tapped.add,
            ),
          ),
        ),
      );
      // 4장은 두 칸 — 800x600 시험 화면에서 첫 줄(0·1)만 다 보인다
      await tester.tap(find.byKey(const ValueKey('notice-image-1')));
      expect(tapped, [1]);
    });

    test('칸 수 — 한 장 1칸, 2·4장 2칸(마지막 줄에 한 장만 남지 않게), 그 밖 3칸', () {
      expect(
        [for (var n = 1; n <= 7; n++) NoticeImageGrid.columnsFor(n)],
        [1, 2, 3, 2, 3, 3, 3],
      );
    });
  });

  group('사진 보기', () {
    testWidgets('몇 번째인지 보이고 옆으로 넘기면 숫자가 바뀐다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NoticeImageViewer(
            images: [
              for (var i = 0; i < 3; i++) _att(_a(i, 'p$i.jpg', kind: 'IMAGE')),
            ],
            urlOf: (a) => a.fileUrl,
            initialIndex: 1,
          ),
        ),
      );
      expect(find.text('2 / 3'), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('notice-image-pages')),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
    });
  });
}
