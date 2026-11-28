import 'package:geolocator/geolocator.dart';

/// 출퇴근을 찍는 순간의 위치 — 서버가 센터와의 거리를 잰다.
class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
  });

  final double latitude;
  final double longitude;
  final double accuracyM;
}

/// 위치를 못 얻은 이유 — 화면이 "설정 열기"를 보일지 정한다.
enum LocationFailure {
  /// 이번에 거절했다(다시 물어볼 수 있다)
  denied,

  /// "다시 묻지 않음" — 설정에서만 켤 수 있다
  deniedForever,

  /// 기기의 위치 서비스가 꺼져 있다
  serviceOff,

  /// 시간 초과 등 그 밖의 이유
  unavailable,
}

class LocationReadResult {
  const LocationReadResult.ok(LocationFix this.fix) : failure = null;
  const LocationReadResult.failed(LocationFailure this.failure) : fix = null;

  final LocationFix? fix;
  final LocationFailure? failure;

  bool get isOk => fix != null;

  /// 설정 화면으로 보내야 하는 실패인지
  bool get needsSettings =>
      failure == LocationFailure.deniedForever ||
      failure == LocationFailure.serviceOff;
}

/// 위치 읽기 — geolocator를 이 뒤에 숨겨 두어 위젯 시험에서 가짜로 바꿔 끼운다.
abstract class LocationReader {
  Future<LocationReadResult> read();

  /// 앱 설정(또는 위치 서비스 설정)을 연다
  Future<void> openSettings();
}

class GeolocatorLocationReader implements LocationReader {
  const GeolocatorLocationReader();

  @override
  Future<LocationReadResult> read() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationReadResult.failed(LocationFailure.serviceOff);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationReadResult.failed(LocationFailure.deniedForever);
      }
      if (permission == LocationPermission.denied) {
        return const LocationReadResult.failed(LocationFailure.denied);
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      // 가짜 위치 앱으로 속이는 걸 앱이 막지 못한다 — 서버가 거리·정확도로만 거른다.
      return LocationReadResult.ok(
        LocationFix(
          latitude: position.latitude,
          longitude: position.longitude,
          accuracyM: position.accuracy,
        ),
      );
    } catch (_) {
      return const LocationReadResult.failed(LocationFailure.unavailable);
    }
  }

  @override
  Future<void> openSettings() async {
    await Geolocator.openAppSettings();
  }
}
