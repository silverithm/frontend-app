import '../models/attendance.dart';
import 'attendance_qr.dart';

/// 어르신 댁 출퇴근 문구 — 화면과 떨어뜨려 둬서 위젯 없이 시험한다.

/// "김순자 어르신 댁" — 서버가 place를 안 주면 이름으로 만든다.
String homePlaceText(HomeCheckResult r) {
  if (r.place != null) return r.place!;
  if (r.elderName != null) return '${r.elderName} 어르신 댁';
  return '어르신 댁';
}

String _nearText(HomeCheckResult r) {
  final d = r.distanceM;
  final place = homePlaceText(r);
  return d == null ? '$place 앞' : '$place 앞 (${distanceLabel(d)})';
}

const _registerLabel = '여기를 어르신 댁으로 등록';

/// home-check 결과 → 시트 문구. 새 코드가 와도(unknown) 안내가 비지 않는다.
AttendanceResultView homeCheckResultView(
  HomeCheckResult r, {
  bool hasMyPoint = false,
}) {
  switch (r.code) {
    case HomeCheckCode.checkIn:
      return AttendanceResultView(
        title: '출근했어요',
        message: _nearText(r),
        detail: clockLabel(r.time ?? r.checkInTime),
        tone: AttendanceTone.success,
      );
    case HomeCheckCode.checkOut:
      return AttendanceResultView(
        title: '퇴근했어요',
        message: _nearText(r),
        detail: clockLabel(r.time ?? r.checkOutTime),
        tone: AttendanceTone.success,
      );
    case HomeCheckCode.needConfirmCheckOut:
      final inAt = r.checkInTime;
      return AttendanceResultView(
        title: '지금 퇴근으로 찍을까요?',
        message: inAt == null
            ? '오늘 이미 출근을 찍었어요.'
            : '오늘 ${clockLabel(inAt)}에 출근을 찍었어요.',
        tone: AttendanceTone.neutral,
        primaryLabel: '퇴근하기',
        cancelLabel: '취소',
        askCheckOut: true,
      );
    case HomeCheckCode.outOfRange:
      final d = r.distanceM;
      final radius = r.radiusM;
      final near = r.elderName == null
          ? '가장 가까운 어르신 댁'
          : '가장 가까운 ${r.elderName} 어르신 댁';
      final head = d == null
          ? '$near까지 멀어요.'
          : '$near까지 ${distanceLabel(d)}예요.';
      final tail = radius == null
          ? '댁 가까이에서 다시 눌러 주세요.'
          : '댁 ${distanceLabel(radius)} 안에서 다시 눌러 주세요.';
      return AttendanceResultView(
        title: '어르신 댁에서 멀어요',
        message: '$head $tail',
        tone: AttendanceTone.error,
        primaryLabel: '다시 누르기',
        canRetry: true,
        extraLabel: r.canRegister ? _registerLabel : null,
        mapLabel: hasMyPoint && r.hasElderPoint ? '지도에서 보기' : null,
      );
    case HomeCheckCode.lowAccuracy:
      return const AttendanceResultView(
        title: '위치가 정확하지 않아요',
        message: '건물 밖에서 잠시 기다렸다가 다시 눌러 주세요.',
        tone: AttendanceTone.warning,
        primaryLabel: '다시 누르기',
        canRetry: true,
      );
    case HomeCheckCode.noHomes:
      return AttendanceResultView(
        title: '위치가 등록된 어르신 댁이 없어요',
        message: r.canRegister
            ? '관리자에게 어르신 주소를 넣어 달라고 하거나, 지금 댁 앞이라면 이 위치를 등록해 주세요.'
            : '관리자에게 어르신 주소를 넣어 달라고 해 주세요.',
        tone: AttendanceTone.warning,
        extraLabel: r.canRegister ? _registerLabel : null,
      );
    case HomeCheckCode.atCenter:
      return const AttendanceResultView(
        title: '센터 안이에요',
        message: '센터에서는 QR로 찍어 주세요.',
        tone: AttendanceTone.neutral,
        primaryLabel: 'QR 찍기',
        cancelLabel: '닫기',
      );
    case HomeCheckCode.notAllowed:
      return const AttendanceResultView(
        title: '지금은 쓸 수 없어요',
        message: '어르신 댁 출퇴근이 꺼져 있어요. 관리자에게 물어봐 주세요.',
        tone: AttendanceTone.warning,
      );
    case HomeCheckCode.unknown:
      return const AttendanceResultView(
        title: '처리하지 못했어요',
        message: '출퇴근을 확인하지 못했어요. 앱을 최신으로 업데이트한 뒤 다시 시도해 주세요.',
        tone: AttendanceTone.error,
      );
  }
}

/// 홈 카드 큰 단추 글자 — 어르신 댁에서
String homeActionLabel(AttendanceDay? today) {
  switch (todayStateOf(today)) {
    case TodayAttendanceState.before:
      return '어르신 댁에서 출근하기';
    case TodayAttendanceState.working:
      return '어르신 댁에서 퇴근하기';
    case TodayAttendanceState.done:
      return '퇴근 다시 찍기';
  }
}
