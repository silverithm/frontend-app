import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/screens/admin_attendance_scans_screen.dart';
import 'package:frontend_app/utils/attendance_map.dart';
import 'package:frontend_app/utils/attendance_scan_map.dart';
import 'package:frontend_app/widgets/attendance/carev_map_view.dart';

import 'support/attendance_fakes.dart';

Map<String, dynamic> _scan(int id, String kind, double lat, double lng,
        {String time = '08:09', String name = '홍길동', int dist = 32, String? reason, String method = 'QR', String? elder}) =>
    {'id': id, 'time': time, 'personKey': '$id', 'name': name, 'admin': false, 'kind': kind, 'reason': reason, 'method': method,
      'elderName': elder, 'latitude': lat, 'longitude': lng, 'distanceM': dist};

class _Api extends FakeAttendanceApi {
  @override
  Future<Map<String, dynamic>> getAttendanceScans(String date) async => {
        'date': date,
        'site': {'latitude': 35.17, 'longitude': 128.08, 'radiusM': 100, 'addressLabel': '센터', 'configured': true},
        'scans': [
          _scan(1, 'IN', 35.1701, 128.0801),
          _scan(2, 'IN', 35.17011, 128.08012, name: '김하은', time: '08:10'),
          _scan(3, 'OUT', 35.1701, 128.0801, time: '18:02'),
          _scan(4, 'REJECTED', 35.2, 128.2, reason: '반경 밖', time: '07:50', dist: 900),
        ],
        'homes': [],
      };
}

void main() {
  test('핀 설명 글과 거절·안내 걸러내기', () {
    final s = AttendanceScan.fromJson(_scan(1, 'IN', 35.17, 128.08));
    expect(s.label, '홍길동 · 출근 08:09 · QR · 기관에서 32m');
    final r = AttendanceScan.fromJson(_scan(2, 'REJECTED', 35.2, 128.2, reason: '반경 밖', dist: 900));
    expect(r.label, '홍길동 · 거절(반경 밖) 08:09 · QR · 기관에서 900m');
    expect(visibleScans([s, r], false), [s]);
    expect(visibleScans([s, r], true).length, 2);
  });

  test('같은 종류·같은 자리는 한 핀으로 묶고 좌표 없는 기록은 핀이 없다', () {
    final list = [
      AttendanceScan.fromJson(_scan(1, 'IN', 35.17001, 128.08001)),
      AttendanceScan.fromJson(_scan(2, 'IN', 35.17002, 128.08003)),
      AttendanceScan.fromJson(_scan(3, 'OUT', 35.17001, 128.08001)),
      AttendanceScan.fromJson({..._scan(4, 'IN', 0, 0), 'latitude': null}),
    ];
    final c = clusterScans(list);
    expect(c.length, 2);
    expect(c.firstWhere((x) => x.kind == 'in').items.length, 2);
    expect(clusterIdOf(c, 2), c.first.id);
    expect(clusterIdOf(c, 4), isNull);
  });

  test('지도 내용: 기관 원 + 핀, 거절은 켠 뒤에만', () {
    final scans = [
      AttendanceScan.fromJson(_scan(1, 'IN', 35.1701, 128.0801)),
      AttendanceScan.fromJson(_scan(2, 'REJECTED', 35.2, 128.2, reason: '반경 밖')),
    ];
    final site = {'latitude': 35.17, 'longitude': 128.08, 'radiusM': 100, 'addressLabel': '센터', 'configured': true};
    final off = scanMapPayload(site: site, scans: scans, showAttempts: false);
    expect((off['scans'] as List).length, 1);
    expect(off['center'], isNotNull);
    final on = scanMapPayload(site: site, scans: scans, showAttempts: true);
    expect((on['scans'] as List).length, 2);
    final id = (off['scans'] as List).first['id'] as String;
    expect(scanMapPayload(site: site, scans: scans, showAttempts: false, selectedClusterId: id)['selectedScanId'], id);
    expect(scanMapPayload(site: site, scans: scans, showAttempts: false, selectedClusterId: 'nope').containsKey('selectedScanId'), isFalse);
  });

  test('웹 → 앱 핀 선택 메시지를 읽는다', () {
    final m = parseCarevMapMessage('{"type":"scanSelect","id":"in:35.1701:128.0801"}');
    expect(m, isA<CarevMapScanSelect>());
    expect((m as CarevMapScanSelect).id, 'in:35.1701:128.0801');
    expect(parseCarevMapMessage('{"type":"scanSelect","id":""}'), isNull);
  });

  group('찍은 위치 화면', () {
    setUp(() {
      CarevMapView.debugBuilder = (ctx, payload) => Text('핀 ${(payload?['scans'] as List?)?.length ?? 0}개');
    });
    tearDown(() => CarevMapView.debugBuilder = null);

    testWidgets('시간순 목록과 지도 핀, 거절된 시도 보기 켜기', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: AdminAttendanceScansScreen(date: '2026-12-19', apiService: _Api())));
      await tester.pumpAndSettle();
      expect(find.text('핀 2개'), findsOneWidget); // 출근 묶음 + 퇴근
      expect(find.text('기록 3건'), findsOneWidget);
      await tester.tap(find.text('거절된 시도 보기'));
      await tester.pumpAndSettle();
      expect(find.text('핀 3개'), findsOneWidget);
      expect(find.text('기록 4건'), findsOneWidget);
    });
  });
}
