import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/attendance.dart';
import 'package:frontend_app/utils/attendance_qr.dart';

QrCheckResult _r(String code, {Map<String, dynamic> extra = const {}}) =>
    QrCheckResult.fromJson({'result': code, ...extra});

void main() {
  group('parseAttendQrUrl', () {
    test('케어브이 출퇴근 주소는 받는다', () {
      expect(
        parseAttendQrUrl('https://carev.kr/attend?t=AbC123_-xyz'),
        'https://carev.kr/attend?t=AbC123_-xyz',
      );
      expect(
        parseAttendQrUrl('  https://carev.kr/attend?t=abc  '),
        'https://carev.kr/attend?t=abc',
      );
      expect(parseAttendQrUrl('https://carev.kr/attend/?t=abc'), isNotNull);
    });

    test('다른 글자는 거른다', () {
      expect(parseAttendQrUrl(null), isNull);
      expect(parseAttendQrUrl(''), isNull);
      expect(parseAttendQrUrl('hello'), isNull);
      expect(parseAttendQrUrl('http://carev.kr/attend?t=abc'), isNull);
      expect(parseAttendQrUrl('https://evil.example/attend?t=abc'), isNull);
      expect(parseAttendQrUrl('https://carev.kr.evil.com/attend?t=a'), isNull);
      expect(parseAttendQrUrl('https://carev.kr/other?t=abc'), isNull);
      expect(parseAttendQrUrl('https://carev.kr/attend'), isNull);
      expect(parseAttendQrUrl('https://carev.kr/attend?t='), isNull);
      expect(parseAttendQrUrl('https://carev.kr/attend?x=1'), isNull);
    });
  });

  group('qr-check 결과 → 시트 문구', () {
    test('CHECK_IN', () {
      final v = attendanceResultView(
        _r('CHECK_IN', extra: {'time': '09:02', 'siteLabel': '숲속센터'}),
      );
      expect(v.title, '출근했어요');
      expect(v.detail, '오전 9:02');
      expect(v.tone, AttendanceTone.success);
      expect(v.askCheckOut, isFalse);
    });

    test('CHECK_OUT은 출근 시각을 함께 알려준다', () {
      final v = attendanceResultView(
        _r('CHECK_OUT', extra: {'time': '18:05', 'checkInTime': '09:02:00'}),
      );
      expect(v.title, '퇴근했어요');
      expect(v.detail, '오후 6:05');
      expect(v.message, contains('오전 9:02'));
    });

    test('NEED_CONFIRM_CHECK_OUT은 퇴근 확인을 묻는다', () {
      final v = attendanceResultView(
        _r('NEED_CONFIRM_CHECK_OUT', extra: {'checkInTime': '09:02'}),
      );
      expect(v.askCheckOut, isTrue);
      expect(v.title, '지금 퇴근할까요?');
      expect(v.primaryLabel, '퇴근하기');
    });

    test(
      'NEED_CONFIRM_CHECK_OUT에 퇴근 시각이 오면 방금 퇴근한 사람 — 퇴근 시간 바꾸기·다시 출근하기·그대로 두기',
      () {
        final v = attendanceResultView(
          QrCheckResult.fromJson(const {
            'result': 'NEED_CONFIRM_CHECK_OUT',
            'checkInTime': '09:02',
            'checkOutTime': '18:01',
          }),
        );
        expect(v.title, '이미 퇴근했어요');
        expect(v.message, contains('오후 6:01'));
        expect(v.askCheckOut, isTrue);
        expect(v.primaryLabel, '지금으로 바꾸기');
        expect(v.againLabel, '다시 출근하기');
        expect(v.cancelLabel, '그대로 두기');
      },
    );

    test('OUT_OF_RANGE는 거리와 반경을 문구에 넣는다', () {
      final v = attendanceResultView(
        _r(
          'OUT_OF_RANGE',
          extra: {'distanceM': 230, 'radiusM': 100, 'siteLabel': '센터'},
        ),
      );
      expect(v.message, '센터에서 230m 떨어져 있어요 · 100m 안에서 다시 해 주세요.');
      expect(v.tone, AttendanceTone.error);
      expect(v.canRetry, isTrue);
    });

    test('OUT_OF_RANGE — 1km 넘으면 km로', () {
      final v = attendanceResultView(
        _r('OUT_OF_RANGE', extra: {'distanceM': 1530, 'radiusM': 500}),
      );
      expect(v.message, contains('1.5km'));
      expect(v.message, contains('500m 안에서 다시'));
    });

    test('OUT_OF_RANGE — 거리가 비어도 문구가 비지 않는다', () {
      final v = attendanceResultView(_r('OUT_OF_RANGE'));
      expect(v.message, isNotEmpty);
    });

    test('LOW_ACCURACY·BAD_QR는 다시 찍기, SITE_NOT_SET은 관리자에게', () {
      expect(attendanceResultView(_r('LOW_ACCURACY')).canRetry, isTrue);
      expect(attendanceResultView(_r('BAD_QR')).canRetry, isTrue);
      final site = attendanceResultView(_r('SITE_NOT_SET'));
      expect(site.canRetry, isFalse);
      expect(site.message, contains('관리자'));
    });

    test('모르는 코드도 안내가 비지 않는다', () {
      final v = attendanceResultView(_r('SOMETHING_NEW'));
      expect(v.title, isNotEmpty);
      expect(v.message, isNotEmpty);
    });
  });

  group('모델·문구 도우미', () {
    test('normalizeClock', () {
      expect(normalizeClock('09:02:11'), '09:02');
      expect(normalizeClock('2026-11-28T18:05:00'), '18:05');
      expect(normalizeClock('9:02'), '09:02');
      expect(normalizeClock(null), isNull);
      expect(normalizeClock(''), isNull);
    });

    test('clockLabel — 정오·자정', () {
      expect(clockLabel('00:10'), '오전 12:10');
      expect(clockLabel('12:00'), '오후 12:00');
      expect(clockLabel('13:30'), '오후 1:30');
    });

    test('오늘 상태 → 카드 문구·단추', () {
      expect(todayStatusLabel(null), '출근 전');
      expect(todayActionLabel(null), 'QR로 출근하기');
      const working = AttendanceDay(date: '2026-11-28', checkInTime: '09:02');
      expect(todayStatusLabel(working), '출근 09:02');
      expect(todayActionLabel(working), 'QR로 퇴근하기');
      const done = AttendanceDay(
        date: '2026-11-28',
        checkInTime: '09:02',
        checkOutTime: '18:05',
      );
      expect(todayStatusLabel(done), '퇴근 18:05');
      expect(todayActionLabel(done), '다시 출근하기');
    });

    test('MyAttendance·AttendanceDaily 파싱은 빈 값에도 안전하다', () {
      final me = MyAttendance.fromJson({'today': null, 'records': null});
      expect(me.today, isNull);
      expect(me.records, isEmpty);
      final daily = AttendanceDaily.fromJson({
        'date': '2026-11-28',
        'radiusM': 100,
        'counts': {'total': 3, 'checkedIn': 2},
        'rows': [
          {'memberId': 1, 'name': '박소향', 'checkInTime': '09:02:00'},
        ],
        'rejected': [
          {'memberName': '김철수', 'time': '08:50', 'result': 'OUT_OF_RANGE'},
        ],
      });
      expect(daily.counts.checkedIn, 2);
      expect(daily.counts.notYet, 0);
      expect(daily.rows.single.checkInTime, '09:02');
      expect(daily.rejected.single.code, QrCheckCode.outOfRange);
    });
  });
}
