import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/attendance.dart';
import 'package:frontend_app/screens/admin_attendance_homes_screen.dart';
import 'package:frontend_app/providers/attendance_provider.dart';
import 'package:frontend_app/screens/attendance_map_screen.dart';
import 'package:frontend_app/widgets/attendance/home_check_flow.dart';
import 'package:provider/provider.dart';

import 'support/attendance_fakes.dart';
import 'package:frontend_app/utils/attendance_home.dart';
import 'package:frontend_app/utils/attendance_map.dart';
import 'package:frontend_app/widgets/attendance/carev_map_view.dart';

HomeLocation _h(
  int id,
  String name, {
  double? lat,
  double? lng,
  String? address,
  String? place,
}) => HomeLocation(
  elderlyId: id,
  name: name,
  latitude: lat,
  longitude: lng,
  address: address,
  placeAddress: place,
);

class _HomesApi extends FakeAttendanceApi {
  @override
  Future<Map<String, dynamic>> getAttendanceHomes() async => {
    'radiusM': 100,
    'rows': [
      {
        'elderlyId': 1,
        'name': '김순자',
        'latitude': 35.1,
        'longitude': 128.1,
        'placeAddress': '경남 진주시 주약동 123-4',
      },
      {
        'elderlyId': 2,
        'name': '이정자',
        'latitude': 35.2,
        'longitude': 128.2,
        'address': '경남 진주시 대학로 1',
      },
      {'elderlyId': 3, 'name': '박말순'},
    ],
  };

  @override
  Future<Map<String, dynamic>> getAttendanceSite() async => {
    'latitude': 35.15,
    'longitude': 128.15,
    'radiusM': 50,
    'addressLabel': '센터',
  };
}

