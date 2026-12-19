import '../models/attendance.dart';
import 'attendance_qr.dart';

/// 출퇴근 현황(관리자)·내 기록의 순수 규칙 — 화면과 떨어뜨려 둬서 위젯 없이 시험한다.
/// 웹(attendanceDisplay.ts)과 같은 규칙·같은 글이다(CONTRACT.md "공통 규칙").

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

String _two(int n) => n.toString().padLeft(2, '0');

/// "YYYY-MM-DD"
String dateKeyOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// "YYYY-MM"
String monthKeyOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}';

/// 지금의 서울 날짜 — 기기 시간대와 상관없이 서버가 쓰는 날짜와 맞춘다.
String seoulTodayKey([DateTime? now]) {
  final utc = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 9));
  return dateKeyOf(DateTime(utc.year, utc.month, utc.day));
}

DateTime? parseDateKey(String key) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
  if (m == null) return null;
  return DateTime(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
  );
}

/// 하루를 앞뒤로 — 서머타임 없는 달력 계산(날짜만 더한다)
String shiftDateKey(String key, int days) {
  final d = parseDateKey(key);
  if (d == null) return key;
  return dateKeyOf(DateTime(d.year, d.month, d.day + days));
}

/// "2026-12-11" → "12월 11일 (금)"
String dateLabelOf(String key) {
  final d = parseDateKey(key);
  if (d == null) return key;
  return '${d.month}월 ${d.day}일 (${_weekdays[d.weekday - 1]})';
}

/// "2026-12-11" → "11 (금)" — 한 달 줄 앞머리
String dayWeekdayLabel(String key) {
  final d = parseDateKey(key);
  if (d == null) return key;
  return '${d.day} (${_weekdays[d.weekday - 1]})';
}

/// 일한 분 → "4시간 50분" · "4시간" · "35분". 값이 없으면 ''
String formatWorked(int? minutes) {
  if (minutes == null || minutes < 0) return '';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m분';
  return m == 0 ? '$h시간' : '$h시간 $m분';
}

int? _clockMinutes(String? hhmm) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm ?? '');
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// 구간들에서 일한 분 — 출근·퇴근이 다 있는 구간만 더한다. 그런 구간이 없으면 null.
int? minutesOfPeriods(List<AttendancePeriod> periods) {
  int? sum;
  for (final p in periods) {
    final a = _clockMinutes(p.inTime);
    final b = _clockMinutes(p.outTime);
    if (a == null || b == null || b < a) continue;
    sum = (sum ?? 0) + (b - a);
  }
  return sum;
}

/// 서버가 준 근무 분(옛 응답엔 없다) → 없으면 구간에서 계산 → 그래도 없으면 null
int? workedOr(int? worked, List<AttendancePeriod> periods) =>
    worked ?? minutesOfPeriods(periods);

/// 구간 한 줄 — "07:44–10:01", 근무 중이면 "15:20–"
String periodText(AttendancePeriod p) => '${p.inTime ?? ''}–${p.outTime ?? ''}';

/// 구간들 — "07:44–10:01 · 15:20–"
String periodsText(List<AttendancePeriod> periods) =>
    periods.map(periodText).join(' · ');

/// 한 구간짜리 줄 — "08:02 – 17:40" · 근무 중 "08:19 –"
String spanText(String? inTime, String? outTime) =>
    outTime == null ? '${inTime ?? ''} –' : '${inTime ?? ''} – $outTime';

// ── 상태 ──

enum AttendanceStatus { vacation, missed, working, done, notYet }

/// 마지막 구간에 퇴근이 없는지 — periods가 있으면 마지막 구간, 없으면 요약 퇴근 시각
bool lastOutMissing(List<AttendancePeriod> periods, String? checkOutTime) =>
    periods.isNotEmpty ? periods.last.outTime == null : checkOutTime == null;

