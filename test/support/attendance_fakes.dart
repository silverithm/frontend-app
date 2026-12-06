import 'package:frontend_app/services/api_service.dart';
import 'package:frontend_app/services/attendance_location.dart';

/// QR 출퇴근 시험용 가짜 — 위치 읽기와 API를 갈아 끼운다.
/// (위젯 시험에서도 그대로 쓴다: AttendanceProvider(apiService:, locationReader:))
class FakeLocationReader implements LocationReader {
  FakeLocationReader(this.result);
  LocationReadResult result;
  int reads = 0;
  int settingsOpened = 0;

  @override
  Future<LocationReadResult> read() async {
    reads++;
    return result;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

LocationReadResult okFix() => const LocationReadResult.ok(
  LocationFix(latitude: 35.17, longitude: 128.08, accuracyM: 12),
);

class FakeAttendanceApi implements ApiService {
  Map<String, dynamic> qrResponse = {'result': 'CHECK_IN', 'time': '09:02'};
  Map<String, dynamic> meResponse = {
    'today': {'date': '2026-11-28', 'checkInTime': null, 'checkOutTime': null},
    'records': [],
  };
  Object? failWith;

  /// home-check 응답 — 차례로 꺼내 쓰고, 하나 남으면 그것을 되풀이한다
  List<Map<String, dynamic>> homeResponses = [
    {'result': 'CHECK_IN', 'time': '08:12'},
  ];
  List<Map<String, dynamic>> unregistered = [];
  Map<String, dynamic> dailyResponse = {};
  Object? registerFailWith;
  final List<Map<String, dynamic>> homeCalls = [];
  final List<Map<String, dynamic>> registerCalls = [];
  final List<Map<String, dynamic>> qrCalls = [];
  final List<String> meCalls = [];

  @override
  Future<Map<String, dynamic>> attendanceQrCheck({
    required String qrUrl,
    required double latitude,
    required double longitude,
    required double accuracyM,
    required String mode,
  }) async {
    if (failWith != null) throw failWith!;
    qrCalls.add({
      'qrUrl': qrUrl,
      'latitude': latitude,
      'longitude': longitude,
      'accuracyM': accuracyM,
      'mode': mode,
    });
    return qrResponse;
  }

  @override
  Future<Map<String, dynamic>> attendanceHomeCheck({
    required double latitude,
    required double longitude,
    required double accuracyM,
    required String mode,
  }) async {
    if (failWith != null) throw failWith!;
    homeCalls.add({
      'latitude': latitude,
      'longitude': longitude,
      'accuracyM': accuracyM,
      'mode': mode,
    });
    return homeResponses.length > 1
        ? homeResponses.removeAt(0)
        : homeResponses.first;
  }

  @override
  Future<Map<String, dynamic>> getUnregisteredHomes() async {
    if (failWith != null) throw failWith!;
    return {'items': unregistered};
  }

  @override
  Future<Map<String, dynamic>> registerElderHome({
    required int elderlyId,
    required double latitude,
    required double longitude,
    required double accuracyM,
  }) async {
    if (registerFailWith != null) throw registerFailWith!;
    registerCalls.add({'elderlyId': elderlyId, 'accuracyM': accuracyM});
    return {'elderlyId': elderlyId};
  }

  @override
  Future<Map<String, dynamic>> getAttendanceDaily(String date) async {
    if (failWith != null) throw failWith!;
    return dailyResponse;
  }

  @override
  Future<Map<String, dynamic>> getMyAttendance(String month) async {
    meCalls.add(month);
    if (failWith != null) throw failWith!;
    return meResponse;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
