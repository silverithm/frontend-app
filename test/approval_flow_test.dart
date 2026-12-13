import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/approval.dart';
import 'package:frontend_app/models/approval_flow.dart';
import 'package:frontend_app/models/user.dart';
import 'package:frontend_app/providers/auth_provider.dart';
import 'package:frontend_app/providers/notification_provider.dart';
import 'package:frontend_app/screens/approval_delegation_screen.dart';
import 'package:frontend_app/services/api_service.dart';
import 'package:frontend_app/services/fcm_service.dart';
import 'package:frontend_app/utils/approval_delegation_form.dart';
import 'package:frontend_app/widgets/approval/approval_flow_cards.dart';
import 'package:frontend_app/widgets/approval/approval_line_stepper.dart';
import 'package:frontend_app/widgets/approval/official_document_view.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

Map<String, dynamic> _step(
  int order, {
  String role = 'REVIEWER',
  String status = 'PENDING',
  String name = '결재자',
  Map<String, dynamic>? extra,
}) => {
  'id': order,
  'stepOrder': order,
  'approverType': 'MEMBER',
  'approverId': '$order',
  'approverName': name,
  'roleLabel': role,
  'status': status,
  ...?extra,
};

Map<String, dynamic> _request({
  List<Map<String, dynamic>> steps = const [],
  Map<String, dynamic>? extra,
}) => {
  'id': 7,
  'companyId': 1,
  'templateId': 0,
  'title': '비품 구매',
  'requesterId': '12',
  'requesterName': '김민수',
  'status': 'PENDING',
  'createdAt': '2026-12-14T09:00:00',
  'updatedAt': '2026-12-14T09:00:00',
  if (steps.isNotEmpty) 'approvalLine': steps,
  ...?extra,
};

class _Api implements ApiService {
  List<Map<String, dynamic>> delegations = [];
  final revoked = <int>[];

  @override
  Future<Map<String, dynamic>> getApprovalDelegations() async => {
    'delegations': delegations,
  };

