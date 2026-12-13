import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/attendance.dart';
import 'package:frontend_app/providers/attendance_provider.dart';
import 'package:frontend_app/services/attendance_location.dart';
import 'support/attendance_fakes.dart';

void main() {
  const url = 'https://carev.kr/attend?t=abc';

  AttendanceProvider make(FakeAttendanceApi api, FakeLocationReader loc) =>
      AttendanceProvider(apiService: api, locationReader: loc);

  test('출근 — 위치와 함께 AUTO로 보내고 오늘 상태를 바로 맞춘다', () async {
    final api = FakeAttendanceApi();
    final p = make(api, FakeLocationReader(okFix()));
    final outcome = await p.submitScan(url);
    expect(outcome, isA<AttendanceScanResponded>());
    expect(api.qrCalls.single['mode'], 'AUTO');
    expect(api.qrCalls.single['accuracyM'], 12);
    expect(api.qrCalls.single['qrUrl'], url);
    expect(p.todayState, TodayAttendanceState.working);
    expect(p.today!.checkInTime, '09:02');
    expect(p.submitting, isFalse);
  });

  test('퇴근 확인 흐름 — NEED_CONFIRM은 오늘을 바꾸지 않고, CHECK_OUT 재전송이 기록한다', () async {
    final api = FakeAttendanceApi()
      ..qrResponse = {
        'result': 'NEED_CONFIRM_CHECK_OUT',
        'checkInTime': '09:02',
      };
    final p = make(api, FakeLocationReader(okFix()));
    final first = await p.submitScan(url) as AttendanceScanResponded;
    expect(first.result.code, QrCheckCode.needConfirmCheckOut);
    expect(p.today, isNull);

    api.qrResponse = {
      'result': 'CHECK_OUT',
      'time': '18:05',
      'checkInTime': '09:02',
    };
    final second =
        await p.submitScan(first.qrUrl, mode: QrCheckMode.checkOut)
            as AttendanceScanResponded;
    expect(second.result.code, QrCheckCode.checkOut);
    expect(api.qrCalls.last['mode'], 'CHECK_OUT');
    expect(p.todayState, TodayAttendanceState.done);
    expect(p.today!.checkOutTime, '18:05');
    expect(p.today!.checkInTime, '09:02');
  });

  test('센터 밖 같은 거절은 오늘 상태를 바꾸지 않는다', () async {
    final api = FakeAttendanceApi()
      ..qrResponse = {
        'result': 'OUT_OF_RANGE',
        'distanceM': 230,
        'radiusM': 100,
      };
    final p = make(api, FakeLocationReader(okFix()));
    final o = await p.submitScan(url) as AttendanceScanResponded;
    expect(o.result.distanceM, 230);
    expect(p.todayState, TodayAttendanceState.before);
  });

  test('위치를 못 얻으면 서버를 부르지 않고 이유를 돌려준다', () async {
    final api = FakeAttendanceApi();
    final loc = FakeLocationReader(
      const LocationReadResult.failed(LocationFailure.deniedForever),
    );
    final p = make(api, loc);
    final o = await p.submitScan(url);
    expect(o, isA<AttendanceScanLocationFailed>());
    expect(
      (o as AttendanceScanLocationFailed).failure,
      LocationFailure.deniedForever,
    );
    expect(loc.result.needsSettings, isTrue);
    expect(api.qrCalls, isEmpty);
  });

  test('서버 연결 실패는 문구와 함께 돌려주고 처리 중을 푼다', () async {
    final api = FakeAttendanceApi()..failWith = Exception('boom');
    final p = make(api, FakeLocationReader(okFix()));
    final o = await p.submitScan(url);
    expect(o, isA<AttendanceScanNetworkFailed>());
    expect(p.submitting, isFalse);
  });

  test('loadToday — 이번 달 응답의 today를 쓴다', () async {
    final api = FakeAttendanceApi()
      ..meResponse = {
        'today': {
          'date': '2026-11-28',
          'checkInTime': '09:02',
          'checkOutTime': null,
        },
        'records': [],
      };
    final p = make(api, FakeLocationReader(okFix()));
    await p.loadToday(now: DateTime(2026, 11, 28));
    expect(api.meCalls.single, '2026-11');
    expect(p.todayState, TodayAttendanceState.working);
    expect(p.todayStatus, AttendanceLoadStatus.loaded);
  });

  test('loadToday 실패 — error 상태, 앱은 계속', () async {
    final api = FakeAttendanceApi()..failWith = Exception('x');
    final p = make(api, FakeLocationReader(okFix()));
    await p.loadToday();
    expect(p.todayStatus, AttendanceLoadStatus.error);
  });

  test('loadMonth — 최근 날짜가 위로', () async {
    final api = FakeAttendanceApi()
      ..meResponse = {
        'today': null,
        'records': [
          {'date': '2026-11-02', 'checkInTime': '09:00'},
          {'date': '2026-11-20', 'checkInTime': '09:10'},
          {'date': '2026-11-11', 'checkInTime': '08:55'},
        ],
      };
    final p = make(api, FakeLocationReader(okFix()));
    await p.loadMonth(DateTime(2026, 11, 1));
    expect(p.records.map((r) => r.date), [
      '2026-11-20',
      '2026-11-11',
      '2026-11-02',
    ]);
    expect(p.recordsMonth, '2026-11');
  });

  test('clear — 로그아웃 뒤 옛 상태가 남지 않는다', () async {
    final p = make(FakeAttendanceApi(), FakeLocationReader(okFix()));
    await p.submitScan(url);
    p.clear();
    expect(p.today, isNull);
    expect(p.todayStatus, AttendanceLoadStatus.idle);
  });

  test('첫 출근 직후 오늘 줄에 서울 오늘 날짜가 채워진다(빈 문자열이 아니다)', () async {
    final api = FakeAttendanceApi();
    final p = make(api, FakeLocationReader(okFix()));
    await p.submitScan(url);
    expect(p.today!.date, isNotEmpty);
    expect(p.today!.date, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
  });
}
