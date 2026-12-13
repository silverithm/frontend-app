/// 문서형 결재 — 폰 안 임시 백업(계약서 §3.4·§4).
///
/// 임시저장이 서버에 못 닿거나(오프라인·충돌) 앱이 꺼져도 쓰던 글을 잃지 않게
/// 문서별 키로 SharedPreferences에 적어 둔다. 로그아웃 때는 `StorageService.clear()`가
/// 모두 지우고(사용자 데이터 전체 삭제), 7일이 지난 것은 열 때 지운다.
library;

import 'dart:convert';

/// 백업 한 건의 수명
const Duration docBackupLifetime = Duration(days: 7);

/// 키 접두 — 이 접두의 값만 백업이다
const String docBackupPrefix = 'carev-doc:';

/// `carev-doc:{companyId}:{userId}:{requestId|t<templateId>}`
String docBackupKey({
  required String companyId,
  required String userId,
  int? requestId,
  int? templateId,
}) {
  final target = requestId != null ? '$requestId' : 't${templateId ?? 0}';
  return '$docBackupPrefix$companyId:$userId:$target';
}

class DocBackup {
  const DocBackup({
    required this.html,
    required this.savedAt,
    this.title = '',
    this.docRev,
  });

  final String html;
  final DateTime savedAt;
  final String title;

  /// 백업을 만들 때 서버 번호 — 이어쓰기 때 충돌 감지에 쓴다
  final int? docRev;

  Map<String, dynamic> toJson() => {
    'html': html,
    'savedAt': savedAt.toUtc().toIso8601String(),
    'title': title,
    if (docRev != null) 'docRev': docRev,
  };

  /// 깨졌거나 모양이 다르면 null
  static DocBackup? fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final d = json.decode(raw);
      if (d is! Map) return null;
      final html = d['html'];
      final at = DateTime.tryParse('${d['savedAt']}');
      if (html is! String || at == null) return null;
      final rev = d['docRev'];
      return DocBackup(
        html: html,
        savedAt: at,
        title: d['title'] is String ? d['title'] as String : '',
        docRev: rev is num ? rev.toInt() : null,
      );
    } catch (_) {
      return null;
    }
  }

  bool isExpired(DateTime now) => now.difference(savedAt) > docBackupLifetime;
}

/// 글자 저장소 — StorageService가 이 모양을 채운다(시험에선 메모리 구현)
abstract class DocBackupStorage {
  String? read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Iterable<String> keys();
}

class DocBackupStore {
  DocBackupStore(this._storage, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final DocBackupStorage _storage;
  final DateTime Function() _now;

  Future<void> save(
    String key, {
    required String html,
    String title = '',
    int? docRev,
  }) => _storage.write(
    key,
    json.encode(
      DocBackup(
        html: html,
        savedAt: _now(),
        title: title,
        docRev: docRev,
      ).toJson(),
    ),
  );

  /// 만료됐거나 깨졌으면 지우고 null
  Future<DocBackup?> load(String key) async {
    final b = DocBackup.fromJsonString(_storage.read(key));
    if (b == null) {
      if (_storage.read(key) != null) await _storage.delete(key);
      return null;
    }
    if (b.isExpired(_now())) {
      await _storage.delete(key);
      return null;
    }
    return b;
  }

  Future<void> remove(String key) => _storage.delete(key);

  /// 7일 지난 것·깨진 것을 모두 지운다(앱이 문서 화면을 열 때 한 번)
  Future<int> purgeExpired() async {
    var n = 0;
    for (final k in _storage.keys().toList()) {
      if (!k.startsWith(docBackupPrefix)) continue;
      final b = DocBackup.fromJsonString(_storage.read(k));
      if (b == null || b.isExpired(_now())) {
        await _storage.delete(k);
        n++;
      }
    }
    return n;
  }

  /// 백업을 전부 지운다(로그아웃)
  Future<void> clearAll() async {
    for (final k in _storage.keys().toList()) {
      if (k.startsWith(docBackupPrefix)) await _storage.delete(k);
    }
  }
}
