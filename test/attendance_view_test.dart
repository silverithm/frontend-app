import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/attendance.dart';
import 'package:frontend_app/utils/attendance_view.dart';

AttendanceRow _row(
  String name, {
  String? personId,
  String? inT,
  String? outT,
  String? vacation,
  List<AttendancePeriod> periods = const [],
  int? worked,
}) => AttendanceRow(
  memberId: personId ?? '',
  personId: personId,
  name: name,
  checkInTime: inT,
  checkOutTime: outT,
  vacation: vacation,
  periods: periods,
  workedMinutes: worked,
);

RejectedScan _scan(
  String name,
  String time, {
  String result = 'OUT_OF_RANGE',
  int? d,
  String method = 'QR',
  String? elder,
  String? personId,
}) => RejectedScan.fromJson({
  'memberName': name,
  'time': time,
  'result': result,
  'distanceM': d,
  'method': method,
  'elderName': elder,
  'personId': personId,
});

void main() {
  group('글자 만들기', () {
    test('근무 시간', () {
      expect(formatWorked(290), '4시간 50분');
      expect(formatWorked(240), '4시간');
      expect(formatWorked(35), '35분');
      expect(formatWorked(0), '0분');
      expect(formatWorked(null), '');
    });

    test('구간 글자', () {
      final ps = [
        const AttendancePeriod(inTime: '07:44', outTime: '10:01'),
        const AttendancePeriod(inTime: '15:20'),
      ];
      expect(periodsText(ps), '07:44–10:01 · 15:20–');
      expect(spanText('08:02', '17:40'), '08:02 – 17:40');
      expect(spanText('08:19', null), '08:19 –');
    });

    test('날짜 글자와 이동', () {
      expect(dateLabelOf('2026-12-11'), '12월 11일 (금)');
      expect(dayWeekdayLabel('2026-12-04'), '4 (금)');
      expect(shiftDateKey('2026-12-01', -1), '2026-11-30');
      expect(shiftDateKey('2026-12-31', 1), '2027-01-01');
    });

    test('서울 날짜 — 기기 시간대와 상관없이 UTC에 9시간', () {
      // 12/10 16:00 UTC = 12/11 01:00 서울
      expect(seoulTodayKey(DateTime.utc(2026, 12, 10, 16)), '2026-12-11');
      expect(seoulTodayKey(DateTime.utc(2026, 12, 10, 14)), '2026-12-10');
    });

    test('어르신 댁 장소 줄', () {
      expect(
        placeSummary(
          inMethod: 'HOME',
          inElderName: '김순자',
          outMethod: 'HOME',
          outElderName: '이정자',
        ),
        '어르신 댁 김순자 → 이정자',
      );
      expect(
        placeSummary(inMethod: 'HOME', inElderName: '최옥자', open: true),
        '어르신 댁 최옥자',
      );
      expect(
        placeSummary(inMethod: 'QR', outMethod: 'HOME', outElderName: '이정자'),
        '이정자 어르신 댁에서 퇴근',
      );
      expect(placeSummary(inMethod: 'QR', outMethod: 'QR'), isNull);
    });
  });

  group('퇴근 안 찍음', () {
    test('지난 날 + 출근 있음 + 마지막 구간 퇴근 없음', () {
      bool m(
        String date, {
        bool inn = true,
        List<AttendancePeriod> ps = const [],
        String? out,
      }) => isMissedCheckout(
        date: date,
        todayKey: '2026-12-11',
        hasCheckedIn: inn,
        periods: ps,
        checkOutTime: out,
      );
      expect(m('2026-12-10'), isTrue);
      expect(m('2026-12-11'), isFalse, reason: '오늘은 근무 중');
      expect(m('2026-12-10', out: '17:00'), isFalse);
      expect(m('2026-12-10', inn: false), isFalse);
      expect(
        m(
          '2026-12-10',
          ps: [
            const AttendancePeriod(inTime: '07:00', outTime: '10:00'),
            const AttendancePeriod(inTime: '15:00'),
          ],
        ),
        isTrue,
      );
      // periods가 있으면 요약 퇴근 시각이 아니라 마지막 구간을 본다
      expect(
        m(
          '2026-12-10',
          out: '10:00',
          ps: [
            const AttendancePeriod(inTime: '07:00', outTime: '10:00'),
            const AttendancePeriod(inTime: '15:00'),
          ],
        ),
        isTrue,
      );
    });

    test('상태 순서', () {
      const today = '2026-12-11';
      AttendanceStatus s(AttendanceRow r, String date) =>
          statusOfRow(r, date: date, todayKey: today);
      expect(s(_row('가', vacation: '연차'), today), AttendanceStatus.vacation);
      // 출근 기록이 있으면 휴가보다 기록
      expect(
        s(_row('나', vacation: '반차', inT: '09:00', outT: '13:00'), today),
        AttendanceStatus.done,
      );
      expect(s(_row('다', inT: '09:00'), today), AttendanceStatus.working);
      expect(s(_row('다', inT: '09:00'), '2026-12-10'), AttendanceStatus.missed);
      expect(s(_row('라'), today), AttendanceStatus.notYet);
      expect(statusWord(AttendanceStatus.notYet, isPast: true), '기록 없음');
      expect(statusWord(AttendanceStatus.notYet, isPast: false), '아직');
    });
  });

  group('걸러 보기', () {
    final rows = [
      _row('a', inT: '08:00', outT: '17:00'),
      _row('b', inT: '08:00'),
      _row('c', inT: '08:00'),
      _row('d'),
      _row('e', vacation: '연차'),
    ];

    test('오늘 — 근무 중 2, 퇴근 안 찍음 0', () {
      final c = countRows(rows, date: '2026-12-11', todayKey: '2026-12-11');
      expect(
        (c.all, c.working, c.done, c.notYet, c.vacation, c.missed),
        (5, 2, 1, 1, 1, 0),
      );
      expect(visibleFilters(c, isPast: false).first, AttendanceFilter.all);
    });

    test('지난 날 — 퇴근 안 찍음 2가 맨 앞', () {
      final c = countRows(rows, date: '2026-12-10', todayKey: '2026-12-11');
      expect((c.missed, c.working), (2, 0));
      final f = visibleFilters(c, isPast: true);
      expect(f.first, AttendanceFilter.missed);
      expect(filterLabel(AttendanceFilter.notYet, isPast: true), '기록 없음');
      final only = filterRows(
        rows,
        AttendanceFilter.missed,
        date: '2026-12-10',
        todayKey: '2026-12-11',
      );
      expect(only.map((r) => r.name), ['b', 'c']);
      // 휴무자(e)가 맨 위, 나머지는 원래 순서
      expect(
        filterRows(
          rows,
          AttendanceFilter.all,
          date: '2026-12-10',
          todayKey: '2026-12-11',
        ).map((r) => r.name),
        ['e', 'a', 'b', 'c', 'd'],
      );
    });

    test('휴무자를 맨 위로 — 하루 쉰 사람 → 반차로 출근한 사람 → 나머지(2026-12-18)', () {
      final list = [
        _row('가', inT: '08:00'),
        _row('나', inT: '13:00', vacation: '반차'),
        _row('다'),
        _row('라', vacation: '연차'),
        _row('마', vacation: '연차'),
      ];
      expect(vacationFirst(list).map((r) => r.name), ['라', '마', '나', '가', '다']);
      expect(
        filterRows(
          list,
          AttendanceFilter.working,
          date: '2026-12-11',
          todayKey: '2026-12-11',
        ).map((r) => r.name),
        ['나', '가'],
      );
      expect(list.first.name, '가', reason: '원래 목록은 그대로');
    });

    test('정렬 고르기 — 이름순·출근 시각순, 모르는 값은 휴무자 먼저(2026-12-19)', () {
      final list = [
        _row('최', inT: '09:10'),
        _row('가', vacation: '연차'),
        _row('박', inT: '08:30'),
        _row('이'),
      ];
      expect(sortRows(list, AttendanceSort.name).map((r) => r.name), [
        '가',
        '박',
        '이',
        '최',
      ]);
      expect(
        sortRows(list, AttendanceSort.time).map((r) => r.name),
        ['박', '최', '가', '이'],
        reason: '출근 없는 사람은 맨 아래, 그 안은 이름순',
      );
      expect(sortRows(list, AttendanceSort.vacation).map((r) => r.name), [
        '가',
        '최',
        '박',
        '이',
      ]);
      expect(parseSort('name'), AttendanceSort.name);
      expect(parseSort('time'), AttendanceSort.time);
      expect(parseSort('엉뚱'), AttendanceSort.vacation);
      expect(parseSort(null), AttendanceSort.vacation);
      expect(
        filterRows(
          list,
          AttendanceFilter.all,
          date: '2026-12-11',
          todayKey: '2026-12-11',
          sort: AttendanceSort.name,
        ).map((r) => r.name),
        ['가', '박', '이', '최'],
      );
    });

    test('서버가 준 휴게·마감을 읽는다', () {
      final r = AttendanceRow.fromJson({
        'name': '김',
        'workedMinutes': 493,
        'breakMinutes': 60,
        'closed': true,
        'closedBy': '원장',
      });
      expect(r.breakMinutes, 60);
      expect(r.closed, isTrue);
      expect(r.closedBy, '원장');
      final old = AttendanceRow.fromJson({'name': '박'});
      expect(old.breakMinutes, isNull);
      expect(old.closed, isFalse);
    });

    test('0이면 퇴근 안 찍음 칩이 없다', () {
      final c = countRows(
        [_row('a', inT: '8:00', outT: '9:00')],
        date: '2026-12-10',
        todayKey: '2026-12-11',
      );
      expect(
        visibleFilters(c, isPast: true),
        isNot(contains(AttendanceFilter.missed)),
      );
    });
  });

  group('인정 안 된 시도 묶기', () {
    test('한 사람 한 줄 — 시각 범위·거리 범위', () {
      final scans = [
        for (var i = 0; i < 9; i++)
          _scan(
            '이수아',
            '08:${(14 - i).toString().padLeft(2, '0')}',
            d: 182 + i * 10,
            method: 'HOME',
            elder: '김순자',
            personId: '9',
          ),
        _scan('오지환', '07:45', result: 'LOW_ACCURACY', personId: '5'),
        _scan('박예린', '08:17', d: 85, personId: '7'),
      ];
      final rows = [
        _row('이수아', personId: '9'),
        _row('오지환', personId: '5', inT: '07:46'),
        _row('박예린', personId: '7'),
      ];
      final g = groupRejected(scans, rows);
      expect(g.length, 3);
      expect(g.first.name, '이수아');
      expect(g.first.count, 9);
      expect(g.first.timeText, '08:06~08:14');
      expect(g.first.reason, '김순자 어르신 댁에서 182~262m');
      expect(g[1].name, '오지환');
      expect(g[1].timeText, '07:45');
      expect(g[1].reason, '위치 부정확');
      expect(g[2].reason, '센터 밖 85m');
      expect(rejectedHeader(g), '인정 안 된 시도 · 3명 11번');
      // 출근 기록이 없는 사람만 '시간 넣기'
      expect(g[0].canAddTime, isTrue);
      expect(g[1].canAddTime, isFalse);
    });

    test('거리 하나면 "d m", 여러 종류면 가장 많은 것 + 외 N번', () {
      final scans = [
        _scan(
          '가',
          '08:00',
          d: 120,
          method: 'HOME',
          elder: '이정자',
          personId: '1',
        ),
        _scan(
          '가',
          '08:05',
          d: 120,
          method: 'HOME',
          elder: '이정자',
          personId: '1',
        ),
        _scan('가', '08:09', result: 'LOW_ACCURACY', personId: '1'),
      ];
      final g = groupRejected(scans, const []).single;
      expect(g.reason, '이정자 어르신 댁에서 120m 외 1번');
      expect(g.canAddTime, isFalse, reason: '줄을 못 찾으면 시간 넣기 없음');
    });

    test('personId가 없으면 이름으로 묶고 이름으로 줄을 찾는다', () {
      final scans = [_scan('가', '08:00', d: 90), _scan('가', '08:30', d: 300)];
      final rows = [_row('가')];
      final g = groupRejected(scans, rows).single;
      expect(g.count, 2);
      expect(g.reason, '센터 밖 90~300m');
      expect(g.canAddTime, isTrue);
      expect(rejectedCountFor(rows.first, scans), 2);
    });

    test('1km 넘으면 km로', () {
      final g = groupRejected([
        _scan('가', '08:00', d: 900),
        _scan('가', '08:01', d: 1500),
      ], const []).single;
      expect(g.reason, '센터 밖 900m~1.5km');
    });
  });

  group('고치기 시트', () {
    test('검사 — 빈 줄은 빼고, 퇴근이 빠르거나 겹치면 경고', () {
      final ok = checkEditPeriods(const [
        EditPeriod(inTime: '08:00', outTime: '10:00'),
        EditPeriod(),
        EditPeriod(inTime: '16:00', outTime: '17:50'),
      ]);
      expect(ok.value.length, 2);
      expect(ok.hasWarning, isFalse);
      final rev = checkEditPeriods(const [
        EditPeriod(inTime: '18:00', outTime: '09:00'),
      ]);
      expect(rev.reversed, [0]);
      final ov = checkEditPeriods(const [
        EditPeriod(inTime: '08:00', outTime: '12:00'),
        EditPeriod(inTime: '11:00', outTime: '13:00'),
      ]);
      expect(ov.overlap, [1]);
      expect(editWarnings(ov).single, startsWith('2번째 근무: '));
    });

    test('처음 줄 — 구간이 없으면 첫 출근·마지막 퇴근 하나, 기록 없으면 빈 줄', () {
      expect(editablePeriods(const [], '09:00', null).single.inTime, '09:00');
      expect(editablePeriods(const [], null, null).single.isBlank, isTrue);
      expect(
        editablePeriods(
          const [
            AttendancePeriod(inTime: '07:00', outTime: '10:00'),
            AttendancePeriod(inTime: '15:00'),
          ],
          '07:00',
          null,
        ).map((p) => p.outTime),
        ['10:00', ''],
      );
    });

    test('본문 — 구간 + 첫 출근/마지막 퇴근, 열린 구간이면 퇴근 null', () {
      final b = buildEditBody(
        personId: '21',
        date: '2026-12-10',
        periods: const [
          EditPeriod(inTime: '07:46', outTime: '10:01'),
          EditPeriod(inTime: '15:20', outTime: '17:55'),
        ],
        note: '전화 옴',
      );
      expect(b['personId'], '21');
      expect(b['checkInTime'], '07:46');
      expect(b['checkOutTime'], '17:55');
      expect(b['note'], '전화 옴');
      expect((b['periods'] as List).length, 2);
      final open = buildEditBody(
        memberId: '21',
        date: '2026-12-10',
        periods: const [
          EditPeriod(inTime: '07:46'),
          EditPeriod(),
        ],
      );
      expect(open['memberId'], 21);
      expect(open['checkOutTime'], isNull);
      expect(open.containsKey('note'), isFalse, reason: '메모는 건드리지 않으면 보내지 않는다');
      expect((open['periods'] as List).length, 1);
    });
  });

  group('한 달·내 기록', () {
    test('요약 — 일한 날은 출근 기록이 있는 날, 휴가만 있는 날은 안 센다', () {
      final days = [
        const MonthDay(
          date: '2026-12-09',
          inTime: '08:00',
          outTime: '17:00',
          workedMinutes: 540,
        ),
        const MonthDay(
          date: '2026-12-10',
          inTime: '07:46',
          workedMinutes: null,
        ),
        const MonthDay(date: '2026-12-08', vacation: '연차'),
        const MonthDay(date: '2026-12-11', inTime: '07:46'),
      ];
      final s = summarizeMonth(days, todayKey: '2026-12-11');
      expect((s.days, s.minutes, s.missed), (3, 540, 1));
    });

    test('내 기록 안내 — 한 날이면 날짜, 여러 날이면 개수', () {
      expect(missedNotice(const []), isNull);
      expect(missedNotice(['2026-12-09'])!.title, '12월 9일 퇴근이 안 찍혔어요');
      expect(
        missedNotice(['2026-12-09'])!.body,
        '관리자에게 퇴근 시간을 알려 주면 고쳐 줄 수 있어요.',
      );
      expect(
        missedNotice(['2026-12-03', '2026-12-09'])!.title,
        '퇴근이 안 찍힌 날이 2일 있어요',
      );
    });

    test('옛 서버 — periods 없이도 한 구간으로', () {
      final d = MonthDay.fromJson('2026-12-02', {
        'in': '08:05',
        'out': '17:38',
      });
      expect(d.effectivePeriods.single.outTime, '17:38');
      expect(d.hasRecord, isTrue);
      final v = MonthDay.fromJson('2026-12-03', {
        'vacation': '연차',
        'periods': [],
      });
      expect(v.hasRecord, isFalse);
      expect(v.vacation, '연차');
    });

    test('월간 응답 — 사람 찾기', () {
      final m = AttendanceMonthly.fromJson({
        'month': '2026-12',
        'members': [
          {
            'memberId': 21,
            'personId': '21',
            'name': '오지환',
            'days': {
              '2026-12-01': {
                'in': '07:46',
                'out': '17:56',
                'workedMinutes': 570,
                'note': '메모',
              },
            },
          },
        ],
      });
      final p = m.find('21')!;
      expect(p.days['2026-12-01']!.note, '메모');
      expect(m.find('99'), isNull);
    });
  });

  group('Gemini 리뷰 보완', () {
    test('동명이인 — ID로만 찾고, 그 달에 없으면 이름이 같아도 비워 둔다', () {
      final monthly = AttendanceMonthly.fromJson({
        'month': '2026-11',
        'members': [
          {'memberId': '5', 'name': '김민수'},
        ],
      });
      // 12월에 보던 김민수(7번)는 11월엔 없고, 이름만 같은 5번이 있다
      expect(findMonthMember(monthly, '7', '김민수'), isNull);
      expect(findMonthMember(monthly, '5', '김민수')!.memberId, '5');
    });

    test('옛 응답(ID 없음)이면 이름으로 맞춘다 — 같은 이름이 둘이면 맞추지 않는다', () {
      final one = AttendanceMonthly.fromJson({
        'members': [
          {'name': '김민수'},
        ],
      });
      expect(findMonthMember(one, '김민수', '김민수'), isNotNull);
      final two = AttendanceMonthly.fromJson({
        'members': [
          {'name': '김민수'},
          {'name': '김민수'},
        ],
      });
      expect(findMonthMember(two, '김민수', '김민수'), isNull);
    });

    test('근무 분 — 서버 값이 없으면 구간에서 계산, 열린 구간은 빼고, 없으면 null', () {
      const ps = [
        AttendancePeriod(inTime: '09:00', outTime: '12:30'),
        AttendancePeriod(inTime: '13:30', outTime: '18:00'),
        AttendancePeriod(inTime: '19:00'),
      ];
      expect(minutesOfPeriods(ps), 8 * 60);
      expect(workedOr(null, ps), 480);
      expect(workedOr(35, ps), 35);
      expect(
        minutesOfPeriods(const [AttendancePeriod(inTime: '09:00')]),
        isNull,
      );
      expect(workedOr(null, const []), isNull);
    });

    test('formatWorked(null)은 빈 글자 — 호출하는 쪽이 대신 글자를 쓴다', () {
      expect(formatWorked(null), '');
      expect(formatWorked(0), '0분');
    });

    test('시계 값 범위 — 24:00·60분은 거른다', () {
      expect(isValidClock('09:05'), isTrue);
      expect(isValidClock('23:59'), isTrue);
      expect(isValidClock('24:00'), isFalse);
      expect(isValidClock('12:60'), isFalse);
      expect(isValidClock(''), isFalse);
    });

    test('고치기 검증 — 경고 줄 번호는 빈 줄을 세어 처음 번호 그대로', () {
      final c = checkEditPeriods(const [
        EditPeriod(inTime: '09:00', outTime: '12:00'),
        EditPeriod(), // 빈 줄
        EditPeriod(inTime: '11:00', outTime: '13:00'), // 3번째, 앞 구간과 겹침
      ]);
      expect(c.overlap, [2]);
      expect(editWarnings(c).single, startsWith('3번째 근무: '));
    });

    test('출근 없이 퇴근만 있으면 저장을 막고 안내한다', () {
      final c = checkEditPeriods(const [EditPeriod(outTime: '18:00')]);
      expect(c.canSave, isFalse);
      expect(c.missingIn, [0]);
      expect(editWarnings(c).single, contains('출근 시간을 넣어 주세요'));
      expect(
        checkEditPeriods(const [EditPeriod(inTime: '09:00')]).canSave,
        isTrue,
      );
    });

    test('월 요약 — 서버 분이 없는 옛 응답도 구간에서 센다', () {
      final s = summarizeMonth([
        MonthDay(date: '2026-12-01', inTime: '09:00', outTime: '10:30'),
      ], todayKey: '2026-12-13');
      expect(s.minutes, 90);
    });
  });
}
