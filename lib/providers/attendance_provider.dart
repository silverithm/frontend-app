import 'package:flutter/foundation.dart';

import '../models/attendance.dart';
import '../services/api_service.dart';
import '../services/attendance_location.dart';

/// 스캔 한 번의 끝 — 시트가 이걸 보고 그린다.
sealed class AttendanceScanOutcome {
  const AttendanceScanOutcome();
}

/// 서버가 답했다(성공이든 센터 밖이든)
class AttendanceScanResponded extends AttendanceScanOutcome {
  const AttendanceScanResponded(this.result, this.qrUrl);
  final QrCheckResult result;

  /// NEED_CONFIRM_CHECK_OUT 뒤에 같은 QR로 퇴근을 확정해 보낼 때 쓴다
  final String qrUrl;
}

/// 위치를 못 얻어 서버에 보내지 못했다
class AttendanceScanLocationFailed extends AttendanceScanOutcome {
  const AttendanceScanLocationFailed(this.failure);
  final LocationFailure failure;
}

/// 네트워크 등으로 서버에 닿지 못했다
class AttendanceScanNetworkFailed extends AttendanceScanOutcome {
  const AttendanceScanNetworkFailed(this.message);
  final String message;
}

enum AttendanceLoadStatus { idle, loading, loaded, error }

/// 내 출퇴근 — 홈 카드의 오늘 상태, 월 기록, QR 스캔 제출.
class AttendanceProvider extends ChangeNotifier {
  AttendanceProvider({ApiService? apiService, LocationReader? locationReader})
    : _api = apiService ?? ApiService(),
      location = locationReader ?? const GeolocatorLocationReader();

  final ApiService _api;
  final LocationReader location;

  AttendanceDay? _today;
  AttendanceLoadStatus _todayStatus = AttendanceLoadStatus.idle;
  List<AttendanceDay> _records = const [];
  String? _recordsMonth;
  AttendanceLoadStatus _recordsStatus = AttendanceLoadStatus.idle;
  bool _submitting = false;

  AttendanceDay? get today => _today;
  AttendanceLoadStatus get todayStatus => _todayStatus;
  List<AttendanceDay> get records => _records;
  String? get recordsMonth => _recordsMonth;
  AttendanceLoadStatus get recordsStatus => _recordsStatus;
  bool get submitting => _submitting;

  TodayAttendanceState get todayState => todayStateOf(_today);

  static String monthKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  /// 홈 카드용 — 이번 달 응답의 today만 쓴다
  Future<void> loadToday({DateTime? now}) async {
    _todayStatus = AttendanceLoadStatus.loading;
    notifyListeners();
    try {
      final res = await _api.getMyAttendance(monthKey(now ?? DateTime.now()));
      final me = MyAttendance.fromJson(res);
      _today = me.today;
      _todayStatus = AttendanceLoadStatus.loaded;
    } catch (e) {
      debugPrint('[Attendance] 오늘 상태 불러오기 실패: $e');
      _todayStatus = AttendanceLoadStatus.error;
    }
    notifyListeners();
  }

  /// 월 기록 — 날짜 내림차순(최근이 위)
  Future<void> loadMonth(DateTime month) async {
    final key = monthKey(month);
    _recordsMonth = key;
    _recordsStatus = AttendanceLoadStatus.loading;
    notifyListeners();
    try {
      final res = await _api.getMyAttendance(key);
      // 그사이 다른 달로 넘겼으면 이 응답은 버린다
      if (_recordsMonth != key) return;
      final me = MyAttendance.fromJson(res);
      _records = [...me.records]..sort((a, b) => b.date.compareTo(a.date));
      if (me.today != null) _today = me.today;
      _recordsStatus = AttendanceLoadStatus.loaded;
    } catch (e) {
      debugPrint('[Attendance] 월 기록 불러오기 실패: $e');
      if (_recordsMonth != key) return;
      _recordsStatus = AttendanceLoadStatus.error;
    }
    notifyListeners();
  }

  /// QR을 읽은 뒤 — 위치를 얻어 서버에 보낸다. 어떤 결과든 [AttendanceScanOutcome]으로 돌려준다.
  Future<AttendanceScanOutcome> submitScan(
    String qrUrl, {
    QrCheckMode mode = QrCheckMode.auto,
  }) async {
    if (_submitting) {
      return const AttendanceScanNetworkFailed('처리 중이에요. 잠시만 기다려 주세요.');
    }
    _submitting = true;
    notifyListeners();
    try {
      final fix = await location.read();
      if (!fix.isOk) {
        return AttendanceScanLocationFailed(fix.failure!);
      }
      final f = fix.fix!;
      final Map<String, dynamic> res;
      try {
        res = await _api.attendanceQrCheck(
          qrUrl: qrUrl,
          latitude: f.latitude,
          longitude: f.longitude,
          accuracyM: f.accuracyM,
          mode: mode.wire,
        );
      } catch (e) {
        debugPrint('[Attendance] qr-check 실패: $e');
        return const AttendanceScanNetworkFailed(
          '서버에 연결하지 못했어요. 네트워크를 확인하고 다시 찍어 주세요.',
        );
      }
      final result = QrCheckResult.fromJson(res);
      _applyToToday(result);
      return AttendanceScanResponded(result, qrUrl);
    } finally {
      _submitting = false;
      notifyListeners();
    }
  }

  /// 출근·퇴근이 기록된 결과는 카드를 바로 맞춘다(서버를 다시 부르지 않아도).
  void _applyToToday(QrCheckResult r) {
    final prev = _today;
    final date = prev?.date ?? '';
    if (r.code == QrCheckCode.checkIn) {
      _today = AttendanceDay(
        date: date,
        checkInTime: r.checkInTime ?? r.time,
        checkInMethod: 'QR',
      );
    } else if (r.code == QrCheckCode.checkOut) {
      _today = AttendanceDay(
        date: date,
        checkInTime: r.checkInTime ?? prev?.checkInTime,
        checkInMethod: prev?.checkInMethod ?? 'QR',
        checkOutTime: r.checkOutTime ?? r.time,
        checkOutMethod: 'QR',
      );
    } else {
      return;
    }
    _todayStatus = AttendanceLoadStatus.loaded;
  }

  void clear() {
    _today = null;
    _records = const [];
    _recordsMonth = null;
    _todayStatus = AttendanceLoadStatus.idle;
    _recordsStatus = AttendanceLoadStatus.idle;
    notifyListeners();
  }
}
