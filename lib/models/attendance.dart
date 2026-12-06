// QR 출퇴근 — 서버 약속(CONTRACT F1)의 응답 모델.
//
// 시각은 서버가 Asia/Seoul 기준 "HH:mm" 문자열로 준다. 그대로 보여주기만 하므로
// DateTime으로 바꾸지 않는다(기기 시간대에 흔들리지 않는다).

/// `qr-check` 결과 코드 — 업무상 결과는 늘 HTTP 200으로 온다.
enum QrCheckCode {
  checkIn,
  needConfirmCheckOut,
  checkOut,
  outOfRange,
  lowAccuracy,
  badQr,
  siteNotSet,

  /// 서버가 새 코드를 더 내려도 앱이 죽지 않게
  unknown;

  static QrCheckCode parse(String? raw) {
    switch (raw) {
      case 'CHECK_IN':
        return QrCheckCode.checkIn;
      case 'NEED_CONFIRM_CHECK_OUT':
        return QrCheckCode.needConfirmCheckOut;
      case 'CHECK_OUT':
        return QrCheckCode.checkOut;
      case 'OUT_OF_RANGE':
        return QrCheckCode.outOfRange;
      case 'LOW_ACCURACY':
        return QrCheckCode.lowAccuracy;
      case 'BAD_QR':
        return QrCheckCode.badQr;
      case 'SITE_NOT_SET':
        return QrCheckCode.siteNotSet;
      default:
        return QrCheckCode.unknown;
    }
  }
}

/// 찍는 방식 — AUTO는 서버가 출근/퇴근을 정하고, CHECK_OUT은 퇴근을 확정해 다시 보낼 때.
enum QrCheckMode {
  auto('AUTO'),
  checkOut('CHECK_OUT');

  const QrCheckMode(this.wire);
  final String wire;
}

int? _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v);
  return null;
}

String? _str(Object? v) {
  final s = v?.toString();
  return (s == null || s.isEmpty || s == 'null') ? null : s;
}

/// "09:02:11"·"2026-11-28T09:02:00" 같은 값이 와도 "09:02"만 남긴다.
String? normalizeClock(Object? raw) {
  final s = _str(raw);
  if (s == null) return null;
  final t = s.contains('T') ? s.split('T').last : s;
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(t);
  if (m == null) return s;
  return '${m.group(1)!.padLeft(2, '0')}:${m.group(2)}';
}

class QrCheckResult {
  const QrCheckResult({
    required this.code,
    this.time,
    this.distanceM,
    this.radiusM,
    this.siteLabel,
    this.checkInTime,
    this.checkOutTime,
  });

  final QrCheckCode code;
  final String? time;
  final int? distanceM;
  final int? radiusM;
  final String? siteLabel;
  final String? checkInTime;
  final String? checkOutTime;

  factory QrCheckResult.fromJson(Map<String, dynamic> json) {
    return QrCheckResult(
      code: QrCheckCode.parse(_str(json['result'])),
      time: normalizeClock(json['time']),
      distanceM: _int(json['distanceM']),
      radiusM: _int(json['radiusM']),
      siteLabel: _str(json['siteLabel']),
      checkInTime: normalizeClock(json['checkInTime']),
      checkOutTime: normalizeClock(json['checkOutTime']),
    );
  }
}

/// 하루치 출퇴근 — 홈 카드의 "오늘"과 월 기록 한 줄이 같은 모양이다.
class AttendanceDay {
  const AttendanceDay({
    required this.date,
    this.checkInTime,
    this.checkOutTime,
    this.checkInMethod,
    this.checkOutMethod,
    this.checkInPlace,
    this.checkOutPlace,
    this.checkInElderName,
    this.checkOutElderName,
  });

  /// "YYYY-MM-DD"
  final String date;
  final String? checkInTime;
  final String? checkOutTime;

  /// QR 또는 MANUAL(관리자가 고침)
  final String? checkInMethod;
  final String? checkOutMethod;

  /// HOME(어르신 댁)일 때만 오는 "김순자 어르신 댁" — 옛 서버는 안 준다
  final String? checkInPlace;
  final String? checkOutPlace;

