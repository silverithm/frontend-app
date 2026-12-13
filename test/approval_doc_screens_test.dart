import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/approval.dart';
import 'package:frontend_app/providers/approval_provider.dart';
import 'package:frontend_app/providers/auth_provider.dart';
import 'package:frontend_app/screens/approval_detail_screen.dart';
import 'package:frontend_app/screens/approval_doc_compose_screen.dart';
import 'package:frontend_app/services/api_service.dart';
import 'package:frontend_app/utils/doc_draft_backup.dart';
import 'package:frontend_app/widgets/approval/carev_doc_view.dart';
import 'package:frontend_app/widgets/approval/doc_body_view.dart';
import 'package:frontend_app/widgets/approval/official_document_view.dart';
import 'package:frontend_app/widgets/seed/seed_button.dart';
import 'package:provider/provider.dart';

class _Mem implements DocBackupStorage {
  final map = <String, String>{};
  @override
  String? read(String key) => map[key];
  @override
  Future<void> write(String key, String value) async => map[key] = value;
  @override
  Future<void> delete(String key) async => map.remove(key);
  @override
  Iterable<String> keys() => map.keys;
}

/// 결재 API 가짜 — 부른 내용을 기록하고, 정해 둔 응답·오류를 돌려준다
class _FakeApi implements ApiService {
  final calls = <String>[];
  final bodies = <Map<String, dynamic>>[];
  int rev = 0;
  Object? updateFailure;
  Map<String, dynamic> detail = {};

  @override
  Future<Map<String, dynamic>> createApprovalRequest({
    required String companyId,
    required String requesterId,
    required String requesterName,
    required int templateId,
    required String title,
    String? attachmentUrl,
    String? attachmentFileName,
    int? attachmentFileSize,
    Map<String, dynamic>? formData,
    List<Map<String, dynamic>>? approvalLine,
    bool draft = false,
  }) async {
    calls.add(draft ? 'create-draft' : 'create-submit');
    bodies.add({'title': title, 'formData': formData, 'line': approvalLine});
    rev = 1;
    return {
      'approval': {'id': 77, 'docRev': rev},
    };
  }

  @override
  Future<Map<String, dynamic>> updateApprovalDraft({
    required int approvalId,
    required int templateId,
    required String title,
    String? attachmentUrl,
    String? attachmentFileName,
    int? attachmentFileSize,
    Map<String, dynamic>? formData,
    List<Map<String, dynamic>>? approvalLine,
    int? expectedDocRev,
  }) async {
    calls.add('update');
    bodies.add({'formData': formData, 'expectedDocRev': expectedDocRev});
    final f = updateFailure;
    if (f != null) throw f;
    rev++;
    return {
      'approval': {'id': approvalId, 'docRev': rev},
    };
  }

  @override
  Future<Map<String, dynamic>> submitApprovalDraft({
    required int approvalId,
    required int templateId,
    required String title,
    String? attachmentUrl,
    String? attachmentFileName,
    int? attachmentFileSize,
    Map<String, dynamic>? formData,
    List<Map<String, dynamic>>? approvalLine,
    int? expectedDocRev,
  }) async {
    calls.add('submit');
    bodies.add({'formData': formData, 'expectedDocRev': expectedDocRev});
    return {};
  }