void main() {
  group('지도 내용', () {
    test('관리자 지도 — 위치 있는 댁만, 센터 원, 고른 댁', () {
      final p = adminMapPayload(
        homes: [
          _h(1, '김순자', lat: 35.1, lng: 128.1, place: '경남 진주시 주약동 123-4'),
          _h(2, '이정자', lat: 35.2, lng: 128.2, address: '대학로 1'),
          _h(3, '박말순'),
        ],
        site: const AttendanceSite(
          latitude: 35.15,
          longitude: 128.15,
          radiusM: 50,
          label: '센터',
        ),
        centerLabel: '숲속 데이케어센터',
        selectedId: 2,
        homeRadiusM: 100,
        fit: 'selected',
      );
      final homes = p['homes'] as List;
      expect(homes.length, 2);
      expect((homes.first as Map)['address'], '지도 위치: 경남 진주시 주약동 123-4');
      expect((homes.last as Map)['address'], '대학로 1');
      expect(p['selectedId'], 2);
      expect(p['homeRadiusM'], 100);
      expect((p['center'] as Map)['radiusM'], 50);
      expect((p['center'] as Map)['label'], '숲속 데이케어센터');
      expect(p['fit'], 'selected');
      // JSON으로 직렬화돼야 한다
      expect(() => jsonEncode(p), returnsNormally);
    });

    test('위치 없는 댁을 골랐으면 selectedId를 빼고 fit은 all', () {
      final p = adminMapPayload(
        homes: [_h(3, '박말순')],
        selectedId: 3,
        fit: 'selected',
      );
      expect(p.containsKey('selectedId'), isFalse);
      expect(p['fit'], 'all');
      expect(p.containsKey('center'), isFalse);
    });

    test('직원 지도 — 내 위치·가장 가까운 댁·반경, 좌표 없으면 null', () {
      const r = HomeCheckResult(
        code: HomeCheckCode.outOfRange,
        distanceM: 182,
        radiusM: 100,
        elderName: '김순자',
        elderLatitude: 35.1,
        elderLongitude: 128.1,
      );
      final p = homeCheckMapPayload(
        result: r,
        myLat: 35.101,
        myLng: 128.102,
        accuracyM: 12,
      )!;
      expect((p['homes'] as List).single['name'], '김순자');
      expect(p['selectedId'], (p['homes'] as List).single['id']);
      expect(p['homeRadiusM'], 100);
      expect((p['me'] as Map)['accuracyM'], 12);
      expect(p['fit'], 'me');
      expect(homeCheckMapPayload(result: r, myLat: null, myLng: null), isNull);
      expect(
        homeCheckMapPayload(
          result: const HomeCheckResult(code: HomeCheckCode.outOfRange),
          myLat: 1,
          myLng: 2,
        ),
        isNull,
      );
      expect(
        homeCheckMapPayload(
          result: const HomeCheckResult(
            code: HomeCheckCode.checkIn,
            elderLatitude: 1,
            elderLongitude: 2,
          ),
          myLat: 1,
          myLng: 2,
        ),
        isNull,
      );
    });

    test('스크립트 — 페이지가 없으면 줄에 쌓는다 · 따옴표가 있어도 깨지지 않는다', () {
      final s = carevMapShowScript({
        'homes': [
          {
            'id': 1,
            'lat': 1.0,
            'lng': 2.0,
            'name': "김'순자\"",
            'address': '가\n나',
          },
        ],
      });
      expect(s, contains('window.carevMapShow'));
      expect(s, contains('__carevMapQueue'));
      expect(s, isNot(contains('\n')));
    });

    test('페이지 → 앱 메시지', () {
      expect(parseCarevMapMessage('{"type":"ready"}'), isA<CarevMapReady>());
      final sel = parseCarevMapMessage('{"type":"select","id":7}');
      expect((sel as CarevMapSelect).id, 7);
      expect(parseCarevMapMessage('nope'), isNull);
      expect(parseCarevMapMessage('{"type":"x"}'), isNull);
    });
  });

  group('어르신 댁 목록', () {
    final homes = [
      _h(1, '김순자', lat: 1, lng: 2, place: '경남 진주시 주약동 123-4'),
      _h(2, '이정자', lat: 1, lng: 2, address: '대학로 1'),
      _h(3, '박말순'),
    ];
    test('주소 순서: 어르신 주소 → 지도 위치 → 주소 없음', () {
      expect(homeAddressLine(homes[0]), '지도 위치: 경남 진주시 주약동 123-4');
      expect(homeAddressLine(homes[1]), '대학로 1');
      expect(homeAddressLine(homes[2]), '주소 없음');
    });

    test('찾기·위치 없음만 보기', () {
      expect(filterHomes(homes, keyword: '주약동').map((h) => h.name), ['김순자']);
      expect(filterHomes(homes, keyword: ' 대학로').map((h) => h.name), ['이정자']);
      expect(
        filterHomes(homes, filter: HomeListFilter.missing).map((h) => h.name),
        ['박말순'],
      );
      expect(filterHomes(homes).length, 3);
    });

    test('응답 — 새 서버 필드 없으면 null, 개수', () {
      final l = HomeLocations.fromJson({
        'radiusM': 100,
        'rows': [
          {'elderlyId': 1, 'name': 'a', 'latitude': 1.5, 'longitude': 2},
          {'elderlyId': 2, 'name': 'b'},
        ],
      });
      expect((l.located, l.missing, l.radiusM), (1, 1, 100));
      expect(l.rows.first.placeAddress, isNull);
    });
  });

  group('결과 시트 — 지도에서 보기', () {
    const near = HomeCheckResult(
      code: HomeCheckCode.outOfRange,
      distanceM: 182,
      radiusM: 100,
      elderName: '김순자',
      elderLatitude: 35.1,
      elderLongitude: 128.1,
    );
    test('좌표가 둘 다 있을 때만 단추', () {
      expect(homeCheckResultView(near, hasMyPoint: true).mapLabel, '지도에서 보기');
      expect(homeCheckResultView(near).mapLabel, isNull);
      expect(
        homeCheckResultView(
          const HomeCheckResult(code: HomeCheckCode.outOfRange),
          hasMyPoint: true,
        ).mapLabel,
        isNull,
      );
    });

    test('응답에서 좌표 읽기', () {
      final r = HomeCheckResult.fromJson({
        'result': 'OUT_OF_RANGE',
        'elderLatitude': 35.1,
        'elderLongitude': '128.1',
      });
      expect(r.hasElderPoint, isTrue);
      expect(r.elderLongitude, 128.1);
      expect(
        HomeCheckResult.fromJson({'result': 'OUT_OF_RANGE'}).hasElderPoint,
        isFalse,
      );
    });
  });

  group('관리자 어르신 댁 위치 화면', () {
    setUp(() {
      CarevMapView.debugBuilder = (ctx, payload) => Container(
        key: const ValueKey('map-placeholder'),
        alignment: Alignment.center,
        child: Text(
          '지도 ${(payload?['homes'] as List?)?.length ?? 0}곳 고름 ${payload?['selectedId']}',
        ),
      );
    });
    tearDown(() => CarevMapView.debugBuilder = null);

    testWidgets('지도 + 목록 — 줄을 누르면 고른 댁이 지도로 간다', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: AdminAttendanceHomesScreen(apiService: _HomesApi())),
      );
      await tester.pumpAndSettle();
      expect(find.text('지도 2곳 고름 null'), findsOneWidget);
      expect(find.text('위치 있음 2 · 없음 1'), findsOneWidget);
      expect(find.text('지도 위치: 경남 진주시 주약동 123-4'), findsOneWidget);
      expect(find.text('주소 없음'), findsOneWidget);
      // 위치 없음만
      await tester.tap(find.text('위치 없음 1'));
      await tester.pumpAndSettle();
      expect(find.text('박말순'), findsOneWidget);
      expect(find.text('김순자'), findsNothing);
      await tester.tap(find.text('위치 없음 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이정자'));
      await tester.pumpAndSettle();
      expect(find.text('지도 2곳 고름 2'), findsOneWidget);
    });
  });

  group('어르신 댁 출퇴근 흐름 — 지도에서 보기', () {
    setUp(() {
      CarevMapView.debugBuilder = (ctx, payload) => Container(
        key: const ValueKey('map-placeholder'),
        alignment: Alignment.center,
        child: Text('지도 ${(payload?['homes'] as List?)?.length ?? 0}곳'),
      );
    });
    tearDown(() => CarevMapView.debugBuilder = null);

    Future<void> run(WidgetTester tester, Map<String, dynamic> resp) async {
      final api = FakeAttendanceApi()..homeResponses = [resp];
      final provider = AttendanceProvider(
        apiService: api,
        locationReader: FakeLocationReader(okFix()),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => HomeCheckFlow.run(context),
                  child: const Text('찍기'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('찍기'));
      await tester.pumpAndSettle();
    }

    testWidgets('댁에서 멀고 좌표가 있으면 단추 → 지도 화면 → 닫으면 같은 시트', (tester) async {
      await run(tester, {
        'result': 'OUT_OF_RANGE',
        'distanceM': 182,
        'radiusM': 100,
        'elderName': '김순자',
        'elderLatitude': 35.1,
        'elderLongitude': 128.1,
      });
      expect(find.text('지도에서 보기'), findsOneWidget);
      await tester.tap(find.text('지도에서 보기'));
      await tester.pumpAndSettle();
      expect(find.byType(AttendanceMapScreen), findsOneWidget);
      expect(find.text('지도 1곳'), findsOneWidget);
      expect(find.text('가장 가까운 김순자 어르신 댁까지 182m예요.'), findsOneWidget);
      await tester.tap(find.byTooltip('뒤로 가기'));
      await tester.pumpAndSettle();
      expect(find.text('어르신 댁에서 멀어요'), findsOneWidget);
    });

    testWidgets('좌표가 없으면 단추가 없다', (tester) async {
      await run(tester, {
        'result': 'OUT_OF_RANGE',
        'distanceM': 182,
        'radiusM': 100,
        'elderName': '김순자',
      });
      expect(find.text('어르신 댁에서 멀어요'), findsOneWidget);
      expect(find.text('지도에서 보기'), findsNothing);
    });
  });

  group('Gemini 리뷰 보완 — WebView 안전', () {
    test('스크립트에 U+2028·U+2029가 그대로 들어가지 않는다', () {
      final s = carevMapShowScript({
        'homes': [
          {'id': 1, 'lat': 1.0, 'lng': 2.0, 'name': 'a\u2028b\u2029c'},
        ],
      });
      expect(s.contains('\u2028'), isFalse);
      expect(s.contains('\u2029'), isFalse);
      expect(s, contains(r'\u2028'));
    });

    test('좌표가 NaN·무한대면 없는 값으로 읽는다(jsonEncode가 터지지 않게)', () {
      final r = HomeCheckResult.fromJson({
        'result': 'OUT_OF_RANGE',
        'elderLatitude': double.nan,
        'elderLongitude': double.infinity,
      });
      expect(r.hasElderPoint, isFalse);
    });

    test('메인 프레임은 지도 페이지 밖으로 못 간다', () {
      bool ok(String u, {bool main = true}) =>
          isAllowedMapNavigation(u, isMainFrame: main);
      expect(ok(appMapUrl), isTrue);
      expect(ok('https://carev.kr/app-map?x=1'), isTrue);
      expect(ok('https://carev.kr/login'), isFalse);
      expect(ok('https://evil.example/app-map'), isFalse);
      expect(ok('http://carev.kr/app-map'), isFalse);
      expect(ok('https://carev.kr.evil.com/app-map'), isFalse);
      expect(ok('about:blank'), isTrue);
      expect(ok('https://map.kakao.com/', main: false), isTrue);
    });
  });

  group('Gemini 리뷰 보완 — 지도 위젯', () {
    testWidgets(
      '같은 내용의 payload가 새 Map으로 와도 다시 보내지 않는다(키 입력마다 지도가 다시 맞춰지지 않게)',
      (tester) async {
        // debugBuilder가 있으면 WebView를 안 쓰므로 비교 규칙만 단위로 확인한다
        final a = carevMapShowScript({'homes': [], 'fit': 'all'});
        final b = carevMapShowScript({'homes': [], 'fit': 'all'});
        expect(a, b);
        expect(a, isNot(carevMapShowScript({'homes': [], 'fit': 'none'})));
      },
    );
  });
}
