import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/providers/auth_provider.dart';
import 'package:frontend_app/providers/notice_provider.dart';
import 'package:frontend_app/screens/admin_notice_form_screen.dart';
import 'package:frontend_app/widgets/notice/notice_image.dart';
import 'package:provider/provider.dart';

XFile _photo(String name, {int bytes = 100}) =>
    XFile.fromData(Uint8List(bytes), path: '/cache/$name');

/// 올리는 동안 도는 스피너 때문에 pumpAndSettle은 못 쓴다 — 몇 번 더 흘려 준다
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 캐시 플러그인이 없는 시험에서는 단색 칸으로 대신한다
  setUp(
    () =>
        NoticeImage.debugBuilder = (_) => const ColoredBox(color: Colors.grey),
  );
  tearDown(() => NoticeImage.debugBuilder = null);

  Future<void> open(
    WidgetTester tester, {
    required Future<List<XFile>> Function(int) pick,
    required Future<Map<String, dynamic>> Function(XFile) upload,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => NoticeProvider()),
        ],
        child: MaterialApp(
          home: AdminNoticeFormScreen(pickPhotos: pick, uploadPhoto: upload),
        ),
      ),
    );
  }

  Map<String, dynamic> uploaded(XFile f) => {
    'fileUrl': 'https://files.carev.kr/n/${f.name}',
    'fileName': f.name,
    'fileSize': 100,
    'mimeType': 'image/jpeg',
    'kind': 'IMAGE',
  };

  testWidgets('사진 추가 — 고른 만큼 올리고 개수가 오른다, 빼면 줄어든다', (tester) async {
    int? askedLimit;
    await open(
      tester,
      pick: (limit) async {
        askedLimit = limit;
        return [_photo('a.jpg'), _photo('b.jpg')];
      },
      upload: (f) async => uploaded(f),
    );
    expect(find.text('0/10'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('notice-add-photo')));
    await tester.tap(find.byKey(const ValueKey('notice-add-photo')));
    await tester.pump();
    await _settle(tester);
    expect(askedLimit, 10);
    final handle = tester.ensureSemantics();
    await tester.pump();
    expect(find.text('2/10'), findsOneWidget);
    expect(find.bySemanticsLabel('a.jpg 빼기'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('a.jpg 빼기'));
    await tester.pump();
    expect(find.text('1/10'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('올리기 실패한 장만 알려 준다', (tester) async {
    await open(
      tester,
      pick: (_) async => [_photo('ok.jpg'), _photo('bad.jpg')],
      upload: (f) async {
        if (f.name == 'bad.jpg') throw Exception('boom');
        return uploaded(f);
      },
    );
    await tester.ensureVisible(find.byKey(const ValueKey('notice-add-photo')));
    await tester.tap(find.byKey(const ValueKey('notice-add-photo')));
    await tester.pump();
    await _settle(tester);
    expect(find.text('1/10'), findsOneWidget);
    expect(find.textContaining('사진 1장을 올리지 못했어요'), findsOneWidget);
  });
}
