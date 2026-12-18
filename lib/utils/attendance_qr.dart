import '../models/attendance.dart';

/// 출퇴근 QR 주소 읽기와 결과 문구 — 화면과 떨어뜨려 둬서 위젯 없이 시험한다.

/// QR에서 읽은 글자가 케어브이 출퇴근 주소면 그대로(앞뒤 공백만 뗀) 돌려주고, 아니면 null.
///
/// 약속: `https://carev.kr/attend?t=<토큰>` — 경로가 `/attend`이고 `t`가 비어 있지 않은
/// https 주소만 받는다. 서버가 토큰을 다시 확인하므로 앱은 모양만 거른다.
/// 서버로는 읽은 주소 전체를 보낸다(서버가 같은 규칙으로 토큰을 꺼낸다).
String? parseAttendQrUrl(String? raw) {
  if (raw == null) return null;
  final text = raw.trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null) return null;
  if (uri.scheme != 'https') return null;
  final host = uri.host.toLowerCase();
  if (host != 'carev.kr' && host != 'www.carev.kr') return null;
  final path = uri.path.endsWith('/') && uri.path.length > 1
      ? uri.path.substring(0, uri.path.length - 1)
      : uri.path;
  if (path != '/attend') return null;
  final token = uri.queryParameters['t'];
  if (token == null || token.trim().isEmpty) return null;
  return text;
}

/// 결과 시트의 어조 — 색과 아이콘을 정한다.
enum AttendanceTone { success, warning, error, neutral }

/// 근무 중에 또 찍었을 때의 물음 — QR·어르신 댁이 같은 시트를 쓴다.
AttendanceResultView confirmCheckOutView(String? inTime) =>
    AttendanceResultView(
      title: '지금 퇴근할까요?',
      message: inTime == null
          ? '오늘 이미 출근했어요.'
          : '오늘 ${clockLabel(inTime)}에 출근했어요.',
      tone: AttendanceTone.neutral,
      primaryLabel: '퇴근하기',
      cancelLabel: '아니요',
      askCheckOut: true,
    );

/// 퇴근한 지 얼마 안 돼 또 찍었을 때의 물음 — QR·어르신 댁이 같은 시트를 쓴다.
AttendanceResultView alreadyOutView(String outTime) => AttendanceResultView(
  title: '이미 퇴근했어요',
  message: '오늘 ${clockLabel(outTime)}에 퇴근했어요. 퇴근 시간을 지금으로 바꿀까요?',
  tone: AttendanceTone.neutral,
  primaryLabel: '지금으로 바꾸기',
  cancelLabel: '그대로 두기',
  askCheckOut: true,
  againLabel: '다시 출근하기',
);

/// 결과 시트 한 장에 필요한 모든 것 — 화면은 이 값만 그린다.
class AttendanceResultView {
  const AttendanceResultView({
    required this.title,
    required this.message,
    required this.tone,
    this.detail,
    this.primaryLabel = '확인',
    this.askCheckOut = false,
    this.canRetry = false,
    this.cancelLabel,
    this.extraLabel,
    this.mapLabel,
    this.againLabel,
  });

  final String title;
  final String message;

  /// 시간·거리처럼 시트 가운데 크게 보일 한 줄(없을 수 있다)
  final String? detail;
  final AttendanceTone tone;
  final String primaryLabel;

  /// true면 "퇴근으로 기록할까요?" 확인 흐름 — 확인하면 CHECK_OUT으로 다시 보낸다
  final bool askCheckOut;

  /// 위치·정확도 문제라 자리를 옮겨 다시 찍어 볼 만한 결과
  final bool canRetry;

  /// 취소 단추 글자(없으면 askCheckOut '아니요' · 그 밖 '닫기')
  final String? cancelLabel;

  /// 주 단추 아래 글자 단추(어르신 댁 등록) — 있으면 눌렀을 때 시트가 extra로 닫힌다
  final String? extraLabel;

  /// '지도에서 보기' 단추 글자 — 어르신 댁에서 멀 때 가까운 댁 좌표가 있을 때만 켠다. 시트가 map으로 닫힌다
  final String? mapLabel;

  /// '다시 출근하기' 단추 글자 — 퇴근한 뒤 다시 일하러 온 사람. 시트가 again으로 닫힌다
  final String? againLabel;
}

/// "09:02" → "오전 9:02"
String clockLabel(String? hhmm) {
  if (hhmm == null) return '';
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm);
  if (m == null) return hhmm;
  final h = int.parse(m.group(1)!);
  final minute = m.group(2)!;
  final period = h < 12 ? '오전' : '오후';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$period $h12:$minute';
}

