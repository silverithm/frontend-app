import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/providers/attendance_provider.dart';
import 'package:frontend_app/widgets/attendance/month_widgets.dart';
import 'package:frontend_app/screens/admin_attendance_today_screen.dart';
import 'package:frontend_app/screens/attendance_scan_screen.dart';
import 'package:frontend_app/screens/my_attendance_screen.dart';
import 'package:frontend_app/services/attendance_location.dart';
import 'package:frontend_app/widgets/attendance/attendance_home_card.dart';
import 'package:frontend_app/widgets/attendance/qr_scanner_view.dart';
import 'package:provider/provider.dart';

import 'support/attendance_fakes.dart';

/// 스캐너를 가짜로 갈아 끼운다 — 붙잡아 둔 events로 "QR을 읽었다"를 흉내 낸다.
class ScannerHarness {
  QrScannerEvents? events;
  Widget build(BuildContext context, QrScannerEvents e) {
    events = e;
    return const ColoredBox(key: ValueKey('fake-scanner'), color: Colors.black);
  }
}

Widget _app(
  Widget home, {
  required FakeAttendanceApi api,
  required FakeLocationReader loc,
}) {
  return ChangeNotifierProvider(
    create: (_) => AttendanceProvider(apiService: api, locationReader: loc),
    child: MaterialApp(home: home),
  );
}