  /// 어르신 이름만("김순자")
  final String? checkInElderName;
  final String? checkOutElderName;

  bool get hasCheckedIn => checkInTime != null;
  bool get hasCheckedOut => checkOutTime != null;

  /// 기록 줄 시간 밑에 붙일 "어르신 댁 · 김순자" (HOME이 아니면 null)
  String? get homePlaceLine =>
      homePlaceLabel(checkInMethod, checkInPlace, checkInElderName) ??
      homePlaceLabel(checkOutMethod, checkOutPlace, checkOutElderName);

  factory AttendanceDay.fromJson(Map<String, dynamic> json) {
    return AttendanceDay(
      date: _str(json['date']) ?? '',
      checkInTime: normalizeClock(json['checkInTime']),
      checkOutTime: normalizeClock(json['checkOutTime']),
      checkInMethod: _str(json['checkInMethod']),
      checkOutMethod: _str(json['checkOutMethod']),
      checkInPlace: _str(json['checkInPlace']),
      checkOutPlace: _str(json['checkOutPlace']),
      checkInElderName: _str(json['checkInElderName']),
      checkOutElderName: _str(json['checkOutElderName']),
    );
  }
}

/// "어르신 댁 · 김순자" — 서버가 주는 이름(elderName)으로 만든다. HOME이 아니면 null, 이름이 없으면 "어르신 댁".
/// 옛 서버(이름 칸 없음)는 place "김순자 어르신 댁"에서 꼬리만 떼어 쓴다.
String? homePlaceLabel(String? method, String? place, [String? elderName]) {
  if (method != 'HOME') return null;
  var name = elderName;
  if (name == null && place != null) {
    final m = RegExp(r'^(.+?)\s*어르신 댁$').firstMatch(place);
    name = m != null ? m.group(1) : place;
  }
  return name == null ? '어르신 댁' : '어르신 댁 · $name';
}

/// 오늘 출퇴근을 어떤 방식으로 쓸 수 있는지 — `/me`의 ways. 옛 서버는 안 주므로 기본은 QR만.
class AttendanceWays {
  const AttendanceWays({
    this.qr = true,
    this.home = false,
    this.homeRadiusM,
    this.homeRegister = false,
  });

  final bool qr;

  /// 어르신 댁 출퇴근 — 켜져 있고 내가 송영 담당일 때만 true
  final bool home;
  final int? homeRadiusM;

  /// 댁 앞에서 위치 등록을 해도 되는지
  final bool homeRegister;

  factory AttendanceWays.fromJson(Object? raw) {
    if (raw is! Map) return const AttendanceWays();
    return AttendanceWays(
      qr: raw['qr'] != false,
      home: raw['home'] == true,
      homeRadiusM: _int(raw['homeRadiusM']),
      homeRegister: raw['home'] == true && raw['homeRegister'] == true,
    );
  }
}

class MyAttendance {
  const MyAttendance({
    required this.today,
    required this.records,
    this.ways = const AttendanceWays(),
    this.admin = false,
  });

  final AttendanceDay? today;
  final List<AttendanceDay> records;
  final AttendanceWays ways;

  /// 관리자 계정이 부른 응답인지
  final bool admin;

  factory MyAttendance.fromJson(Map<String, dynamic> json) {
    final today = json['today'];
    final records = json['records'];
    return MyAttendance(
      ways: AttendanceWays.fromJson(json['ways']),
      admin: json['admin'] == true,
      today: today is Map ? AttendanceDay.fromJson(Map.from(today)) : null,
      records: records is List
          ? [
              for (final r in records)
                if (r is Map) AttendanceDay.fromJson(Map.from(r)),
            ]
          : const [],
    );
  }
}

/// 홈 카드가 그리는 오늘 상태
enum TodayAttendanceState { before, working, done }

TodayAttendanceState todayStateOf(AttendanceDay? today) {
  if (today == null || !today.hasCheckedIn) return TodayAttendanceState.before;
  if (today.hasCheckedOut) return TodayAttendanceState.done;
  return TodayAttendanceState.working;
}

// ── 관리자 "오늘 출퇴근" (읽기 전용) ──

