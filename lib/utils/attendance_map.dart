import 'dart:convert';

import '../models/attendance.dart';

/// 앱 지도(WebView `https://carev.kr/app-map`)에 넘길 내용과 어르신 댁 목록 규칙 — 순수 함수.
/// 약속: window.carevMapShow(payload) · payload는 CONTRACT.md "새 공개 페이지 /app-map".

const String appMapUrl = 'https://carev.kr/app-map';

/// 지도 점 하나 — id는 어르신 id
Map<String, dynamic> mapHomePoint(HomeLocation h) => {
  'id': h.elderlyId,
  'lat': h.latitude,
  'lng': h.longitude,
  'name': h.name,
  if (homeKnownAddress(h) case final a?) 'address': a,
};

/// 관리자 지도 — 위치 있는 모든 댁(이름·주소) + 센터 원 + 고른 댁
Map<String, dynamic> adminMapPayload({
  required List<HomeLocation> homes,
  AttendanceSite? site,
  String? centerLabel,
  int? selectedId,
  int? homeRadiusM,
  String fit = 'all',
}) {
  final located = [
    for (final h in homes)
      if (h.hasLocation) h,
  ];
  final selected = located.any((h) => h.elderlyId == selectedId)
      ? selectedId
      : null;
  return {
    if (site != null && site.hasPoint)
      'center': {
        'lat': site.latitude,
        'lng': site.longitude,
        'radiusM': site.radiusM,
        'label': centerLabel ?? site.label ?? '센터',
      },
    'homes': [for (final h in located) mapHomePoint(h)],
    if (selected != null) 'selectedId': selected,
    if (homeRadiusM != null && homeRadiusM > 0) 'homeRadiusM': homeRadiusM,
    'fit': selected == null && fit == 'selected' ? 'all' : fit,
  };
}

/// 직원이 '어르신 댁에서 멀어요'를 받았을 때 — 내 위치(요청 때 좌표)·가장 가까운 댁·반경 원.
/// 좌표가 모자라면 null(단추를 안 보인다).
Map<String, dynamic>? homeCheckMapPayload({
  required HomeCheckResult result,
  required double? myLat,
  required double? myLng,
  double? accuracyM,
}) {
  if (result.code != HomeCheckCode.outOfRange) return null;
  if (!result.hasElderPoint || myLat == null || myLng == null) return null;
  const id = 1;
  return {
    'homes': [
      {
        'id': id,
        'lat': result.elderLatitude,
        'lng': result.elderLongitude,
        'name': result.elderName ?? '어르신',
      },
    ],
    'selectedId': id,
    if (result.radiusM != null && result.radiusM! > 0)
      'homeRadiusM': result.radiusM,
    'me': {
      'lat': myLat,
      'lng': myLng,
      if (accuracyM != null && accuracyM > 0) 'accuracyM': accuracyM,
    },
    'fit': 'me',
  };
}

/// 앱 → 페이지로 보낼 스크립트. 페이지가 아직 준비 전이면 페이지가 읽어 가도록 줄(queue)에 쌓는다.
String carevMapShowScript(Map<String, dynamic> payload) {
  // U+2028/2029는 JSON에선 괜찮지만 옛 JS 엔진에선 줄 끝으로 읽혀 스크립트가 깨진다
  final json = jsonEncode(
    payload,
  ).replaceAll('\u2028', r'\u2028').replaceAll('\u2029', r'\u2029');
  return '(function(p){'
      'if(window.carevMapShow){window.carevMapShow(p);}'
      'else{(window.__carevMapQueue=window.__carevMapQueue||[]).push(p);}'
      '})($json);';
}

/// 페이지 → 앱 메시지. {type:'ready'} 또는 {type:'select', id}
sealed class CarevMapMessage {
  const CarevMapMessage();
}

class CarevMapReady extends CarevMapMessage {
  const CarevMapReady();
}

/// 출퇴근 핀을 눌렀다(웹 → 앱) — id는 핀(묶음) id
class CarevMapScanSelect extends CarevMapMessage {
  const CarevMapScanSelect(this.id);
  final String id;
}

class CarevMapSelect extends CarevMapMessage {
  const CarevMapSelect(this.id);
  final int id;
}

CarevMapMessage? parseCarevMapMessage(String raw) {
  try {
    final d = jsonDecode(raw);
    if (d is! Map) return null;
    if (d['type'] == 'ready') return const CarevMapReady();
    if (d['type'] == 'scanSelect') {
      final id = d['id'];
      if (id is String && id.isNotEmpty) return CarevMapScanSelect(id);
    }
    if (d['type'] == 'select') {
      final id = d['id'];
      if (id is num) return CarevMapSelect(id.toInt());
    }
  } catch (_) {}
  return null;
}

// ── 어르신 댁 목록 ──

/// 목록·말풍선에 보일 주소 — 어르신 주소 → '지도 위치: …' → '주소 없음'
String? homeKnownAddress(HomeLocation h) => h.address != null
    ? h.address!
    : h.placeAddress != null
    ? '지도 위치: ${h.placeAddress}'
    : null;

String homeAddressLine(HomeLocation h) => homeKnownAddress(h) ?? '주소 없음';

enum HomeListFilter { all, missing }

/// 찾기(이름·주소·지도 위치 부분 일치) + '위치 없음'만 보기. 이름 순.
List<HomeLocation> filterHomes(
  List<HomeLocation> homes, {
  String keyword = '',
  HomeListFilter filter = HomeListFilter.all,
}) {
  final k = keyword.trim().toLowerCase();
  final out = [
    for (final h in homes)
      if ((filter == HomeListFilter.all || !h.hasLocation) &&
          (k.isEmpty ||
              [
                h.name,
                h.address,
                h.placeAddress,
              ].any((f) => (f ?? '').toLowerCase().contains(k))))
        h,
  ];
  out.sort((a, b) => a.name.compareTo(b.name));
  return out;
}

/// WebView가 갈 수 있는 곳 — 메인 프레임은 지도 페이지(https://carev.kr/app-map…)뿐. 하위 프레임(지도 타일 등)은 허용.
bool isAllowedMapNavigation(String url, {required bool isMainFrame}) {
  if (!isMainFrame) return true;
  final u = Uri.tryParse(url);
  if (u == null) return false;
  if (u.scheme == 'about') return url == 'about:blank';
  return u.scheme == 'https' &&
      u.host == 'carev.kr' &&
      (u.path == '/app-map' || u.path.startsWith('/app-map/'));
}