String distanceLabel(int meters) {
  if (meters >= 1000) {
    final km = meters / 1000;
    return '${km.toStringAsFixed(1)}km';
  }
  return '${meters}m';
}

/// qr-check 결과 → 시트 문구. 새 코드가 와도(unknown) 안내가 비지 않는다.
AttendanceResultView attendanceResultView(QrCheckResult r) {
  final site = (r.siteLabel != null && r.siteLabel!.isNotEmpty)
      ? r.siteLabel!
      : '센터';
  switch (r.code) {
    case QrCheckCode.checkIn:
      return AttendanceResultView(
        title: '출근했어요',
        message: site,
        detail: clockLabel(r.time ?? r.checkInTime),
        tone: AttendanceTone.success,
      );
    case QrCheckCode.checkOut:
      final inAt = r.checkInTime;
      return AttendanceResultView(
        title: '퇴근했어요',
        message: inAt == null
            ? '오늘도 수고하셨어요.'
            : '출근 ${clockLabel(inAt)} · 오늘도 수고하셨어요.',
        detail: clockLabel(r.time ?? r.checkOutTime),
        tone: AttendanceTone.success,
      );
    case QrCheckCode.needConfirmCheckOut:
      // 퇴근 시각이 함께 오면 근무 중이 아니라 방금 퇴근한 사람이다
      if (r.checkOutTime != null) return alreadyOutView(r.checkOutTime!);
      return confirmCheckOutView(r.checkInTime);
    case QrCheckCode.outOfRange:
      final d = r.distanceM;
      final radius = r.radiusM;
      final lead = d == null
          ? '센터에서 너무 멀어요'
          : '$site에서 ${distanceLabel(d)} 떨어져 있어요';
      final tail = radius == null
          ? '센터 가까이에서 다시 해 주세요.'
          : '${distanceLabel(radius)} 안에서 다시 해 주세요.';
      return AttendanceResultView(
        title: '센터 밖이에요',
        message: '$lead · $tail',
        tone: AttendanceTone.error,
        primaryLabel: '다시 시도',
        canRetry: true,
      );
    case QrCheckCode.lowAccuracy:
      return const AttendanceResultView(
        title: '위치가 정확하지 않아요',
        message: '위치 신호가 약해 확인하지 못했어요. 건물 밖이나 창가에서 잠시 뒤 다시 해 주세요.',
        tone: AttendanceTone.warning,
        primaryLabel: '다시 시도',
        canRetry: true,
      );
    case QrCheckCode.badQr:
      return const AttendanceResultView(
        title: '사용할 수 없는 QR이에요',
        message: '우리 센터 출퇴근 QR이 아니거나 새로 바뀐 QR이에요. 센터에 붙은 최신 QR을 찍어 주세요.',
        tone: AttendanceTone.error,
        primaryLabel: '다시 시도',
        canRetry: true,
      );
    case QrCheckCode.siteNotSet:
      return const AttendanceResultView(
        title: '센터 위치가 아직 없어요',
        message: '관리자가 센터 위치를 등록해야 출퇴근할 수 있어요. 관리자에게 알려 주세요.',
        tone: AttendanceTone.warning,
      );
    case QrCheckCode.unknown:
      return const AttendanceResultView(
        title: '처리하지 못했어요',
        message: '출퇴근을 확인하지 못했어요. 앱을 최신으로 업데이트한 뒤 다시 시도해 주세요.',
        tone: AttendanceTone.error,
      );
  }
}

/// 홈 카드에 보일 오늘 한 줄 — "출근 전" · "출근 09:02" · "퇴근 18:05"
String todayStatusLabel(AttendanceDay? today) {
  switch (todayStateOf(today)) {
    case TodayAttendanceState.before:
      return '출근 전';
    case TodayAttendanceState.working:
      return '출근 ${today!.checkInTime}';
    case TodayAttendanceState.done:
      return '퇴근 ${today!.checkOutTime}';
  }
}

/// 홈 카드의 큰 단추 글자
/// 퇴근을 마친 뒤에도 단추는 남는다 — 오전·오후로 나눠 일하는 사람이 다시 출근한다.
/// 방금 퇴근했으면 서버가 되물어 퇴근 시간만 바꿀 수도 있다.
String todayActionLabel(AttendanceDay? today) {
  switch (todayStateOf(today)) {
    case TodayAttendanceState.before:
      return 'QR로 출근하기';
    case TodayAttendanceState.working:
      return 'QR로 퇴근하기';
    case TodayAttendanceState.done:
      return '다시 출근하기';
  }
}