/// "퇴근 안 찍음" — 보고 있는 날이 오늘(서울)보다 앞이고, 출근이 있고, 마지막 구간에 퇴근이 없을 때.
/// 오늘은 '근무 중'이다.
bool isMissedCheckout({
  required String date,
  required String todayKey,
  required bool hasCheckedIn,
  required List<AttendancePeriod> periods,
  required String? checkOutTime,
}) {
  if (!hasCheckedIn) return false;
  if (date.compareTo(todayKey) >= 0) return false;
  return lastOutMissing(periods, checkOutTime);
}

/// 상태 순서: 휴가(출근 없을 때) > 퇴근 안 찍음 > 근무 중 > 퇴근 > 아직(지난 날은 '기록 없음')
AttendanceStatus statusOfRow(
  AttendanceRow r, {
  required String date,
  required String todayKey,
}) {
  if (r.vacation != null && !r.hasCheckedIn) return AttendanceStatus.vacation;
  if (isMissedCheckout(
    date: date,
    todayKey: todayKey,
    hasCheckedIn: r.hasCheckedIn,
    periods: r.periods,
    checkOutTime: r.checkOutTime,
  )) {
    return AttendanceStatus.missed;
  }
  if (r.hasCheckedIn) {
    return lastOutMissing(r.periods, r.checkOutTime)
        ? AttendanceStatus.working
        : AttendanceStatus.done;
  }
  return AttendanceStatus.notYet;
}

/// 사람 줄 오른쪽 위 한 단어
String statusWord(
  AttendanceStatus s, {
  String? vacation,
  required bool isPast,
}) {
  switch (s) {
    case AttendanceStatus.vacation:
      return vacation ?? '휴무';
    case AttendanceStatus.missed:
      return '퇴근 안 찍음';
    case AttendanceStatus.working:
      return '근무 중';
    case AttendanceStatus.done:
      return '퇴근';
    case AttendanceStatus.notYet:
      return isPast ? '기록 없음' : '아직';
  }
}

// ── 걸러 보기 ──

enum AttendanceFilter { all, missed, working, done, notYet, vacation }

class AttendanceFilterCounts {
  const AttendanceFilterCounts({
    this.all = 0,
    this.missed = 0,
    this.working = 0,
    this.done = 0,
    this.notYet = 0,
    this.vacation = 0,
  });

  final int all;
  final int missed;
  final int working;
  final int done;
  final int notYet;
  final int vacation;

  int of(AttendanceFilter f) => switch (f) {
    AttendanceFilter.all => all,
    AttendanceFilter.missed => missed,
    AttendanceFilter.working => working,
    AttendanceFilter.done => done,
    AttendanceFilter.notYet => notYet,
    AttendanceFilter.vacation => vacation,
  };
}

/// 숫자는 서버 counts가 아니라 rows에서 센다.
AttendanceFilterCounts countRows(
  List<AttendanceRow> rows, {
  required String date,
  required String todayKey,
}) {
  var missed = 0, working = 0, done = 0, notYet = 0, vacation = 0;
  for (final r in rows) {
    switch (statusOfRow(r, date: date, todayKey: todayKey)) {
      case AttendanceStatus.missed:
        missed++;
      case AttendanceStatus.working:
        working++;
      case AttendanceStatus.done:
        done++;
      case AttendanceStatus.notYet:
        notYet++;
      case AttendanceStatus.vacation:
        vacation++;
    }
  }
  return AttendanceFilterCounts(
    all: rows.length,
    missed: missed,
    working: working,
    done: done,
    notYet: notYet,
    vacation: vacation,
  );
}

bool _matchesFilter(AttendanceStatus s, AttendanceFilter f) => switch (f) {
  AttendanceFilter.all => true,
  AttendanceFilter.missed => s == AttendanceStatus.missed,
  AttendanceFilter.working => s == AttendanceStatus.working,
  AttendanceFilter.done => s == AttendanceStatus.done,
  AttendanceFilter.notYet => s == AttendanceStatus.notYet,
  AttendanceFilter.vacation => s == AttendanceStatus.vacation,
};

