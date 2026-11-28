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
  });

  /// "YYYY-MM-DD"
  final String date;
  final String? checkInTime;
  final String? checkOutTime;

  /// QR 또는 MANUAL(관리자가 고침)
  final String? checkInMethod;
  final String? checkOutMethod;

  bool get hasCheckedIn => checkInTime != null;
  bool get hasCheckedOut => checkOutTime != null;

  factory AttendanceDay.fromJson(Map<String, dynamic> json) {
    return AttendanceDay(
      date: _str(json['date']) ?? '',
      checkInTime: normalizeClock(json['checkInTime']),
      checkOutTime: normalizeClock(json['checkOutTime']),
      checkInMethod: _str(json['checkInMethod']),
      checkOutMethod: _str(json['checkOutMethod']),
    );
  }
}

class MyAttendance {
  const MyAttendance({required this.today, required this.records});

  final AttendanceDay? today;
  final List<AttendanceDay> records;

  factory MyAttendance.fromJson(Map<String, dynamic> json) {
    final today = json['today'];
    final records = json['records'];
    return MyAttendance(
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

  bool get hasCheckedIn => checkInTime != null;
  bool get hasCheckedOut => checkOutTime != null;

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
    );
  }
}

class RejectedScan {
  const RejectedScan({
    required this.memberName,
    required this.time,
    required this.code,
    this.distanceM,
  });

  final String memberName;
  final String? time;
  final QrCheckCode code;
  final int? distanceM;

  factory RejectedScan.fromJson(Map<String, dynamic> json) {
    return RejectedScan(
      memberName: _str(json['memberName']) ?? '',
      time: normalizeClock(json['time']),
      code: QrCheckCode.parse(_str(json['result'])),
      distanceM: _int(json['distanceM']),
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