  @override
  Future<Map<String, dynamic>> revokeApprovalDelegation({
    required int id,
  }) async {
    revoked.add(id);
    return {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('모델 — 옛 응답과 새 응답', () {
    test('옛 결재선(새 필드 없음)은 지금과 똑같이 읽힌다', () {
      final r = ApprovalRequest.fromJson(
        _request(
          steps: [
            _step(1),
            _step(2, role: 'FINAL'),
          ],
        ),
      );
      expect(r.approvalLine.map((s) => s.roleText), ['검토', '결재']);
      expect(r.approvalLine.first.parallelGroup, isNull);
      expect(r.approvalLine.first.isDelegated, isFalse);
      expect(r.circulatedFromName, isNull);
      expect(r.links, isEmpty);
    });

    test('합의·병렬·대결·공람·관련 문서', () {
      final r = ApprovalRequest.fromJson(
        _request(
          steps: [
            _step(1, role: 'AGREE', extra: {'parallelGroup': 1}),
            _step(
              2,
              role: 'AGREE',
              status: 'APPROVED',
              extra: {
                'parallelGroup': 1,
                'delegatedFromName': '박원장',
                'processedByName': '이과장',
              },
            ),
            _step(3, role: 'FINAL'),
          ],
          extra: {
            'circulatedFromName': '박원장',
            'links': [
              {'id': 3, 'title': '지난 건', 'status': 'APPROVED'},
              {'id': 4, 'accessible': false},
            ],
          },
        ),
      );
      expect(r.approvalLine[0].roleText, '합의');
      expect(r.approvalLine[0].parallelGroup, 1);
      expect(r.approvalLine[1].isDelegated, isTrue);
      expect(r.circulatedFromName, '박원장');
      expect(r.links.length, 2);
      expect(r.links[1].accessible, isFalse);
    });

    test('관련 문서 상태는 한글로', () {
      expect(
        const ApprovalLink(id: 1, title: 't', status: 'APPROVED').statusText,
        '승인됨',
      );
      expect(
        const ApprovalLink(id: 1, title: 't', status: 'WHAT').statusText,
        isNull,
      );
    });

    test('모르는 roleLabel도 깨지지 않는다(검토로)', () {
      final s = ApprovalStepModel.fromJson(_step(1, role: 'SOMETHING_NEW'));
      expect(s.roleText, '검토');
    });

    test('결재선 후보 — 합의·병렬은 그대로 올리고, 없으면 옛 모양 그대로', () {
      final plain = ApproverCandidate.fromJson({
        'approverType': 'MEMBER',
        'approverId': 3,
        'name': 'A',
      });
      expect(plain.toLineEntry(), {'approverType': 'MEMBER', 'approverId': 3});
      final agree = ApproverCandidate.fromJson({
        'approverType': 'MEMBER',
        'approverId': 4,
        'name': 'B',
        'role': 'AGREE',
        'parallelGroup': 2,
      });
      expect(agree.toLineEntry(), {
        'approverType': 'MEMBER',
        'approverId': 4,
        'role': 'AGREE',
        'parallelGroup': 2,
      });
      // 저장된 결재선 → 후보 → 올림, 에서도 유지
      final steps = [
        ApprovalStepModel.fromJson(
          _step(1, role: 'AGREE', extra: {'parallelGroup': 5}),
        ),
      ];
      expect(
        ApproverCandidate.fromSteps(
          steps,
        ).single.toLineEntry()['parallelGroup'],
        5,
      );
    });

    test('양식 기본 결재선(JSON 글자)의 합의·병렬을 읽는다', () {
      final t = ApprovalTemplate.fromJson({
        'id': 1,
        'companyId': 1,
        'name': '양식',
        'templateType': 'form',
        'defaultApprovalLine': jsonEncode([
          {
            'approverType': 'ADMIN',
            'approverId': 1,
            'name': 'x',
            'role': 'AGREE',
            'parallelGroup': 1,
          },
          {
            'approverType': 'ADMIN',
            'approverId': 2,
            'name': 'y',
            'role': 'AGREE',
            'parallelGroup': 1,
          },
        ]),
        'createdAt': '2026-12-14T09:00:00',
        'updatedAt': '2026-12-14T09:00:00',
      });
      final c = t.defaultApprovalLineCandidates;
      expect(c.map((e) => e.parallelGroup), [1, 1]);
      expect(c.every((e) => e.role == 'AGREE'), isTrue);
    });
  });

  test('모든 요청에 X-Carev-Flow: 1 머리글이 붙는다', () async {
    String? seen;
    final client = MockClient((req) async {
      seen = req.headers[flowClientHeaderName];
      return http.Response.bytes(
        utf8.encode(jsonEncode({'delegations': []})),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await http.runWithClient(
      () => ApiService().getApprovalDelegations(),
      () => client,
    );
    expect(seen, '1');
  });

  group('알림 3종', () {
    test('이동 규칙 — 미결재·공람은 결재 상세, 대결은 대결 화면', () {
      expect(
        resolveFCMDestination(approvalReminderType),
        FCMDestination.approval,
      );
      expect(
        resolveFCMDestination(approvalCirculationType),
        FCMDestination.approval,
      );
      expect(
        resolveFCMDestination(approvalDelegationType),
        FCMDestination.approvalDelegation,
      );
      expect(
        entityIdFromFCMData(FCMDestination.approval, {'requestId': '12'}),
        12,
      );
      expect(
        entityIdFromFCMData(FCMDestination.approval, {'approvalId': '13'}),
        13,
      );
      expect(
        entityIdFromFCMData(FCMDestination.approval, {
          'requestId': '',
          'approvalId': '14',
        }),
        14,
      );
      expect(resolveFCMDestination('approval'), FCMDestination.approval);
      // 옛 규칙은 그대로
      expect(resolveFCMDestination('something_new'), FCMDestination.unknown);
    });

    test('알림함 아이콘이 종류마다 다르다', () {
      IconData iconOf(String type) => NotificationItem(
        id: '1',
        type: type,
        title: 't',
        message: 'm',
        createdAt: DateTime(2026, 12, 14),
      ).icon;
      expect(iconOf('approval_reminder'), Icons.schedule_rounded);
      expect(iconOf('approval_delegation'), Icons.swap_horiz_rounded);
      expect(iconOf('approval_circulation'), Icons.mark_email_read_outlined);
      expect(iconOf('approval'), Icons.fact_check_outlined);
    });
  });

  group('대결 입력 규칙', () {
    final d = DateTime(2026, 12, 14);
    test('검사', () {
      String? v({
        bool target = true,
        DateTime? s,
        DateTime? e,
        bool tpl = false,
        bool hasTpl = false,
      }) => validateDelegationInput(
        hasTarget: target,
        start: s,
        end: e,
        templateScope: tpl,
        hasTemplate: hasTpl,
      );
      expect(v(target: false, s: d, e: d), contains('사람'));
      expect(v(), contains('기간'));
      expect(v(s: d, e: d.subtract(const Duration(days: 1))), contains('앞서'));
      expect(v(s: d, e: d.add(const Duration(days: 400))), contains('1년'));
      expect(v(s: d, e: d, tpl: true), contains('양식'));
      expect(v(s: d, e: d.add(const Duration(days: 3))), isNull);
    });

    test('대결 기간은 시간대가 붙어도 폰의 날짜로 읽는다', () {
      final d = ApprovalDelegation.fromJson({
        'id': 1,
        'fromName': 'a',
        'toName': 'b',
        'startAt': '2026-12-13T15:00:00Z',
        'endAt': '2026-12-20T14:59:00Z',
      });
      expect(d.startAt!.isUtc, isFalse);
    });

    test('subType이 있으면 그 값으로 아이콘·이동을 정한다', () {
      final n = NotificationItem.fromJson({
        'id': 1,
        'title': 't',
        'message': 'm',
        'type': 'approval',
        'subType': 'approval_reminder',
        'createdAt': '2026-12-14T09:00:00',
      });
      expect(n.effectiveType, 'approval_reminder');
      expect(n.icon, Icons.schedule_rounded);
      final d = NotificationItem.fromJson({
        'id': 2,
        'title': 't',
        'message': 'm',
        'type': 'general',
        'subType': 'approval_delegation',
        'createdAt': '2026-12-14T09:00:00',
      });
      expect(
        resolveFCMDestination(d.effectiveType),
        FCMDestination.approvalDelegation,
      );
      final old = NotificationItem.fromJson({
        'id': 3,
        'title': 't',
        'message': 'm',
        'type': 'approval',
        'createdAt': '2026-12-14T09:00:00',
      });
      expect(old.effectiveType, 'approval');
    });

    test('서버 키 fromId·toId를 읽는다', () {
      final d = ApprovalDelegation.fromJson({
        'id': 1,
        'fromType': 'ADMIN',
        'fromId': 3,
        'fromName': 'a',
        'toType': 'MEMBER',
        'toId': 9,
        'toName': 'b',
        'scope': 'TEMPLATE',
        'templateId': 5,
        'status': '진행 중',
      });
      expect(d.fromRefId, 3);
      expect(d.toRefId, 9);
      expect(d.scopeText, '양식 위임전결');
      expect(d.withTemplateName('휴가').scopeText, '휴가 위임전결');
    });

    test('내가 맡긴 것인지 — 관리자는 admin_번호로 가린다', () {
      final d = ApprovalDelegation.fromJson({
        'id': 1,
        'fromName': '박원장',
        'fromType': 'ADMIN',
        'fromId': 3,
        'toName': '이과장',
        'scope': 'ALL',
        'status': '진행 중',
      });
      expect(delegationIsMine(d, myKey: 'admin_3', myName: ''), isTrue);
      expect(delegationIsMine(d, myKey: '3', myName: ''), isFalse);
    });
  });

  group('화면', () {
    Future<void> pump(WidgetTester tester, Widget child) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    }

    ApprovalLineStepper stepper(List<Map<String, dynamic>> steps) =>
        ApprovalLineStepper(
          requesterName: '김민수',
          requestedAt: DateTime(2026, 12, 14),
          steps: [for (final s in steps) ApprovalStepModel.fromJson(s)],
        );

    testWidgets('병렬 묶음은 한 칸에 세로로 쌓이고 합의 라벨이 보인다', (tester) async {
      await pump(
        tester,
        stepper([
          _step(1, role: 'AGREE', name: '가나다', extra: {'parallelGroup': 1}),
          _step(2, role: 'AGREE', name: '라마바', extra: {'parallelGroup': 1}),
          _step(3, role: 'FINAL', name: '사아자'),
        ]),
      );
      expect(find.text('합의'), findsNWidgets(2));
      expect(find.text('가나다'), findsOneWidget);
      expect(find.text('라마바'), findsOneWidget);
      // 두 사람이 같은 가로 칸(같은 x)에 쌓인다
      final a = tester.getCenter(find.text('가나다')).dx;
      final b = tester.getCenter(find.text('라마바')).dx;
      expect(a, b);
      expect(tester.getCenter(find.text('사아자')).dx, isNot(a));
      expect(tester.takeException(), isNull);
    });

    testWidgets('대결로 처리되면 처리한 사람 이름과 원 결재자를 보인다', (tester) async {
      await pump(
        tester,
        stepper([
          _step(
            1,
            status: 'APPROVED',
            name: '박원장',
            extra: {'delegatedFromName': '박원장', 'processedByName': '이과장'},
          ),
        ]),
      );
      expect(find.text('이과장'), findsOneWidget);
      expect(find.text('박원장님 대결'), findsOneWidget);
    });

    testWidgets('직권 승인으로 건너뛴 단계는 "직권 승인으로 생략"', (tester) async {
      await pump(
        tester,
        stepper([
          _step(1, status: 'SKIPPED'),
          _step(2, role: 'FINAL', status: 'APPROVED'),
        ]),
      );
      expect(find.text(skippedByForceText), findsOneWidget);
      expect(find.text('건너뜀'), findsNothing);
    });

    testWidgets('공문 결재칸 — 전결 대신 직권 승인으로 생략, 병렬은 한 칸', (tester) async {
      final r = ApprovalRequest.fromJson(
        _request(
          steps: [
            _step(1, role: 'AGREE', name: '가나다', extra: {'parallelGroup': 1}),
            _step(
              2,
              role: 'AGREE',
              name: '라마바',
              status: 'SKIPPED',
              extra: {'parallelGroup': 1},
            ),
            _step(3, role: 'FINAL', name: '사아자'),
          ],
        ),
      );
      await pump(
        tester,
        SingleChildScrollView(
          child: OfficialDocumentView(
            approval: r,
            template: null,
            companyName: '숲속',
          ),
        ),
      );
      expect(find.text('전결'), findsNothing);
      expect(find.text(skippedByForceText), findsOneWidget);
      expect(find.text('합의'), findsOneWidget); // 병렬 묶음 머리 하나
      expect(tester.takeException(), isNull);
    });

    testWidgets('공람 안내·관련 문서(열람 불가는 가림)', (tester) async {
      var opened = 0;
      await pump(
        tester,
        Column(
          children: [
            const CirculationNotice(fromName: '박원장'),
            RelatedLinksCard(
              links: const [
                ApprovalLink(
                  id: 3,
                  title: '지난 건',
                  docNumberDisplay: '제2026-001호',
                ),
                ApprovalLink(id: 4, title: '비밀 제목', accessible: false),
              ],
              onOpen: (_) => opened++,
            ),
          ],
        ),
      );
      expect(find.text('박원장님이 공람으로 보낸 문서예요'), findsOneWidget);
      expect(find.text('비밀 제목'), findsNothing);
      expect(find.text('볼 수 없는 문서예요'), findsOneWidget);
      await tester.tap(find.text('볼 수 없는 문서예요'));
      expect(opened, 0);
      await tester.tap(find.text('지난 건'));
      expect(opened, 1);
    });

    testWidgets('대결 지정 화면 — 맡긴 것·맡은 것 나눠 보이고 철회', (tester) async {
      final api = _Api()
        ..delegations = [
          {
            'id': 1,
            'fromName': '나',
            'fromType': 'MEMBER',
            'fromId': 12,
            'toName': '이과장',
            'scope': 'ALL',
            'status': '진행 중',
            'startAt': '2026-12-14T00:00:00',
            'endAt': '2026-12-20T23:59:00',
          },
          {
            'id': 2,
            'fromName': '박원장',
            'fromType': 'ADMIN',
            'fromId': 3,
            'toName': '나',
            'scope': 'TEMPLATE',
            'templateName': '휴가 신청서',
            'status': '예정',
            'startAt': '2026-12-25T00:00:00',
            'endAt': '2026-12-27T23:59:00',
          },
        ];
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _MeAuth(),
          child: MaterialApp(home: ApprovalDelegationScreen(api: api)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('내가 맡긴 대결'), findsOneWidget);
      expect(find.text('나 → 이과장'), findsOneWidget);
      expect(find.text('박원장 → 나'), findsOneWidget);
      expect(find.text('휴가 신청서 위임전결'), findsOneWidget);
      // 철회는 내가 맡긴 진행 중인 것에만
      expect(find.text('철회'), findsOneWidget);
      await tester.tap(find.text('철회'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('철회하기'));
      await tester.pumpAndSettle();
      expect(api.revoked, [1]);
    });
  });
}

class _MeAuth extends AuthProvider {
  @override
  User? get currentUser => User(
    id: '12',
    email: 'a@b.c',
    name: '나',
    role: 'CAREGIVER',
    createdAt: DateTime(2026, 1, 1),
    username: 'me',
  );
}
