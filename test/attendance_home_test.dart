import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/attendance.dart';
import 'package:frontend_app/providers/attendance_provider.dart';
import 'package:frontend_app/services/api_service.dart';
import 'package:frontend_app/services/attendance_location.dart';
import 'package:frontend_app/utils/attendance_home.dart';
import 'package:frontend_app/widgets/attendance/attendance_card_variant.dart';
import 'package:frontend_app/widgets/attendance/attendance_home_card.dart';
import 'package:provider/provider.dart';

import 'support/attendance_fakes.dart';

Map<String, dynamic> _me({
  bool home = true,
  bool admin = false,
  Map<String, dynamic>? today,
}) => {
  'today': today ?? {'date': '2026-12-07'},
  'records': [],
  'ways': {'qr': true, 'home': home, 'homeRadiusM': 150, 'homeRegister': home},
  'admin': admin,
};

Widget _app(
  Widget card, {
  required FakeAttendanceApi api,
  required FakeLocationReader loc,
}) {
  return ChangeNotifierProvider(
    create: (_) => AttendanceProvider(apiService: api, locationReader: loc),
    child: MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: card)),
    ),
  );
}

Future<AttendanceProvider> _load(
  WidgetTester tester,
  Widget card,
  FakeAttendanceApi api,
  FakeLocationReader loc,
) async {
  await tester.pumpWidget(_app(card, api: api, loc: loc));
  final p = tester
      .element(find.byType(AttendanceHomeCard))
      .read<AttendanceProvider>();
  await p.loadToday(now: DateTime(2026, 12, 7));
  await tester.pump();
  return p;
}