class AttendanceCounts {
  const AttendanceCounts({
    this.total = 0,
    this.checkedIn = 0,
    this.checkedOut = 0,
    this.notYet = 0,
    this.onVacation = 0,
  });

  final int total;
  final int checkedIn;
  final int checkedOut;
  final int notYet;
  final int onVacation;

  factory AttendanceCounts.fromJson(Object? raw) {
    if (raw is! Map) return const AttendanceCounts();
    return AttendanceCounts(
      total: _int(raw['total']) ?? 0,
      checkedIn: _int(raw['checkedIn']) ?? 0,
      checkedOut: _int(raw['checkedOut']) ?? 0,
      notYet: _int(raw['notYet']) ?? 0,
      onVacation: _int(raw['onVacation']) ?? 0,
    );
  }
}

class AttendanceRow {
  const AttendanceRow({
    required this.memberId,
    required this.name,
    this.position,
    this.team,
    this.checkInTime,
    this.checkInMethod,
    this.checkInDistanceM,
    this.checkOutTime,
    this.checkOutMethod,
    this.checkOutDistanceM,
    this.vacation,
    this.note,
    this.personId,
    this.admin = false,
    this.transportStaff = false,
    this.checkInPlace,
    this.checkOutPlace,
    this.checkInElderName,
    this.checkOutElderName,
  });

  final String memberId;
  final String name;
  final String? position;
  final String? team;
  final String? checkInTime;
  final String? checkInMethod;
  final int? checkInDistanceM;
  final String? checkOutTime;
  final String? checkOutMethod;
  final int? checkOutDistanceM;

  /// "연차" 등 — 승인된 휴무가 그날을 덮을 때
  final String? vacation;
  final String? note;

  /// 직원 "12" · 관리자 "admin_3" — 옛 서버는 안 준다
  final String? personId;

  /// 관리자 계정 줄(표에 "관리자" 태그)
  final bool admin;
  final bool transportStaff;
  final String? checkInPlace;
  final String? checkOutPlace;
  final String? checkInElderName;
  final String? checkOutElderName;

  bool get hasCheckedIn => checkInTime != null;
  bool get hasCheckedOut => checkOutTime != null;

  /// 이 줄의 어르신 댁 표시("어르신 댁 · 김순자") — HOME이 아니면 null
  String? get homePlaceLine =>
      homePlaceLabel(checkInMethod, checkInPlace, checkInElderName) ??
      homePlaceLabel(checkOutMethod, checkOutPlace, checkOutElderName);

  factory AttendanceRow.fromJson(Map<String, dynamic> json) {
    return AttendanceRow(
      memberId: _str(json['memberId']) ?? '',
      name: _str(json['name']) ?? '',
      position: _str(json['position']),
      team: _str(json['team']),
      checkInTime: normalizeClock(json['checkInTime']),
      checkInMethod: _str(json['checkInMethod']),
      checkInDistanceM: _int(json['checkInDistanceM']),
      checkOutTime: normalizeClock(json['checkOutTime']),
      checkOutMethod: _str(json['checkOutMethod']),
      checkOutDistanceM: _int(json['checkOutDistanceM']),
      vacation: _str(json['vacation']),
      note: _str(json['note']),
      personId: _str(json['personId']),
      admin: json['admin'] == true,
      transportStaff: json['transportStaff'] == true,
      checkInPlace: _str(json['checkInPlace']),
      checkOutPlace: _str(json['checkOutPlace']),
      checkInElderName: _str(json['checkInElderName']),
      checkOutElderName: _str(json['checkOutElderName']),
    );
  }
}

class RejectedScan {
  const RejectedScan({
    required this.memberName,
    required this.time,
    required this.code,
    this.distanceM,
    this.method,
    this.place,
    this.elderName,
  });

  final String memberName;
  final String? time;
  final QrCheckCode code;
  final int? distanceM;

  /// QR | HOME — 옛 서버는 안 준다(QR로 본다)
  final String? method;
  final String? place;
  final String? elderName;

  bool get isHome => method == 'HOME';