  @override
  Future<Map<String, dynamic>> getApprovalRequestDetail({
    required int approvalId,
  }) async {
    calls.add('detail');
    return detail;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ApprovalTemplate _docTemplate() => ApprovalTemplate.fromJson({
  'id': 3,
  'companyId': 1,
  'name': '업무 보고서',
  'templateType': 'doc',
  'formSchema': {
    'kind': 'doc',
    'v': 1,
    'docHtml': '<table><tr><th>제목</th><td></td></tr></table>',
    'orientation': 'portrait',
    'protectHeaders': true,
  },
  'createdAt': '2026-12-14T09:00:00',
  'updatedAt': '2026-12-14T09:00:00',
});

/// 시험용 편집기 — 받은 payload를 글자로 보이고, 화면이 시키는 일을 기록한다
CarevDocView? _view;
String? _liveHtml; // 편집기가 지금 쥔 글(화면이 저장 직전에 읽어 간다)
final _setFields = <String, String>{};

/// 사용자가 편집기에 글을 쓴 것처럼
void _edit(String html) {
  _liveHtml = html;
  _view!.onChange!(html, true);
}

Widget _fakeEditor(BuildContext context, CarevDocView view) {
  _view = view;
  _liveHtml ??= view.payload['html'] as String?;
  view.controller?.attach(
    getHtml: () async => _liveHtml,
    setField: (k, v) => _setFields[k] = v,
  );
  return Container(
    key: const ValueKey('fake-editor'),
    alignment: Alignment.center,
    child: Text('편집기[${view.payload['mode']}] ${view.payload['html']}'),
  );
}

void main() {
  setUp(() {
    _view = null;
    _liveHtml = null;
    _setFields.clear();
    CarevDocView.debugBuilder = _fakeEditor;
  });
  tearDown(() => CarevDocView.debugBuilder = null);

  Future<void> pumpCompose(
    WidgetTester tester, {
    required _FakeApi api,
    required DocBackupStore backups,
    ApprovalRequest? draft,
    Duration autosave = const Duration(seconds: 1),
    double scale = 1.0,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
          ChangeNotifierProvider<ApprovalProvider>(
            create: (_) => ApprovalProvider(apiService: api),
          ),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: ApprovalDocComposeScreen(
            template: _docTemplate(),
            draft: draft,
            api: api,
            backups: backups,
            companyId: '1',
            userId: '12',
            requesterName: '김민수',
            autosaveDelay: autosave,
            backupDelay: const Duration(milliseconds: 200),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // 이어쓸지 묻는 창이 떠 있는 동안은 불러오는 표시가 계속 돌아 settle이 끝나지 않는다
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
  }

  Future<void> typeTitle(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(EditableText).first, text);
    await tester.pump();
  }

  group('작성 화면', () {
    testWidgets('양식 사본이 편집기에 채워진다', (tester) async {
      await pumpCompose(
        tester,
        api: _FakeApi(),
        backups: DocBackupStore(_Mem()),
      );
      expect(find.byKey(const ValueKey('fake-editor')), findsOneWidget);
      expect(_view!.payload['mode'], 'edit');
      expect(_view!.payload['html'], contains('<th>제목</th>'));
      expect(_view!.payload['protectHeaders'], isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('처음 편집하면 임시저장 문서를 만들고, 다음부터는 expectedDocRev로 이어 쓴다', (
      tester,
    ) async {
      final api = _FakeApi();
      await pumpCompose(tester, api: api, backups: DocBackupStore(_Mem()));
      _edit('<p>첫 글</p>');
      await tester.pump(const Duration(seconds: 2));
      expect(api.calls, ['create-draft']);
      expect(jsonDecode(jsonEncode(api.bodies.last['formData'])), {
        '__v': 1,
        '__doc': '<p>첫 글</p>',
      });
      _edit('<p>둘째 글</p>');
      await tester.pump(const Duration(seconds: 2));
      expect(api.calls, ['create-draft', 'update']);
      expect(api.bodies.last['expectedDocRev'], 1);
    });

    testWidgets('편집이 없으면 자동 저장하지 않는다', (tester) async {
      final api = _FakeApi();
      await pumpCompose(tester, api: api, backups: DocBackupStore(_Mem()));
      await tester.pump(const Duration(seconds: 40));
      expect(api.calls, isEmpty);
    });

    testWidgets('409 충돌 — 안내 창, 자동 저장 멈춤, 다른 곳 글 불러오기', (tester) async {
      final api = _FakeApi();
      await pumpCompose(tester, api: api, backups: DocBackupStore(_Mem()));
      _edit('<p>내 글</p>');
      await tester.pump(const Duration(seconds: 2)); // create
      api.updateFailure = ApiException(
        '다른 곳에서 먼저 고쳤어요',
        409,
        code: 'DOC_CONFLICT',
        extra: {'serverRev': 5},
      );
      _edit('<p>내 글 2</p>');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('다른 곳에서 먼저 고쳤어요'), findsWidgets);
      expect(find.text('내 글 복사해 두기'), findsOneWidget);
      expect(find.text('다른 곳 글 불러오기'), findsWidgets);

      // 내 글 복사해 두기 → 자동 저장은 멈춘 채 안내줄이 남는다
      await tester.tap(find.text('내 글 복사해 두기'));
      await tester.pumpAndSettle();
      final callsAtConflict = api.calls.length;
      _edit('<p>내 글 3</p>');
      await tester.pump(const Duration(seconds: 5));
      expect(api.calls.length, callsAtConflict);

      // 다른 곳 글 불러오기
      api.detail = {
        'approval': {
          'id': 77,
          'docRev': 5,
          'templateId': 3,
          'title': 't',
          'formData': {'__v': 1, '__doc': '<p>다른 곳 글</p>'},
          'createdAt': '2026-12-14T09:00:00',
          'updatedAt': '2026-12-14T09:00:00',
        },
      };
      await tester.tap(find.text('다른 곳 글 불러오기'));
      await tester.pumpAndSettle();
      expect(_view!.payload['html'], '<p>다른 곳 글</p>');
      expect(find.textContaining('자동 저장을 멈췄어요'), findsNothing);
      // 이제 5번 기준으로 이어 쓴다
      api.updateFailure = null;
      _edit('<p>이어서</p>');
      await tester.pump(const Duration(seconds: 2));
      expect(api.bodies.last['expectedDocRev'], 5);
    });

    testWidgets('제출 전 양식 그대로면 확인을 먼저 묻는다 — 더 쓰기를 고르면 올리지 않는다', (tester) async {
      final api = _FakeApi();
      await pumpCompose(tester, api: api, backups: DocBackupStore(_Mem()));
      await typeTitle(tester, '보고');
      await tester.tap(find.widgetWithText(SeedButton, '결재 요청'));
      // 확인 창이 떠 있는 동안 단추의 불러오는 표시가 돌아 settle이 끝나지 않는다
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('아직 아무것도 쓰지 않으셨어요'), findsOneWidget);
      await tester.tap(find.text('더 쓰기'));
      await tester.pumpAndSettle();
      expect(api.calls, isEmpty);
    });

    testWidgets('제출 전 확인에서 그대로 올리기를 고르면 올라간다', (tester) async {
      final api = _FakeApi();
      await pumpCompose(tester, api: api, backups: DocBackupStore(_Mem()));
      await typeTitle(tester, '보고');
      await tester.tap(find.widgetWithText(SeedButton, '결재 요청'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('그대로 올리기'));
      await tester.pumpAndSettle();
      expect(api.calls, ['create-submit']);
    });

    testWidgets('내용을 쓰고 제출하면 확인 없이 올라가고, 폰 백업은 지워진다', (tester) async {
      final api = _FakeApi();
      final mem = _Mem();
      await pumpCompose(tester, api: api, backups: DocBackupStore(mem));
      await typeTitle(tester, '보고');
      _edit('<p>썼어요</p>');
      await tester.pump(const Duration(milliseconds: 400)); // 백업 디바운스
      expect(mem.map.keys.any((k) => k.startsWith('carev-doc:1:12:')), isTrue);
      await tester.tap(find.widgetWithText(SeedButton, '결재 요청'));
      await tester.pumpAndSettle();
      expect(find.text('아직 아무것도 쓰지 않으셨어요'), findsNothing);
      expect(api.calls.last, 'create-submit');
      expect(mem.map.keys.where((k) => k.startsWith('carev-doc:')), isEmpty);
    });

    testWidgets('필수 칸이 비었다는 서버 400 — 해요체 안내 창', (tester) async {
      final api = _FakeApi();
      await pumpCompose(tester, api: api, backups: DocBackupStore(_Mem()));
      await typeTitle(tester, '보고');
      _edit('<p>썼어요</p>');
      // 상신이 실패하도록 — 새 기안 상신은 createApprovalRequest
      final failing = _FailingSubmitApi();
      await pumpCompose(tester, api: failing, backups: DocBackupStore(_Mem()));
      await typeTitle(tester, '보고');
      _edit('<p>썼어요</p>');
      await tester.tap(find.widgetWithText(SeedButton, '결재 요청'));
      await tester.pumpAndSettle();
      expect(find.text('빈 칸이 있어요'), findsOneWidget);
      expect(find.text('‘담당자’를 입력해 주세요'), findsOneWidget);
    });

    testWidgets('저장 안 된 글이 폰에 있으면 이어쓸지 묻고, 이어쓰기를 고르면 그 글로 시작', (tester) async {
      final mem = _Mem();
      final backups = DocBackupStore(mem);
      await backups.save(
        'carev-doc:1:12:t3',
        html: '<p>쓰던 글</p>',
        title: '쓰던 제목',
      );
      await pumpCompose(
        tester,
        api: _FakeApi(),
        backups: backups,
        settle: false,
      );
      expect(find.text('저장 안 된 글이 있어요'), findsOneWidget);
      await tester.tap(find.text('이어쓰기'));
      await tester.pumpAndSettle();
      expect(_view!.payload['html'], '<p>쓰던 글</p>');
      expect(find.text('쓰던 제목'), findsOneWidget);
    });

    testWidgets('버리기를 고르면 양식으로 시작하고 백업은 지워진다', (tester) async {
      final mem = _Mem();
      final backups = DocBackupStore(mem);
      await backups.save('carev-doc:1:12:t3', html: '<p>쓰던 글</p>');
      await pumpCompose(
        tester,
        api: _FakeApi(),
        backups: backups,
        settle: false,
      );
      await tester.tap(find.text('버리기'));
      await tester.pumpAndSettle();
      expect(_view!.payload['html'], contains('<th>제목</th>'));
      expect(mem.map, isEmpty);
    });

    testWidgets('제목만 고쳐도 자동 저장되고, 달력은 겹쳐 뜨지 않는다', (tester) async {
      final api = _FakeApi();
      await pumpCompose(tester, api: api, backups: DocBackupStore(_Mem()));
      await typeTitle(tester, '제목만');
      await tester.pump(const Duration(seconds: 2));
      expect(api.calls, ['create-draft']);
      _view!.onPickDate!('a', '2026-12-14');
      _view!.onPickDate!('a', '2026-12-14');
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });

    testWidgets('충돌 뒤 다른 곳 글을 불러오면 폰 백업도 정리된다', (tester) async {
      final mem = _Mem();
      final api = _FakeApi();
      await pumpCompose(tester, api: api, backups: DocBackupStore(mem));
      _edit('<p>내 글</p>');
      await tester.pump(const Duration(seconds: 2));
      api.updateFailure = ApiException(
        '다른 곳에서 먼저 고쳤어요',
        409,
        code: 'DOC_CONFLICT',
        extra: {'serverRev': 5},
      );
      api.detail = {
        'approval': {
          'id': 77,
          'docRev': 5,
          'templateId': 3,
          'title': '남의 제목',
          'formData': {'__v': 1, '__doc': '<p>다른 곳 글</p>'},
          'createdAt': '2026-12-14T09:00:00',
          'updatedAt': '2026-12-14T09:00:00',
        },
      };
      _edit('<p>내 글 2</p>');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('다른 곳 글 불러오기').last);
      await tester.pumpAndSettle();
      expect(mem.map.keys.where((k) => k.startsWith('carev-doc:')), isEmpty);
      expect(find.text('남의 제목'), findsOneWidget);
    });

    testWidgets('뒤로가기 — 디바운스 전 마지막 입력까지 편집기에서 받아 확인하고, 연타해도 창은 하나', (
      tester,
    ) async {
      final api = _FakeApi();
      await pumpCompose(tester, api: api, backups: DocBackupStore(_Mem()));
      _edit('<p>처음</p>');
      await tester.pump(const Duration(seconds: 2)); // 저장됨
      _liveHtml = '<p>방금 친 글</p>'; // change가 오기 전에 뒤로가기
      await WidgetsBinding.instance.handlePopRoute();
      await WidgetsBinding.instance.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('저장하지 않은 글이 있어요'), findsOneWidget);
    });

    testWidgets('날짜 칸 — 범위 밖 날짜(1990-01-01)가 와도 달력이 죽지 않는다', (tester) async {
      await pumpCompose(
        tester,
        api: _FakeApi(),
        backups: DocBackupStore(_Mem()),
      );
      _view!.onPickDate!('birth', '1990-01-01');
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('이어쓸지 묻는 창을 그냥 닫으면 폰 백업은 남는다', (tester) async {
      final mem = _Mem();
      final backups = DocBackupStore(mem);
      await backups.save('carev-doc:1:12:t3', html: '<p>쓰던 글</p>');
      await pumpCompose(
        tester,
        api: _FakeApi(),
        backups: backups,
        settle: false,
      );
      await tester.tapAt(const Offset(2, 2)); // 창 바깥
      await tester.pump(const Duration(milliseconds: 600));
      expect(mem.map, isNotEmpty);
    });

    testWidgets('키보드가 올라와도 제목 칸은 그대로 있다', (tester) async {
      await pumpCompose(
        tester,
        api: _FakeApi(),
        backups: DocBackupStore(_Mem()),
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      expect(find.byType(EditableText), findsOneWidget);
    });

    testWidgets('이어쓴 임시저장은 손대지 않고 올려도 빈 문서 경고가 뜨지 않는다', (tester) async {
      final api = _FakeApi()
        ..detail = {
          'approval': {
            'id': 9,
            'docRev': 3,
            'templateId': 3,
            'title': '제목',
            'status': 'DRAFT',
            'formData': {'__v': 1, '__doc': '<p>다 쓴 글</p>'},
            'createdAt': '2026-12-14T09:00:00',
            'updatedAt': '2026-12-14T09:00:00',
          },
        };
      final listDraft = ApprovalRequest.fromJson({
        'id': 9,
        'templateId': 3,
        'title': '제목',
        'status': 'DRAFT',
        'docRev': 3,
        'createdAt': '2026-12-14T09:00:00',
        'updatedAt': '2026-12-14T09:00:00',
      });
      await pumpCompose(
        tester,
        api: api,
        backups: DocBackupStore(_Mem()),
        draft: listDraft,
      );
      await tester.tap(find.widgetWithText(SeedButton, '상신하기'));
      await tester.pumpAndSettle();
      expect(find.text('아직 아무것도 쓰지 않으셨어요'), findsNothing);
      expect(api.calls.last, 'submit');
    });

    testWidgets('날짜 칸 — pickDate가 오면 달력을 띄우고 고른 날짜를 편집기에 돌려준다', (tester) async {
      await pumpCompose(
        tester,
        api: _FakeApi(),
        backups: DocBackupStore(_Mem()),
      );
      _view!.onPickDate!('start', '2026-12-14');
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('확인'));
      await tester.pumpAndSettle();
      expect(_setFields['start'], '2026-12-14');
    });

    testWidgets('이어쓰기 — 목록에서 온 임시저장은 본문이 없어 상세를 다시 받는다', (tester) async {
      final api = _FakeApi()
        ..detail = {
          'approval': {
            'id': 9,
            'docRev': 3,
            'templateId': 3,
            'title': '이어쓰기 제목',
            'status': 'DRAFT',
            'formData': {'__v': 1, '__doc': '<p>서버 글</p>'},
            'createdAt': '2026-12-14T09:00:00',
            'updatedAt': '2026-12-14T09:00:00',
          },
        };
      final listDraft = ApprovalRequest.fromJson({
        'id': 9,
        'templateId': 3,
        'title': '이어쓰기 제목',
        'status': 'DRAFT',
        'docRev': 3,
        'createdAt': '2026-12-14T09:00:00',
        'updatedAt': '2026-12-14T09:00:00',
      });
      await pumpCompose(
        tester,
        api: api,
        backups: DocBackupStore(_Mem()),
        draft: listDraft,
      );
      expect(api.calls, ['detail']);
      expect(_view!.payload['html'], '<p>서버 글</p>');
      _edit('<p>서버 글 + 내 글</p>');
      await tester.pump(const Duration(seconds: 2));
      expect(api.calls.last, 'update');
      expect(api.bodies.last['expectedDocRev'], 3);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('글자 $scale배에서 넘치지 않는다', (tester) async {
        await pumpCompose(
          tester,
          api: _FakeApi(),
          backups: DocBackupStore(_Mem()),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('문서형 본문을 못 받았을 때 안내와 다시 불러오기 단추', (tester) async {
    var retried = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DocLoadFailedCard(onRetry: () => retried++)),
      ),
    );
    expect(find.text('문서 본문을 불러오지 못했어요'), findsOneWidget);
    await tester.tap(find.text('다시 불러오기'));
    expect(retried, 1);
  });

  test('목록 카드 승인에서 DOC_* 오류는 해요체 안내로 남는다', () async {
    final provider = ApprovalProvider(apiService: _ApproveFailApi());
    final ok = await provider.approveApprovalRequest(
      approvalId: 1,
      companyId: '1',
      processedBy: '2',
      processedByName: '김원장',
    );
    expect(ok, isFalse);
    expect(provider.errorMessage, '이 문서는 새 버전 앱이나 웹에서 볼 수 있어요');
  });

  group('상세 — 문서형', () {
    Future<void> pumpDetail(
      WidgetTester tester,
      ApprovalRequest a, {
      double scale = 1.0,
    }) async {
      tester.view.physicalSize = const Size(960, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
            ChangeNotifierProvider<ApprovalProvider>(
              create: (_) => _DetailProvider(a),
            ),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: ApprovalDetailScreen(approval: a),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    ApprovalRequest doc({Map<String, dynamic>? extra}) =>
        ApprovalRequest.fromJson({
          'id': 5,
          'templateId': 0,
          'title': '업무 보고',
          'requesterId': '7',
          'requesterName': '조은비',
          'status': 'PENDING',
          'createdAt': '2026-12-14T09:00:00',
          ...?extra,
        });

    for (final scale in [1.0, 1.3]) {
      testWidgets('본문이 있으면 읽기 전용 웹뷰(보기)로 그린다 — 공문 틀은 안 쓴다 (글자 $scale배)', (
        tester,
      ) async {
        await pumpDetail(
          tester,
          doc(
            extra: {
              'formData': {'__v': 1, '__doc': '<p>보고 내용</p>'},
            },
          ),
          scale: scale,
        );
        expect(find.byType(DocBodyView), findsOneWidget);
        expect(find.byType(OfficialDocumentView), findsNothing);
        expect(_view!.payload['mode'], 'view');
        expect(_view!.payload['readOnly'], isTrue);
        expect(_view!.autoHeight, isTrue);
        expect(find.textContaining('보고 내용'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('서버가 가린 문서 — 안내 카드만 있고 본문·승인 단추는 없다', (tester) async {
      await pumpDetail(
        tester,
        doc(
          extra: {
            'formData': {'__blocked': true},
            'docBlockedMessage': '이 문서는 새 버전 앱이나 웹에서 볼 수 있어요',
          },
        ),
      );
      expect(find.byType(DocBlockedCard), findsOneWidget);
      expect(find.text('이 문서는 새 버전 앱이나 웹에서 볼 수 있어요'), findsOneWidget);
      expect(find.byType(DocBodyView), findsNothing);
      expect(find.byType(OfficialDocumentView), findsNothing);
      expect(find.widgetWithText(SeedButton, '승인'), findsNothing);
      expect(find.widgetWithText(SeedButton, '직권 승인'), findsNothing);
      expect(find.widgetWithText(SeedButton, '반려'), findsNothing);
    });
  });
}

class _FailingSubmitApi extends _FakeApi {
  @override
  Future<Map<String, dynamic>> createApprovalRequest({
    required String companyId,
    required String requesterId,
    required String requesterName,
    required int templateId,
    required String title,
    String? attachmentUrl,
    String? attachmentFileName,
    int? attachmentFileSize,
    Map<String, dynamic>? formData,
    List<Map<String, dynamic>>? approvalLine,
    bool draft = false,
  }) async {
    throw ApiException('‘담당자’를 입력해 주세요', 400, code: 'DOC_REQUIRED');
  }
}

class _DetailProvider extends ApprovalProvider {
  _DetailProvider(this.a);
  final ApprovalRequest a;

  @override
  Future<ApprovalRequest?> loadApprovalDetail({
    required int approvalId,
  }) async => a;
}

class _ApproveFailApi extends _FakeApi {
  @override
  Future<Map<String, dynamic>> approveApprovalRequest({
    required int approvalId,
    required String processedBy,
    required String processedByName,
    String? signatureBase64,
    String? comment,
    bool force = false,
  }) async {
    throw ApiException('x', 403, code: 'DOC_CLIENT_TOO_OLD');
  }
}
