/// 출퇴근 하루 현황 지도 — 서버 `GET /v1/attendance/scans`를 앱 지도(/app-map)의 핀과 목록으로 바꾸는 순수 규칙.
/// 웹 lib/attendanceScanMap.ts와 같은 규칙(같은 종류·같은 자리 ≈10m는 숫자로 묶는다).
library;

enum ScanKind { inn, out, pending, notice, rejected }

ScanKind _kindOf(String? v) => switch (v) {
  'IN' => ScanKind.inn,
  'OUT' => ScanKind.out,
  'PENDING' => ScanKind.pending,
  'NOTICE' => ScanKind.notice,
  _ => ScanKind.rejected,
};

const _kindText = {
  ScanKind.inn: '출근',
  ScanKind.out: '퇴근',
  ScanKind.pending: '확인 대기',
  ScanKind.notice: '안내',
  ScanKind.rejected: '거절',
};

class AttendanceScan {
  const AttendanceScan({
    required this.id,
    required this.time,
    required this.personKey,
    required this.name,
    required this.admin,
    required this.kind,
    required this.reason,
    required this.method,
    required this.elderName,
    required this.latitude,
    required this.longitude,
    required this.distanceM,
  });

  final int id;
  final String time;
  final String? personKey;
  final String name;
  final bool admin;
  final ScanKind kind;
  final String? reason;
  final String method; // QR | HOME
  final String? elderName;
  final double? latitude;
  final double? longitude;
  final int? distanceM;

  factory AttendanceScan.fromJson(Map<String, dynamic> j) => AttendanceScan(
    id: (j['id'] as num?)?.toInt() ?? 0,
    time: j['time']?.toString() ?? '',
    personKey: j['personKey']?.toString(),
    name: j['name']?.toString() ?? '',
    admin: j['admin'] == true,
    kind: _kindOf(j['kind']?.toString()),
    reason: j['reason']?.toString(),
    method: j['method']?.toString() == 'HOME' ? 'HOME' : 'QR',
    elderName: j['elderName']?.toString(),
    latitude: (j['latitude'] as num?)?.toDouble(),
    longitude: (j['longitude'] as num?)?.toDouble(),
    distanceM: (j['distanceM'] as num?)?.toInt(),
  );

  bool get hasPosition => latitude != null && longitude != null;
  bool get isAttempt => kind == ScanKind.rejected || kind == ScanKind.notice;

  /// "홍길동 · 출근 08:09 · QR · 기관에서 32m"
  String get label {
    final what = kind == ScanKind.rejected
        ? '거절${reason != null ? '($reason)' : ''}'
        : _kindText[kind]!;
    final where = method == 'HOME' ? '어르신 댁' : 'QR';
    final base = method == 'HOME'
        ? (elderName != null ? '$elderName 어르신 댁' : '어르신 댁')
        : '기관';
    final dist = distanceM != null ? ' · $base에서 ${distanceM}m' : '';
    return '$name · $what $time · $where$dist';
  }
}

/// 같은 자리·같은 종류 묶음 — 지도 핀 하나
class ScanCluster {
  ScanCluster(this.id, this.kind, this.lat, this.lng);
  final String id;
  final String kind; // in | out | pending | rejected
  final double lat;
  final double lng;
  final List<AttendanceScan> items = [];
}

String _markerKind(ScanKind k) => switch (k) {
  ScanKind.inn => 'in',
  ScanKind.out => 'out',
  ScanKind.pending => 'pending',
  _ => 'rejected',
};

List<AttendanceScan> visibleScans(
  List<AttendanceScan> scans,
  bool showAttempts,
) => showAttempts ? scans : [for (final s in scans) if (!s.isAttempt) s];

List<ScanCluster> clusterScans(List<AttendanceScan> scans) {
  final map = <String, ScanCluster>{};
  for (final s in scans) {
    if (!s.hasPosition) continue;
    final kind = _markerKind(s.kind);
    final id = '$kind:${s.latitude!.toStringAsFixed(4)}:${s.longitude!.toStringAsFixed(4)}';
    map.putIfAbsent(id, () => ScanCluster(id, kind, s.latitude!, s.longitude!)).items.add(s);
  }
  return map.values.toList();
}

String? clusterIdOf(List<ScanCluster> clusters, int scanId) {
  for (final c in clusters) {
    if (c.items.any((s) => s.id == scanId)) return c.id;
  }
  return null;
}

/// 앱 지도(/app-map)에 넘길 내용 — 기관 원 + 핀. 고른 핀이 있으면 그 핀만 강조한다.
Map<String, dynamic> scanMapPayload({
  required Map<String, dynamic>? site,
  required List<AttendanceScan> scans,
  required bool showAttempts,
  String? selectedClusterId,
  List<Map<String, dynamic>> homes = const [],
}) {
  final clusters = clusterScans(visibleScans(scans, showAttempts));
  final hasSite = site != null &&
      site['configured'] == true &&
      site['latitude'] is num &&
      site['longitude'] is num;
  return {
    if (hasSite)
      'center': {
        'lat': site['latitude'],
        'lng': site['longitude'],
        'radiusM': site['radiusM'] ?? 100,
        'label': site['addressLabel'] ?? '센터',
      },
    'homes': homes,
    'scans': [
      for (final c in clusters)
        {
          'id': c.id,
          'lat': c.lat,
          'lng': c.lng,
          'kind': c.kind,
          'count': c.items.length,
          'label': c.items.map((s) => s.label).join('\n'),
        },
    ],
    if (selectedClusterId != null && clusters.any((c) => c.id == selectedClusterId))
      'selectedScanId': selectedClusterId,
    'fit': 'all',
  };
}