void main() {
  const goodUrl = 'https://carev.kr/attend?t=abc';

  testWidgets('스캔 화면 — 출근: 위치→서버→결과 시트→닫힘', (tester) async {
    final api = FakeAttendanceApi();
    final loc = FakeLocationReader(okFix());
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      AttendanceScanScreen(scannerBuilder: harness.build),
                ),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
        api: api,
        loc: loc,
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('센터에 붙은 출퇴근 QR을\n네모 안에 맞춰 주세요'), findsOneWidget);

    harness.events!.onDetected(goodUrl);
    await tester.pumpAndSettle();
    expect(find.text('출근했어요'), findsOneWidget);
    expect(find.text('오전 9:02'), findsOneWidget);
    expect(api.qrCalls.single['mode'], 'AUTO');

    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceScanScreen), findsNothing);
  });

  Widget pushHost(ScannerHarness harness) => Builder(
    builder: (context) => Scaffold(
      body: TextButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AttendanceScanScreen(scannerBuilder: harness.build),
          ),
        ),
        child: const Text('열기'),
      ),
    ),
  );

  testWidgets(
    '스캔 화면 — 퇴근 결과를 닫고 화면이 닫히는 동안 같은 QR을 또 읽어도 다시 보내지 않는다(2026-12-18 두 번 출근)',
    (tester) async {
      final api = FakeAttendanceApi()
        ..qrResponse = {
          'result': 'CHECK_OUT',
          'time': '18:01',
          'checkInTime': '09:02',
        };
      final harness = ScannerHarness();
      await tester.pumpWidget(
        _app(pushHost(harness), api: api, loc: FakeLocationReader(okFix())),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      harness.events!.onDetected(goodUrl);
      await tester.pumpAndSettle();
      expect(find.text('퇴근했어요'), findsOneWidget);

      await tester.tap(find.text('확인'));
      await tester.pump(); // 화면이 닫히기 시작 — 카메라는 아직 돌고 있다
      harness.events!.onDetected(goodUrl);
      await tester.pump(const Duration(milliseconds: 60));
      harness.events!.onDetected(goodUrl);
      await tester.pumpAndSettle();
      expect(api.qrCalls, hasLength(1));
      expect(find.byType(AttendanceScanScreen), findsNothing);
    },
  );

  testWidgets('스캔 화면 — 방금 퇴근한 사람이 또 찍으면 묻고, 다시 출근하기는 CHECK_IN으로 보낸다', (
    tester,
  ) async {
    final api = FakeAttendanceApi()
      ..qrResponse = {
        'result': 'NEED_CONFIRM_CHECK_OUT',
        'checkInTime': '09:02',
        'checkOutTime': '12:00',
      };
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(pushHost(harness), api: api, loc: FakeLocationReader(okFix())),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    harness.events!.onDetected(goodUrl);
    await tester.pumpAndSettle();
    expect(find.text('이미 퇴근했어요'), findsOneWidget);

    api.qrResponse = {'result': 'CHECK_IN', 'time': '12:20'};
    await tester.tap(find.text('다시 출근하기'));
    await tester.pumpAndSettle();
    expect(api.qrCalls.map((c) => c['mode']), ['AUTO', 'CHECK_IN']);
    expect(find.text('출근했어요'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceScanScreen), findsNothing);
  });

  testWidgets('스캔 화면 — 퇴근할까요?에 아니요면 화면을 닫고 더 묻지 않는다', (tester) async {
    final api = FakeAttendanceApi()
      ..qrResponse = {
        'result': 'NEED_CONFIRM_CHECK_OUT',
        'checkInTime': '09:02',
      };
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(pushHost(harness), api: api, loc: FakeLocationReader(okFix())),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    harness.events!.onDetected(goodUrl);
    await tester.pumpAndSettle();
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    harness.events!.onDetected(goodUrl);
    await tester.pumpAndSettle();
    expect(api.qrCalls, hasLength(1));
    expect(find.byType(AttendanceScanScreen), findsNothing);
  });

  testWidgets('스캔 화면 — 출퇴근 QR이 아니면 안내만 하고 서버를 부르지 않는다', (tester) async {
    final api = FakeAttendanceApi();
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(
        AttendanceScanScreen(scannerBuilder: harness.build),
        api: api,
        loc: FakeLocationReader(okFix()),
      ),
    );
    harness.events!.onDetected('https://example.com/');
    await tester.pump();
    expect(find.textContaining('출퇴근 QR이 아니에요'), findsOneWidget);
    expect(api.qrCalls, isEmpty);
  });

  testWidgets('스캔 화면 — 이미 출근: 퇴근 확인 후 CHECK_OUT으로 다시 보낸다', (tester) async {
    final api = FakeAttendanceApi()
      ..qrResponse = {
        'result': 'NEED_CONFIRM_CHECK_OUT',
        'checkInTime': '09:02',
      };
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(
        AttendanceScanScreen(scannerBuilder: harness.build),
        api: api,
        loc: FakeLocationReader(okFix()),
      ),
    );
    harness.events!.onDetected(goodUrl);
    await tester.pumpAndSettle();
    expect(find.text('지금 퇴근할까요?'), findsOneWidget);

    api.qrResponse = {
      'result': 'CHECK_OUT',
      'time': '18:05',
      'checkInTime': '09:02',
    };
    await tester.tap(find.text('퇴근하기').last);
    await tester.pumpAndSettle();
    expect(api.qrCalls.map((c) => c['mode']), ['AUTO', 'CHECK_OUT']);
    expect(find.text('퇴근했어요'), findsOneWidget);
  });

  testWidgets('스캔 화면 — 센터 밖: 거리 문구와 다시 시도, 화면은 그대로', (tester) async {
    final api = FakeAttendanceApi()
      ..qrResponse = {
        'result': 'OUT_OF_RANGE',
        'distanceM': 230,
        'radiusM': 100,
        'siteLabel': '숲속센터',
      };
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(
        AttendanceScanScreen(scannerBuilder: harness.build),
        api: api,
        loc: FakeLocationReader(okFix()),
      ),
    );
    harness.events!.onDetected(goodUrl);
    await tester.pumpAndSettle();
    expect(
      find.text('숲속센터에서 230m 떨어져 있어요 · 100m 안에서 다시 해 주세요.'),
      findsOneWidget,
    );
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceScanScreen), findsOneWidget);
  });

  testWidgets('위치 권한 영구 거절 — 설정 열기 단추가 설정을 연다', (tester) async {
    final loc = FakeLocationReader(
      const LocationReadResult.failed(LocationFailure.deniedForever),
    );
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(
        AttendanceScanScreen(scannerBuilder: harness.build),
        api: FakeAttendanceApi(),
        loc: loc,
      ),
    );
    harness.events!.onDetected(goodUrl);
    await tester.pumpAndSettle();
    expect(find.text('위치 권한이 꺼져 있어요'), findsOneWidget);
    await tester.tap(find.text('설정 열기'));
    await tester.pump();
    expect(loc.settingsOpened, 1);
  });

  testWidgets('위치 이번만 거절 — 설정 열기 없이 다시 시도만', (tester) async {
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(
        AttendanceScanScreen(scannerBuilder: harness.build),
        api: FakeAttendanceApi(),
        loc: FakeLocationReader(
          const LocationReadResult.failed(LocationFailure.denied),
        ),
      ),
    );
    harness.events!.onDetected(goodUrl);
    await tester.pumpAndSettle();
    expect(find.text('위치 권한이 필요해요'), findsOneWidget);
    expect(find.text('설정 열기'), findsNothing);
    expect(find.text('다시 시도'), findsOneWidget);
  });

  testWidgets('카메라 권한 거절 — 안내와 설정 열기', (tester) async {
    final loc = FakeLocationReader(okFix());
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(
        AttendanceScanScreen(scannerBuilder: harness.build),
        api: FakeAttendanceApi(),
        loc: loc,
      ),
    );
    harness.events!.onProblem(CameraProblem.permissionDenied);
    await tester.pumpAndSettle();
    expect(find.text('카메라를 쓸 수 없어요'), findsOneWidget);
    await tester.tap(find.text('설정 열기'));
    await tester.pump();
    expect(loc.settingsOpened, 1);
    // 다시 시도하면 스캐너가 다시 올라온다
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-scanner')), findsOneWidget);
  });

  testWidgets('홈 카드 — 출근 전 / 출근 / 퇴근 상태와 단추 글자', (tester) async {
    final api = FakeAttendanceApi();
    final provider = AttendanceProvider(
      apiService: api,
      locationReader: FakeLocationReader(okFix()),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: Scaffold(body: AttendanceHomeCard())),
      ),
    );
    expect(find.text('출근 전'), findsOneWidget);
    expect(find.text('QR로 출근하기'), findsOneWidget);

    api.meResponse = {
      'today': {'date': '2026-11-28', 'checkInTime': '09:02'},
      'records': [],
    };
    await provider.loadToday();
    await tester.pump();
    expect(find.text('출근 09:02'), findsOneWidget);
    expect(find.text('QR로 퇴근하기'), findsOneWidget);

    api.meResponse = {
      'today': {
        'date': '2026-11-28',
        'checkInTime': '09:02',
        'checkOutTime': '18:05',
      },
      'records': [],
    };
    await provider.loadToday();
    await tester.pump();
    expect(find.text('퇴근 18:05'), findsOneWidget);
  });

  testWidgets('홈 카드 단추 → 스캔 화면', (tester) async {
    final harness = ScannerHarness();
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: AttendanceHomeCard(
            scannerScreenBuilder: (_) =>
                AttendanceScanScreen(scannerBuilder: harness.build),
          ),
        ),
        api: FakeAttendanceApi(),
        loc: FakeLocationReader(okFix()),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('attendance-action')));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceScanScreen), findsOneWidget);
  });

  testWidgets('내 출퇴근 기록 — 달 이동과 빈 달', (tester) async {
    final api = FakeAttendanceApi()
      ..meResponse = {
        'today': null,
        'records': [
          {
            'date': '2026-11-20',
            'checkInTime': '09:10',
            'checkOutTime': '18:00',
            'checkInMethod': 'QR',
            'checkOutMethod': 'MANUAL',
          },
        ],
      };
    await tester.pumpWidget(
      _app(
        MyAttendanceScreen(initialMonth: DateTime(2026, 11)),
        api: api,
        loc: FakeLocationReader(okFix()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2026년 11월'), findsOneWidget);
    expect(find.text('20 (금)'), findsOneWidget);
    expect(find.text('09:10 – 18:00'), findsOneWidget);
    expect(find.text('직접 입력'), findsOneWidget);

    api.meResponse = {'today': null, 'records': []};
    await tester.tap(find.byTooltip('이전 달'));
    await tester.pumpAndSettle();
    expect(find.text('2026년 10월'), findsOneWidget);
    expect(find.text('이 달 기록이 없어요'), findsOneWidget);
    expect(api.meCalls, containsAll(['2026-11', '2026-10']));
  });

  testWidgets('관리자 오늘 출퇴근 — 요약·사람 줄·거절 목록', (tester) async {
    final api = _DailyApi();
    await tester.pumpWidget(
      MaterialApp(
        home: AdminAttendanceTodayScreen(
          apiService: api,
          today: DateTime(2026, 11, 28),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.askedDate, '2026-11-28');
    expect(find.text('박소향'), findsOneWidget);
    expect(find.textContaining('근무 중'), findsWidgets);
    expect(find.textContaining('09:02 –'), findsOneWidget);
    expect(find.text('연차'), findsWidgets);
    expect(find.text('인정 안 된 시도 · 1명 1번'), findsOneWidget);
    expect(find.textContaining('센터 밖 230m'), findsOneWidget);
    expect(find.text('출퇴근 현황'), findsOneWidget);
  });

  group('DayRecordTile — 빈 구간·0분', () {
    Widget host(
      DayLine line,
      List<({String? inTime, String? outTime})> spans,
    ) => MaterialApp(
      home: Scaffold(
        body: DayRecordTile(line: line, spans: spans),
      ),
    );

    testWidgets('퇴근 안 찍음인데 구간이 비어도 터지지 않는다', (tester) async {
      await tester.pumpWidget(
        host(
          const DayLine(date: '2026-12-10', isToday: false, missed: true),
          const [],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('퇴근 안 찍음'), findsWidgets);
    });

    testWidgets('퇴근 안 찍은 날은 0분이어도 0분 대신 –', (tester) async {
      await tester.pumpWidget(
        host(
          const DayLine(
            date: '2026-12-10',
            workedMinutes: 0,
            isToday: false,
            missed: true,
          ),
          const [(inTime: '09:00', outTime: null)],
        ),
      );
      expect(find.text('0분'), findsNothing);
      expect(find.text('–'), findsOneWidget);
    });
  });
}

class _DailyApi extends FakeAttendanceApi {
  String? askedDate;

  @override
  Future<Map<String, dynamic>> getAttendanceDaily(String date) async {
    askedDate = date;
    return {
      'date': date,
      'radiusM': 100,
      'counts': {
        'total': 2,
        'checkedIn': 1,
        'checkedOut': 0,
        'notYet': 0,
        'onVacation': 1,
      },
      'rows': [
        {
          'memberId': 1,
          'name': '박소향',
          'position': '요양보호사',
          'team': '요양팀',
          'checkInTime': '09:02',
        },
        {'memberId': 2, 'name': '김복자', 'vacation': '연차'},
      ],
      'rejected': [
        {
          'memberName': '이철수',
          'time': '08:50',
          'result': 'OUT_OF_RANGE',
          'distanceM': 230,
        },
      ],
    };
  }
}