List<AttendanceRow> filterRows(
  List<AttendanceRow> rows,
  AttendanceFilter filter, {
  required String date,
  required String todayKey,
  AttendanceSort sort = AttendanceSort.vacation,
}) {
  final picked = filter == AttendanceFilter.all
      ? rows
      : [
          for (final r in rows)
            if (_matchesFilter(
              statusOfRow(r, date: date, todayKey: todayKey),
              filter,
            ))
              r,
        ];
  return sortRows(picked, sort);
}

/// 줄 정렬 — 휴무자 먼저(기본) · 이름순 · 출근 시각순. 웹 attendanceView.ts `sortRows`와 같은 규칙.
enum AttendanceSort { vacation, name, time }

/// 고른 정렬을 기기에 기억하는 열쇠
const attendanceSortKey = 'attend_day_sort';

String sortLabel(AttendanceSort s) => switch (s) {
  AttendanceSort.vacation => '휴무자 먼저',
  AttendanceSort.name => '이름순',
  AttendanceSort.time => '출근 시각순',
};

/// 기억해 둔 값 → 정렬 (모르는 값은 기본 '휴무자 먼저')
AttendanceSort parseSort(String? v) => switch (v) {
  'name' => AttendanceSort.name,
  'time' => AttendanceSort.time,
  _ => AttendanceSort.vacation,
};

List<AttendanceRow> sortRows(List<AttendanceRow> rows, AttendanceSort sort) {
  switch (sort) {
    case AttendanceSort.vacation:
      return vacationFirst(rows);
    case AttendanceSort.name:
      return [...rows]..sort((a, b) => a.name.compareTo(b.name));
    case AttendanceSort.time:
      String? firstIn(AttendanceRow r) =>
          r.periods.isNotEmpty ? r.periods.first.inTime : r.checkInTime;
      return [...rows]..sort((a, b) {
        final ta = firstIn(a);
        final tb = firstIn(b);
        if (ta == null && tb == null) return a.name.compareTo(b.name);
        if (ta == null) return 1;
        if (tb == null) return -1;
        final k = ta.compareTo(tb);
        return k != 0 ? k : a.name.compareTo(b.name);
      });
  }
}