void main() {
  group('모델 — 옛 서버·빠진 값에도 죽지 않는다', () {
    test('/me ways·admin·장소', () {
      final me = MyAttendance.fromJson({
        'today': {
          'date': '2026-12-07',
          'checkInTime': '08:12:30',
          'checkInMethod': 'HOME',
          'checkInPlace': '김순자 어르신 댁',
          'checkInElderName': '김순자',
        },
        'records': [
          {'date': '2026-12-04', 'checkInTime': '08:50', 'checkInMethod': 'QR'},
        ],
        'ways': {
          'qr': true,
          'home': true,
          'homeRadiusM': 150,
          'homeRegister': true,
        },
        'admin': true,
      });
      expect(me.ways.home, isTrue);
      expect(me.ways.homeRadiusM, 150);
      expect(me.ways.homeRegister, isTrue);
      expect(me.admin, isTrue);
      expect(me.today!.checkInTime, '08:12');
      expect(me.today!.homePlaceLine, '어르신 댁 · 김순자');
      expect(me.records.single.homePlaceLine, isNull);
    });

    test('ways·admin이 없으면 QR만 · 관리자 아님', () {
      final me = MyAttendance.fromJson({'today': null, 'records': null});
      expect(me.ways.qr, isTrue);
      expect(me.ways.home, isFalse);
      expect(me.ways.homeRegister, isFalse);
      expect(me.admin, isFalse);
    });

    test('homeRegister는 home이 꺼져 있으면 false', () {
      final w = AttendanceWays.fromJson({'home': false, 'homeRegister': true});
      expect(w.homeRegister, isFalse);
    });

    test('이름 칸이 있으면 문자열을 자르지 않고 그 이름으로', () {
      expect(homePlaceLabel('HOME', '김 어르신 댁 별관', '김순자'), '어르신 댁 · 김순자');
    });

    test('HOME인데 장소가 없으면 "어르신 댁"만', () {
      expect(homePlaceLabel('HOME', null), '어르신 댁');
      expect(homePlaceLabel('QR', '김순자 어르신 댁'), isNull);
      expect(homePlaceLabel('HOME', '박말순'), '어르신 댁 · 박말순');
    });

    test('HomeCheckResult — 모든 코드와 모르는 코드', () {
      final r = HomeCheckResult.fromJson({
        'result': 'OUT_OF_RANGE',
        'distanceM': 320.4,
        'radiusM': '150',
        'elderlyId': 12,
        'elderName': '김순자',
        'canRegister': true,
      });
      expect(r.code, HomeCheckCode.outOfRange);
      expect(r.distanceM, 320);
      expect(r.radiusM, 150);
      expect(r.canRegister, isTrue);
      for (final (raw, code) in [
        ('CHECK_IN', HomeCheckCode.checkIn),
        ('NEED_CONFIRM_CHECK_OUT', HomeCheckCode.needConfirmCheckOut),
        ('CHECK_OUT', HomeCheckCode.checkOut),
        ('LOW_ACCURACY', HomeCheckCode.lowAccuracy),
        ('NO_HOMES', HomeCheckCode.noHomes),
        ('NOT_ALLOWED', HomeCheckCode.notAllowed),
        ('SOMETHING_NEW', HomeCheckCode.unknown),
        (null, HomeCheckCode.unknown),
      ]) {
        expect(HomeCheckResult.fromJson({'result': raw}).code, code);
      }
      expect(HomeCheckResult.fromJson({}).canRegister, isFalse);
    });

    test('daily 줄 — 관리자·송영 담당·장소, 옛 서버는 빈 값', () {
      final d = AttendanceDaily.fromJson({
        'date': '2026-12-07',
        'rows': [
          {
            'memberId': null,
            'personId': 'admin_3',
            'name': '김도형',
            'admin': true,
            'transportStaff': false,
            'checkInTime': '08:30',
            'checkInMethod': 'QR',
          },
          {
            'memberId': '12',
            'name': '이영희',
            'transportStaff': true,
            'checkInTime': '08:12',
            'checkInMethod': 'HOME',
            'checkInPlace': '김순자 어르신 댁',
          },
          {'memberId': '3', 'name': '박지훈'},
        ],
        'rejected': [
          {
            'memberName': '이영희',
            'time': '08:05',
            'result': 'OUT_OF_RANGE',
            'distanceM': 320,
            'method': 'HOME',
            'place': '김순자 어르신 댁',
            'elderName': '김순자',
          },
          {'memberName': '박지훈', 'time': '08:50', 'result': 'OUT_OF_RANGE'},
        ],
      });
      expect(d.rows[0].admin, isTrue);
      expect(d.rows[0].personId, 'admin_3');
      expect(d.rows[0].homePlaceLine, isNull);
      expect(d.rows[1].transportStaff, isTrue);
      expect(d.rows[1].homePlaceLine, '어르신 댁 · 김순자');
      expect(d.rows[2].admin, isFalse);
      expect(d.rejected[0].isHome, isTrue);
      expect(d.rejected[0].place, '김순자 어르신 댁');
      expect(d.rejected[1].isHome, isFalse);
    });

    test('위치 없는 어르신 목록 — 깨진 줄은 건너뛴다', () {
      final list = UnregisteredElder.listFrom([
        {'elderlyId': 31, 'name': '박말순'},
        {'name': 'id 없음'},
        'junk',
      ]);
      expect(list.single.name, '박말순');
      expect(UnregisteredElder.listFrom(null), isEmpty);
    });
  });

  group('문구', () {
    test('출근·퇴근', () {
      final v = homeCheckResultView(
        const HomeCheckResult(
          code: HomeCheckCode.checkIn,
          time: '08:12',
          distanceM: 40,
          place: '김순자 어르신 댁',
        ),
      );
      expect(v.title, '출근했어요');
      expect(v.message, '김순자 어르신 댁 앞 (40m)');
      expect(v.detail, '오전 8:12');
      expect(
        homeCheckResultView(
          const HomeCheckResult(
            code: HomeCheckCode.checkOut,
            time: '18:01',
            elderName: '김순자',
          ),
        ).title,
        '퇴근했어요',
      );
    });

    test('퇴근 확인 — 단추 글자', () {
      final v = homeCheckResultView(
        const HomeCheckResult(
          code: HomeCheckCode.needConfirmCheckOut,
          checkInTime: '08:12',
        ),
      );
      expect(v.title, '지금 퇴근으로 찍을까요?');
      expect(v.primaryLabel, '퇴근하기');
      expect(v.cancelLabel, '취소');
      expect(v.askCheckOut, isTrue);
    });

    test('멂 — 이름·거리·반경, canRegister면 등록 단추', () {
      final v = homeCheckResultView(
        const HomeCheckResult(
          code: HomeCheckCode.outOfRange,
          distanceM: 320,
          radiusM: 150,
          elderName: '김순자',
          canRegister: true,
        ),
      );
      expect(v.title, '어르신 댁에서 멀어요');
      expect(v.message, '가장 가까운 김순자 어르신 댁까지 320m예요. 댁 150m 안에서 다시 눌러 주세요.');
      expect(v.extraLabel, '여기를 어르신 댁으로 등록');
      expect(
        homeCheckResultView(
          const HomeCheckResult(code: HomeCheckCode.outOfRange),
        ).extraLabel,
        isNull,
      );
    });

    test('부정확·등록된 댁 없음·송영 담당 아님·모르는 코드', () {
      expect(
        homeCheckResultView(
          const HomeCheckResult(code: HomeCheckCode.lowAccuracy),
        ).message,
        '건물 밖에서 잠시 기다렸다가 다시 눌러 주세요.',
      );
      final no = homeCheckResultView(
        const HomeCheckResult(code: HomeCheckCode.noHomes, canRegister: true),
      );
      expect(no.title, '위치가 등록된 어르신 댁이 없어요');
      expect(no.extraLabel, isNotNull);
      expect(
        homeCheckResultView(
          const HomeCheckResult(code: HomeCheckCode.notAllowed),
        ).title,
        '송영 담당만 쓸 수 있어요',
      );
      final u = homeCheckResultView(
        const HomeCheckResult(code: HomeCheckCode.unknown),
      );
      expect(u.title, isNotEmpty);
      expect(u.message, isNotEmpty);
    });
  });

  group('프로바이더', () {
    AttendanceProvider make(FakeAttendanceApi api, FakeLocationReader loc) =>
        AttendanceProvider(apiService: api, locationReader: loc);

    test('loadToday가 ways·admin을 받는다', () async {
      final api = FakeAttendanceApi()..meResponse = _me(admin: true);
      final p = make(api, FakeLocationReader(okFix()));
      await p.loadToday(now: DateTime(2026, 12, 7));
      expect(p.ways.home, isTrue);
      expect(p.isAdminAccount, isTrue);
    });

    test('출근 — 위치→서버→오늘 상태가 HOME으로', () async {
      final api = FakeAttendanceApi()
        ..homeResponses = [
          {
            'result': 'CHECK_IN',
            'time': '08:12',
            'checkInTime': '08:12',
            'place': '김순자 어르신 댁',
          },
        ];
      final loc = FakeLocationReader(okFix());
      final p = make(api, loc);
      final o = await p.submitHomeCheck() as HomeCheckResponded;
      expect(o.result.code, HomeCheckCode.checkIn);
      expect(api.homeCalls.single['mode'], 'AUTO');
      expect(api.homeCalls.single['accuracyM'], 12);
      expect(p.todayState, TodayAttendanceState.working);
      expect(p.today!.checkInMethod, 'HOME');
      expect(p.today!.homePlaceLine, '어르신 댁 · 김순자');
      expect(p.submitting, isFalse);
    });

    test('멂·퇴근 확인은 오늘 상태를 건드리지 않고, CHECK_OUT 모드로 다시 보낸다', () async {
      final api = FakeAttendanceApi()
        ..homeResponses = [
          {'result': 'OUT_OF_RANGE', 'distanceM': 320},
          {
            'result': 'CHECK_OUT',
            'time': '18:01',
            'checkInTime': '08:12',
            'place': '김순자 어르신 댁',
          },
        ];
      final p = make(api, FakeLocationReader(okFix()));
      await p.submitHomeCheck();
      expect(p.todayState, TodayAttendanceState.before);
      await p.submitHomeCheck(mode: QrCheckMode.checkOut);
      expect(api.homeCalls.last['mode'], 'CHECK_OUT');
      expect(p.todayState, TodayAttendanceState.done);
      expect(p.today!.checkOutMethod, 'HOME');
    });

    test('위치를 못 얻으면 서버를 부르지 않는다', () async {
      final api = FakeAttendanceApi();
      final p = make(
        api,
        FakeLocationReader(
          const LocationReadResult.failed(LocationFailure.denied),
        ),
      );
      final o = await p.submitHomeCheck();
      expect(o, isA<HomeCheckLocationFailed>());
      expect(api.homeCalls, isEmpty);
    });

    test('연결 실패는 문구로', () async {
      final api = FakeAttendanceApi()..failWith = Exception('boom');
      final p = make(api, FakeLocationReader(okFix()));
      expect(await p.submitHomeCheck(), isA<HomeCheckNetworkFailed>());
      expect(p.submitting, isFalse);
    });

    test('댁 등록 — 성공 · 서버 거절 문구 그대로 · 위치 실패', () async {
      final api = FakeAttendanceApi();
      final p = make(api, FakeLocationReader(okFix()));
      expect(await p.registerHere(31), isA<HomeRegistered>());
      expect(api.registerCalls.single['elderlyId'], 31);

      api.registerFailWith = ApiException(
        '이미 위치가 있어요. 바꾸려면 관리자에게 말씀해 주세요',
        409,
      );
      final o = await p.registerHere(31) as HomeRegisterFailed;
      expect(o.message, contains('이미 위치가 있어요'));

      final p2 = make(
        api,
        FakeLocationReader(
          const LocationReadResult.failed(LocationFailure.serviceOff),
        ),
      );
      expect(await p2.registerHere(31), isA<HomeRegisterLocationFailed>());
    });

    test('위치 없는 어르신 불러오기', () async {
      final api = FakeAttendanceApi()
        ..unregistered = [
          {'elderlyId': 31, 'name': '박말순'},
        ];
      final p = make(api, FakeLocationReader(okFix()));
      final list = await p.loadUnregisteredHomes();
      expect(list.single.name, '박말순');
    });

    test('직원 현황 — 받으면 counts, 실패하면 null', () async {
      final api = FakeAttendanceApi()
        ..dailyResponse = {
          'counts': {'total': 15, 'checkedIn': 12, 'notYet': 3},
        };
      final p = make(api, FakeLocationReader(okFix()));
      await p.loadStaffCounts(now: DateTime(2026, 12, 7));
      expect(p.staffCounts!.checkedIn, 12);
      expect(p.staffCounts!.notYet, 3);
      api.failWith = Exception('x');
      await p.loadStaffCounts(now: DateTime(2026, 12, 7));
      expect(p.staffCounts, isNull);
    });
  });

  group('홈 칸', () {
    testWidgets('송영 담당이 아니면 지금 칸 그대로 — 큰 QR 단추 하나', (tester) async {
      final api = FakeAttendanceApi()..meResponse = _me(home: false);
      await _load(
        tester,
        const AttendanceHomeCard(),
        api,
        FakeLocationReader(okFix()),
      );
      expect(find.text('QR 찍고 출근하기'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('attendance-action-home')),
        findsNothing,
      );
      expect(find.text('어르신 댁에서 출근하기'), findsNothing);
    });

    testWidgets('A1 — 두 단추 나란히', (tester) async {
      final api = FakeAttendanceApi()..meResponse = _me();
      await _load(
        tester,
        const AttendanceHomeCard(homeVariant: HomeCardVariant.a1),
        api,
        FakeLocationReader(okFix()),
      );
      expect(find.text('QR 찍기'), findsOneWidget);
      expect(find.text('어르신 댁에서'), findsOneWidget);
    });

    testWidgets('A2 — 어르신 댁 먼저 + 글자 단추', (tester) async {
      final api = FakeAttendanceApi()..meResponse = _me();
      await _load(
        tester,
        const AttendanceHomeCard(homeVariant: HomeCardVariant.a2),
        api,
        FakeLocationReader(okFix()),
      );
      expect(find.text('어르신 댁에서 출근하기'), findsOneWidget);
      expect(find.text('센터에서는 QR로 찍기'), findsOneWidget);
    });

    testWidgets('A3 — 한 단추 → 방식 고르기 시트 → 어르신 댁', (tester) async {
      final api = FakeAttendanceApi()..meResponse = _me();
      final loc = FakeLocationReader(okFix());
      await _load(
        tester,
        const AttendanceHomeCard(homeVariant: HomeCardVariant.a3),
        api,
        loc,
      );
      await tester.tap(find.text('출근하기'));
      await tester.pumpAndSettle();
      expect(find.text('센터에서 (QR 찍기)'), findsOneWidget);
      await tester.tap(find.text('어르신 댁 근처에서'));
      await tester.pumpAndSettle();
      expect(api.homeCalls, hasLength(1));
      expect(find.text('출근했어요'), findsOneWidget);
    });

    testWidgets('A2 — 출근: 위치 확인 중 → 결과 시트 → 확인, 칸이 출근 상태로', (tester) async {
      final api = FakeAttendanceApi()
        ..meResponse = _me()
        ..homeResponses = [
          {
            'result': 'CHECK_IN',
            'time': '08:12',
            'distanceM': 40,
            'place': '김순자 어르신 댁',
            'checkInTime': '08:12',
          },
        ];
      await _load(
        tester,
        const AttendanceHomeCard(homeVariant: HomeCardVariant.a2),
        api,
        FakeLocationReader(okFix()),
      );
      await tester.tap(find.byKey(const ValueKey('attendance-action-home')));
      await tester.pumpAndSettle();
      expect(find.text('출근했어요'), findsOneWidget);
      expect(find.text('김순자 어르신 댁 앞 (40m)'), findsOneWidget);
      await tester.tap(find.text('확인'));
      await tester.pumpAndSettle();
      expect(find.text('출근 08:12'), findsOneWidget);
      expect(find.textContaining('어르신 댁 · 김순자'), findsOneWidget);
      expect(find.text('어르신 댁에서 퇴근하기'), findsOneWidget);
    });

    testWidgets('퇴근 확인 — 되묻고, 퇴근하기를 누르면 CHECK_OUT으로 다시', (tester) async {
      final api = FakeAttendanceApi()
        ..meResponse = _me(
          today: {
            'date': '2026-12-07',
            'checkInTime': '08:12',
            'checkInMethod': 'HOME',
          },
        )
        ..homeResponses = [
          {'result': 'NEED_CONFIRM_CHECK_OUT', 'checkInTime': '08:12'},
          {
            'result': 'CHECK_OUT',
            'time': '18:01',
            'checkInTime': '08:12',
            'place': '김순자 어르신 댁',
          },
        ];
      await _load(
        tester,
        const AttendanceHomeCard(homeVariant: HomeCardVariant.a2),
        api,
        FakeLocationReader(okFix()),
      );
      await tester.tap(find.byKey(const ValueKey('attendance-action-home')));
      await tester.pumpAndSettle();
      expect(find.text('지금 퇴근으로 찍을까요?'), findsOneWidget);
      await tester.tap(find.text('퇴근하기').last);
      await tester.pumpAndSettle();
      expect(api.homeCalls.map((c) => c['mode']), ['AUTO', 'CHECK_OUT']);
      expect(find.text('퇴근했어요'), findsOneWidget);
    });

    testWidgets('퇴근 확인에서 취소하면 더 보내지 않는다', (tester) async {
      final api = FakeAttendanceApi()
        ..meResponse = _me(
          today: {
            'date': '2026-12-07',
            'checkInTime': '08:12',
            'checkInMethod': 'HOME',
          },
        )
        ..homeResponses = [
          {'result': 'NEED_CONFIRM_CHECK_OUT', 'checkInTime': '08:12'},
        ];
      await _load(
        tester,
        const AttendanceHomeCard(homeVariant: HomeCardVariant.a2),
        api,
        FakeLocationReader(okFix()),
      );
      await tester.tap(find.byKey(const ValueKey('attendance-action-home')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(api.homeCalls, hasLength(1));
    });

    testWidgets('댁 등록 흐름 — 멂 → 등록 → 어르신 고르기(검색) → 확인 → 등록 → 곧바로 다시 찍기', (
      tester,
    ) async {
      final api = FakeAttendanceApi()
        ..meResponse = _me()
        ..unregistered = [
          {'elderlyId': 31, 'name': '박말순'},
          {'elderlyId': 32, 'name': '이영수'},
        ]
        ..homeResponses = [
          {
            'result': 'OUT_OF_RANGE',
            'distanceM': 320,
            'radiusM': 150,
            'elderName': '김순자',
            'canRegister': true,
          },
          {
            'result': 'CHECK_IN',
            'time': '08:20',
            'checkInTime': '08:20',
            'distanceM': 0,
            'place': '박말순 어르신 댁',
          },
        ];
      await _load(
        tester,
        const AttendanceHomeCard(homeVariant: HomeCardVariant.a2),
        api,
        FakeLocationReader(okFix()),
      );
      await tester.tap(find.byKey(const ValueKey('attendance-action-home')));
      await tester.pumpAndSettle();
      expect(find.text('어르신 댁에서 멀어요'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('attendance-sheet-extra')));
      await tester.pumpAndSettle();
      expect(find.text('어느 어르신 댁인가요?'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '말순');
      await tester.pump();
      expect(find.byKey(const ValueKey('home-elder-32')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('home-elder-31')));
      await tester.pumpAndSettle();
      expect(find.text('여기를 박말순 어르신 댁으로 등록할까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('home-register-confirm')));
      await tester.pumpAndSettle();
      expect(api.registerCalls.single['elderlyId'], 31);
      expect(api.homeCalls, hasLength(2));
      expect(find.text('출근했어요'), findsOneWidget);
    });

    testWidgets('등록이 거절되면 서버 문구를 보이고 멈춘다', (tester) async {
      final api = FakeAttendanceApi()
        ..meResponse = _me()
        ..unregistered = [
          {'elderlyId': 31, 'name': '박말순'},
        ]
        ..registerFailWith = ApiException('정확도가 낮아요. 건물 밖에서 다시 해 주세요', 400)
        ..homeResponses = [
          {'result': 'NO_HOMES', 'canRegister': true},
        ];
      await _load(
        tester,
        const AttendanceHomeCard(homeVariant: HomeCardVariant.a2),
        api,
        FakeLocationReader(okFix()),
      );
      await tester.tap(find.byKey(const ValueKey('attendance-action-home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('attendance-sheet-extra')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-elder-31')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-register-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('등록하지 못했어요'), findsOneWidget);
      expect(find.textContaining('정확도가 낮아요'), findsOneWidget);
      expect(api.homeCalls, hasLength(1));
    });

    testWidgets('위치 권한이 없으면 안내 시트', (tester) async {
      final api = FakeAttendanceApi()..meResponse = _me();
      final loc = FakeLocationReader(
        const LocationReadResult.failed(LocationFailure.deniedForever),
      );
      await _load(
        tester,
        const AttendanceHomeCard(homeVariant: HomeCardVariant.a2),
        api,
        loc,
      );
      await tester.tap(find.byKey(const ValueKey('attendance-action-home')));
      await tester.pumpAndSettle();
      expect(find.text('위치 권한이 꺼져 있어요'), findsOneWidget);
      expect(api.homeCalls, isEmpty);
    });
  });

  group('관리자 칸', () {
    FakeAttendanceApi adminApi() => FakeAttendanceApi()
      ..meResponse = _me(home: false, admin: true)
      ..dailyResponse = {
        'counts': {'total': 15, 'checkedIn': 12, 'notYet': 3},
      };

    Future<void> loadAdmin(
      WidgetTester tester,
      AdminCardVariant v,
      FakeAttendanceApi api,
    ) async {
      final p = await _load(
        tester,
        AttendanceHomeCard(isAdmin: true, adminVariant: v),
        api,
        FakeLocationReader(okFix()),
      );
      await p.loadStaffCounts(now: DateTime(2026, 12, 7));
      await tester.pump();
    }

    testWidgets('B1 — 직원과 같은 칸, 직원 줄 없음', (tester) async {
      await loadAdmin(tester, AdminCardVariant.b1, adminApi());
      expect(find.text('QR 찍고 출근하기'), findsOneWidget);
      expect(find.byKey(const ValueKey('attendance-staff-line')), findsNothing);
    });

    testWidgets('B2 — 같은 칸 + "직원 출근 12 · 아직 3명"', (tester) async {
      await loadAdmin(tester, AdminCardVariant.b2, adminApi());
      expect(find.text('QR 찍고 출근하기'), findsOneWidget);
      expect(find.text('직원 출근 12 · 아직 3명'), findsOneWidget);
    });

    testWidgets('B2 — 직원 현황을 못 받으면 보기 줄로', (tester) async {
      final api = adminApi();
      await tester.pumpWidget(
        _app(
          const AttendanceHomeCard(
            isAdmin: true,
            adminVariant: AdminCardVariant.b2,
          ),
          api: api,
          loc: FakeLocationReader(okFix()),
        ),
      );
      expect(find.text('직원 출퇴근 현황 보기'), findsOneWidget);
    });

    testWidgets('B3 — 얇은 띠', (tester) async {
      await loadAdmin(tester, AdminCardVariant.b3, adminApi());
      expect(find.textContaining('아직 안 찍었어요'), findsOneWidget);
      expect(find.text('QR 찍기'), findsOneWidget);
      expect(find.text('QR 찍고 출근하기'), findsNothing);
    });

    testWidgets('직원 계정은 관리자 줄을 보지 않는다', (tester) async {
      final api = FakeAttendanceApi()..meResponse = _me(home: false);
      await _load(
        tester,
        const AttendanceHomeCard(adminVariant: AdminCardVariant.b2),
        api,
        FakeLocationReader(okFix()),
      );
      expect(find.byKey(const ValueKey('attendance-staff-line')), findsNothing);
    });
  });
}