  factory RejectedScan.fromJson(Map<String, dynamic> json) {
    return RejectedScan(
      memberName: _str(json['memberName']) ?? '',
      time: normalizeClock(json['time']),
      code: QrCheckCode.parse(_str(json['result'])),
      distanceM: _int(json['distanceM']),
      method: _str(json['method']),
      place: _str(json['place']),
      elderName: _str(json['elderName']),
    );
  }
}

class AttendanceDaily {
  const AttendanceDaily({
    required this.date,
    required this.radiusM,
    required this.counts,
    required this.rows,
    required this.rejected,
  });

  final String date;
  final int? radiusM;
  final AttendanceCounts counts;
  final List<AttendanceRow> rows;
  final List<RejectedScan> rejected;

  factory AttendanceDaily.fromJson(Map<String, dynamic> json) {
    final rows = json['rows'];
    final rejected = json['rejected'];
    return AttendanceDaily(
      date: _str(json['date']) ?? '',
      radiusM: _int(json['radiusM']),
      counts: AttendanceCounts.fromJson(json['counts']),
      rows: rows is List
          ? [
              for (final r in rows)
                if (r is Map) AttendanceRow.fromJson(Map.from(r)),
            ]
          : const [],
      rejected: rejected is List
          ? [
              for (final r in rejected)
                if (r is Map) RejectedScan.fromJson(Map.from(r)),
            ]
          : const [],
    );
  }
}

// ── 어르신 댁 출퇴근 (송영 담당) ──

/// `home-check` 결과 코드 — 업무상 결과는 늘 HTTP 200
enum HomeCheckCode {
  checkIn,
  needConfirmCheckOut,
  checkOut,
  outOfRange,
  lowAccuracy,
  noHomes,
  notAllowed,

  /// 서버가 새 코드를 더 내려도 앱이 죽지 않게
  unknown;

  static HomeCheckCode parse(String? raw) {
    switch (raw) {
      case 'CHECK_IN':
        return HomeCheckCode.checkIn;
      case 'NEED_CONFIRM_CHECK_OUT':
        return HomeCheckCode.needConfirmCheckOut;
      case 'CHECK_OUT':
        return HomeCheckCode.checkOut;
      case 'OUT_OF_RANGE':
        return HomeCheckCode.outOfRange;
      case 'LOW_ACCURACY':
        return HomeCheckCode.lowAccuracy;
      case 'NO_HOMES':
        return HomeCheckCode.noHomes;
      case 'NOT_ALLOWED':
        return HomeCheckCode.notAllowed;
      default:
        return HomeCheckCode.unknown;
    }
  }
}

class HomeCheckResult {
  const HomeCheckResult({
    required this.code,
    this.time,
    this.distanceM,
    this.radiusM,
    this.elderlyId,
    this.elderName,
    this.place,
    this.checkInTime,
    this.checkOutTime,
    this.canRegister = false,
  });

  final HomeCheckCode code;
  final String? time;
  final int? distanceM;
  final int? radiusM;
  final int? elderlyId;
  final String? elderName;
  final String? place;
  final String? checkInTime;
  final String? checkOutTime;

  /// 위치 없는 어르신이 있어 "여기를 어르신 댁으로 등록"을 보일 수 있다
  final bool canRegister;

  factory HomeCheckResult.fromJson(Map<String, dynamic> json) {
    return HomeCheckResult(
      code: HomeCheckCode.parse(_str(json['result'])),
      time: normalizeClock(json['time']),
      distanceM: _int(json['distanceM']),
      radiusM: _int(json['radiusM']),
      elderlyId: _int(json['elderlyId']),
      elderName: _str(json['elderName']),
      place: _str(json['place']),
      checkInTime: normalizeClock(json['checkInTime']),
      checkOutTime: normalizeClock(json['checkOutTime']),
      canRegister: json['canRegister'] == true,
    );
  }
}

/// 위치가 아직 없는 어르신 — 댁 등록 목록
class UnregisteredElder {
  const UnregisteredElder({required this.elderlyId, required this.name});

  final int elderlyId;
  final String name;

  static List<UnregisteredElder> listFrom(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final r in raw)
        if (r is Map && _int(r['elderlyId']) != null)
          UnregisteredElder(
            elderlyId: _int(r['elderlyId'])!,
            name: _str(r['name']) ?? '',
          ),
    ];
  }
}