/// 휴무자를 맨 위로 — 2026-12-18 숲속 원장 "출퇴근 볼 때 휴무자들 위로". 하루 쉰 사람(출근 없음) →
/// 반차 등 휴무가 있으면서 출근한 사람 → 나머지. 같은 무리 안은 서버 순서(관리자 먼저·이름순) 그대로.
/// 웹 attendanceView.ts `vacationFirst`와 같은 규칙.
List<AttendanceRow> vacationFirst(List<AttendanceRow> rows) {
  int rank(AttendanceRow r) => r.vacation == null
      ? 2
      : r.hasCheckedIn
      ? 1
      : 0;
  final indexed = [for (var i = 0; i < rows.length; i++) (i, rows[i])];
  indexed.sort((a, b) {
    final k = rank(a.$2).compareTo(rank(b.$2));
    return k != 0 ? k : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// 칩 줄에 보일 칸들 — 지난 날에 '퇴근 안 찍음'이 1 이상이면 맨 앞에 강조해 둔다. 오늘은 숨긴다.
List<AttendanceFilter> visibleFilters(
  AttendanceFilterCounts counts, {
  required bool isPast,
}) => [
  if (isPast && counts.missed > 0) AttendanceFilter.missed,
  AttendanceFilter.all,
  AttendanceFilter.working,
  AttendanceFilter.done,
  AttendanceFilter.notYet,
  AttendanceFilter.vacation,
];

String filterLabel(AttendanceFilter f, {required bool isPast}) => switch (f) {
  AttendanceFilter.all => '전체',
  AttendanceFilter.missed => '퇴근 안 찍음',
  AttendanceFilter.working => '근무 중',
  AttendanceFilter.done => '퇴근',
  AttendanceFilter.notYet => isPast ? '기록 없음' : '아직',
  AttendanceFilter.vacation => '휴무',
};

// ── 장소 ──

/// "어르신 댁 김순자 → 박말순" — 어르신 댁(HOME)으로 찍은 쪽만. 둘 다 아니면 null.
/// 출근만 어르신 댁이고 퇴근이 다른 방식이면 "김순자 어르신 댁에서 출근", 퇴근만이면 "… 어르신 댁에서 퇴근"(2026-12-18 단어 정리).
/// 아직 퇴근 전이면 접두어 없이 "어르신 댁 …".
String? placeSummary({
  String? inMethod,
  String? inPlace,
  String? inElderName,
  String? outMethod,
  String? outPlace,
  String? outElderName,
  bool open = false,
}) {
  final a = homePlaceLabel(inMethod, inPlace, inElderName);
  final b = homePlaceLabel(outMethod, outPlace, outElderName);
  if (a == null && b == null) return null;
  String name(String? label) =>
      label == '어르신 댁' ? '' : label!.substring('어르신 댁 · '.length);
  if (a != null && b != null) {
    final an = name(a);
    final bn = name(b);
    if (an.isEmpty || bn.isEmpty || an == bn) {
      return '어르신 댁${an.isEmpty ? (bn.isEmpty ? '' : ' $bn') : ' $an'}';
    }
    return '어르신 댁 $an → $bn';
  }
  if (a != null) {
    final an = name(a);
    if (open) return '어르신 댁${an.isEmpty ? '' : ' $an'}';
    return '${an.isEmpty ? '' : '$an '}어르신 댁에서 출근';
  }
  final bn = name(b);
  return '${bn.isEmpty ? '' : '$bn '}어르신 댁에서 퇴근';
}

// ── 인정 안 된 시도 묶기 ──

class RejectedGroup {
  const RejectedGroup({
    required this.key,
    required this.name,
    required this.count,
    required this.timeText,
    required this.reason,
    this.row,
  });

  /// personId(없으면 이름)
  final String key;
  final String name;
  final int count;

  /// "07:58~08:14" — 한 번이면 그 시각 하나
  final String timeText;

  /// "김순자 어르신 댁에서 182~262m" · "센터 밖 85m" · "위치 부정확"
  final String reason;

  /// 그 사람이 그날 출근 기록이 **없으면** 그 줄(시간 넣기용), 있거나 줄을 못 찾으면 null
  final AttendanceRow? row;

  bool get canAddTime => row != null;
}

String _distanceRange(List<int> ds) {
  if (ds.isEmpty) return '';
  final lo = ds.reduce((a, b) => a < b ? a : b);
  final hi = ds.reduce((a, b) => a > b ? a : b);
  if (lo == hi) return distanceLabel(lo);
  if (hi >= 1000) return '${distanceLabel(lo)}~${distanceLabel(hi)}';
  return '$lo~${hi}m';
}

String _kindOf(RejectedScan s) => '${s.code.name}/${s.isHome ? 'HOME' : 'QR'}';

String _reasonOf(List<RejectedScan> same) {
  final first = same.first;
  final ds = [
    for (final s in same)
      if (s.distanceM != null) s.distanceM!,
  ];
  final range = _distanceRange(ds);
  switch (first.code) {
    case QrCheckCode.outOfRange:
      if (first.isHome) {
        final elder = same
            .map((s) => s.elderName)
            .whereType<String>()
            .firstOrNull;
        final head = elder == null ? '어르신 댁에서' : '$elder 어르신 댁에서';
        return range.isEmpty ? head : '$head $range';
      }
      return range.isEmpty ? '센터 밖' : '센터 밖 $range';
    case QrCheckCode.lowAccuracy:
      return '위치 부정확';
    case QrCheckCode.badQr:
      return '잘못된 QR';
    case QrCheckCode.siteNotSet:
      return '센터 위치 없음';
    default:
      return '인정 안 됨';
  }
}

bool _sameDay(RejectedScan s, AttendanceRow r) {
  if (s.personId != null && r.personId != null) return s.personId == r.personId;
  return s.memberName == r.name;
}

/// 같은 사람(personId, 없으면 이름)끼리 한 줄로 — 많은 사람이 위(같으면 먼저 온 순).
List<RejectedGroup> groupRejected(
  List<RejectedScan> scans,
  List<AttendanceRow> rows,
) {
  final order = <String>[];
  final byKey = <String, List<RejectedScan>>{};
  for (final s in scans) {
    final key = s.personId ?? s.memberName;
    (byKey[key] ??= []).add(s);
    if (!order.contains(key)) order.add(key);
  }
  final groups = <RejectedGroup>[];
  for (final key in order) {
    final list = byKey[key]!;
    // 가장 흔한 종류(같으면 먼저 나온 것)
    final kinds = <String, List<RejectedScan>>{};
    for (final s in list) {
      (kinds[_kindOf(s)] ??= []).add(s);
    }
    List<RejectedScan> top = kinds.values.first;
    for (final k in kinds.values) {
      if (k.length > top.length) top = k;
    }
    final other = list.length - top.length;
    final reason = _reasonOf(top) + (other > 0 ? ' 외 $other번' : '');
    final times = [
      for (final s in list)
        if (s.time != null) s.time!,
    ]..sort();
    final timeText = times.isEmpty
        ? ''
        : (times.first == times.last
              ? times.first
              : '${times.first}~${times.last}');
    AttendanceRow? match;
    for (final r in rows) {
      if (_sameDay(list.first, r)) {
        match = r;
        break;
      }
    }
    groups.add(
      RejectedGroup(
        key: key,
        name: list.first.memberName,
        count: list.length,
        timeText: timeText,
        reason: reason,
        row: match != null && !match.hasCheckedIn ? match : null,
      ),
    );
  }
  // 많은 사람이 위 — 정렬은 안정적이어야 하므로 인덱스를 함께 본다
  final indexed = [for (var i = 0; i < groups.length; i++) (i, groups[i])];
  indexed.sort((a, b) {
    final c = b.$2.count.compareTo(a.$2.count);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// "인정 안 된 시도 · 3명 11번"
String rejectedHeader(List<RejectedGroup> groups) {
  final total = groups.fold<int>(0, (a, g) => a + g.count);
  return '인정 안 된 시도 · ${groups.length}명 $total번';
}

/// 그 줄(사람)의 시도 횟수 — 출근 기록이 없는 사람 줄에 "인정 안 된 시도 N번"
int rejectedCountFor(AttendanceRow r, List<RejectedScan> scans) {
  var n = 0;
  for (final s in scans) {
    if (_sameDay(s, r)) n++;
  }
  return n;
}

// ── 고치기 시트 ──

/// 고치기 시트 한 줄 — 칸이 비면 ''
class EditPeriod {
  const EditPeriod({this.inTime = '', this.outTime = ''});
  final String inTime;
  final String outTime;

  EditPeriod copyWith({String? inTime, String? outTime}) => EditPeriod(
    inTime: inTime ?? this.inTime,
    outTime: outTime ?? this.outTime,
  );

  bool get isBlank => inTime.isEmpty && outTime.isEmpty;
}

/// 하루 구간 최대
const int maxEditPeriods = 10;

/// 시트에 먼저 보일 줄들. 구간을 모르는(옛 서버) 날은 첫 출근·마지막 퇴근 하나, 기록이 없으면 빈 줄 하나.
List<EditPeriod> editablePeriods(
  List<AttendancePeriod> periods,
  String? checkIn,
  String? checkOut,
) {
  if (periods.isNotEmpty) {
    return [
      for (final p in periods)
        EditPeriod(inTime: p.inTime ?? '', outTime: p.outTime ?? ''),
    ];
  }
  return [EditPeriod(inTime: checkIn ?? '', outTime: checkOut ?? '')];
}

class EditCheck {
  const EditCheck({
    required this.value,
    required this.reversed,
    required this.overlap,
    required this.missingIn,
  });

  /// 빈 줄을 뺀 줄들
  final List<EditPeriod> value;

  /// 퇴근이 출근보다 빠른 줄(처음 줄 번호 기준, 0부터)
  final List<int> reversed;

  /// 앞 구간의 퇴근보다 출근이 이른 줄(처음 줄 번호 기준)
  final List<int> overlap;

  /// 퇴근만 있고 출근이 빈 줄(처음 줄 번호 기준) — 저장할 수 없다
  final List<int> missingIn;

  bool get hasWarning => reversed.isNotEmpty || overlap.isNotEmpty;
  bool get isEmpty => value.isEmpty;
  bool get canSave => missingIn.isEmpty;
}

/// "HH:mm"이 시계에 넣을 수 있는 값인지(0:00~23:59)
bool isValidClock(String s) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s);
  if (m == null) return false;
  return int.parse(m.group(1)!) <= 23 && int.parse(m.group(2)!) <= 59;
}

/// 웹(checkPeriods)과 같다 — 빈 줄은 빼고, 퇴근이 빠르거나 구간이 겹치면 경고(저장은 된다).
/// 줄 번호는 모두 시트에 보이던 번호(빈 줄을 세어서)로 알려 준다. 출근 없이 퇴근만 있는 줄은 저장을 막는다.
EditCheck checkEditPeriods(List<EditPeriod> rows) {
  final value = <EditPeriod>[];
  final orig = <int>[];
  for (var i = 0; i < rows.length; i++) {
    if (!rows[i].isBlank) {
      value.add(rows[i]);
      orig.add(i);
    }
  }
  final reversed = <int>[];
  final overlap = <int>[];
  final missingIn = <int>[];
  for (var i = 0; i < value.length; i++) {
    final r = value[i];
    if (r.inTime.isEmpty) missingIn.add(orig[i]);
    if (r.inTime.isNotEmpty &&
        r.outTime.isNotEmpty &&
        r.outTime.compareTo(r.inTime) < 0) {
      reversed.add(orig[i]);
    }
    if (i > 0) {
      final p = value[i - 1];
      final prevOut = p.outTime.isNotEmpty ? p.outTime : p.inTime;
      final nextIn = r.inTime.isNotEmpty ? r.inTime : r.outTime;
      if (prevOut.isNotEmpty &&
          nextIn.isNotEmpty &&
          nextIn.compareTo(prevOut) < 0) {
        overlap.add(orig[i]);
      }
    }
  }
  return EditCheck(
    value: value,
    reversed: reversed,
    overlap: overlap,
    missingIn: missingIn,
  );
}

const String editReversedWarning = '퇴근이 출근보다 빨라요. 시간을 다시 확인해 주세요.';
const String editOverlapWarning = '앞 근무 시간과 겹쳐요. 시간을 다시 확인해 주세요.';
const String editMissingInMessage = '출근 시간을 넣어 주세요. 퇴근만 저장할 수는 없어요.';

/// 시트의 경고 문구들(줄 번호 1부터)
List<String> editWarnings(EditCheck c) => [
  for (final i in c.missingIn) '${i + 1}번째 근무: $editMissingInMessage',
  for (final i in c.reversed) '${i + 1}번째 근무: $editReversedWarning',
  for (final i in c.overlap) '${i + 1}번째 근무: $editOverlapWarning',
];

/// PUT /v1/attendance/records 본문. 옛 서버 대비로 첫 출근·마지막 퇴근도 함께 보낸다.
/// note: null이면 보내지 않아 메모를 유지하고, 빈 문자열은 메모를 지운다.
Map<String, dynamic> buildEditBody({
  String? memberId,
  String? personId,
  required String date,
  required List<EditPeriod> periods,
  String? note,
}) {
  final rows = [
    for (final p in periods)
      if (!p.isBlank) p,
  ];
  final ins = [
    for (final p in rows)
      if (p.inTime.isNotEmpty) p.inTime,
  ];
  final outs = [
    for (final p in rows)
      if (p.outTime.isNotEmpty) p.outTime,
  ];
  // 열린(퇴근 없는) 마지막 구간이면 마지막 퇴근도 비운다
  final lastOpen = rows.isNotEmpty && rows.last.outTime.isEmpty;
  return {
    if (personId != null && personId.isNotEmpty)
      'personId': personId
    else if (memberId != null && memberId.isNotEmpty)
      'memberId': int.tryParse(memberId) ?? memberId,
    'date': date,
    'checkInTime': ins.isEmpty ? null : ins.first,
    'checkOutTime': lastOpen || outs.isEmpty ? null : outs.last,
    if (note != null) 'note': note,
    'periods': [
      for (final p in rows)
        {
          'checkInTime': p.inTime.isEmpty ? null : p.inTime,
          'checkOutTime': p.outTime.isEmpty ? null : p.outTime,
        },
    ],
  };
}

// ── 한 달(사람별·내 기록) ──

class MonthSummary {
  const MonthSummary({
    required this.days,
    required this.minutes,
    required this.missed,
  });
  final int days;
  final int minutes;
  final int missed;
}

/// 사람별 한 달 요약 — 일한 날은 출근 기록이 있는 날, 퇴근 안 찍음은 지난 날만.
MonthSummary summarizeMonth(
  Iterable<MonthDay> days, {
  required String todayKey,
}) {
  var worked = 0, minutes = 0, missed = 0;
  for (final d in days) {
    if (!d.hasRecord) continue;
    worked++;
    minutes += workedOr(d.workedMinutes, d.effectivePeriods) ?? 0;
    if (isMissedCheckout(
      date: d.date,
      todayKey: todayKey,
      hasCheckedIn: true,
      periods: d.periods,
      checkOutTime: d.outTime,
    )) {
      missed++;
    }
  }
  return MonthSummary(days: worked, minutes: minutes, missed: missed);
}

/// 내 기록(/me) 한 달 요약
MonthSummary summarizeMine(
  List<AttendanceDay> days, {
  required String todayKey,
}) {
  var worked = 0, minutes = 0, missed = 0;
  for (final d in days) {
    if (!d.hasCheckedIn) continue;
    worked++;
    minutes +=
        workedOr(d.workedMinutes, [
          if (d.periods.isNotEmpty)
            ...d.periods
          else
            AttendancePeriod(inTime: d.checkInTime, outTime: d.checkOutTime),
        ]) ??
        0;
    if (isMissedCheckout(
      date: d.date,
      todayKey: todayKey,
      hasCheckedIn: true,
      periods: d.periods,
      checkOutTime: d.checkOutTime,
    )) {
      missed++;
    }
  }
  return MonthSummary(days: worked, minutes: minutes, missed: missed);
}

/// 지난 날 퇴근 안 찍은 날들(오래된 순)
List<String> missedDatesOfMine(
  List<AttendanceDay> days, {
  required String todayKey,
}) {
  final out = [
    for (final d in days)
      if (isMissedCheckout(
        date: d.date,
        todayKey: todayKey,
        hasCheckedIn: d.hasCheckedIn,
        periods: d.periods,
        checkOutTime: d.checkOutTime,
      ))
        d.date,
  ]..sort();
  return out;
}

/// 내 기록 안내 상자 — 없으면 null
({String title, String body})? missedNotice(List<String> dates) {
  if (dates.isEmpty) return null;
  const body = '관리자에게 퇴근 시간을 알려 주면 고쳐 줄 수 있어요.';
  if (dates.length == 1) {
    final d = parseDateKey(dates.first);
    final label = d == null ? dates.first : '${d.month}월 ${d.day}일';
    return (title: '$label 퇴근이 안 찍혔어요', body: body);
  }
  return (title: '퇴근이 안 찍힌 날이 ${dates.length}일 있어요', body: body);
}

/// 그 달 응답에서 사람 찾기 — ID(personKey)로만 찾는다. 그 달에 없으면 null(빈 상태).
/// 이름으로 맞추는 건 키 자체가 이름일 때(ID가 아예 없는 옛 응답)뿐이다 — 동명이인을 잘못 고치지 않게.
MonthMember? findMonthMember(
  AttendanceMonthly monthly,
  String personKey,
  String name,
) {
  if (personKey != name) return monthly.find(personKey);
  final same = monthly.members
      .where((m) => m.name == name && m.personKey == name)
      .toList();
  return same.length == 1 ? same.first : null;
}
