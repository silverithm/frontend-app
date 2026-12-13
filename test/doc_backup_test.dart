import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/services/storage_service.dart';
import 'package:frontend_app/utils/doc_draft_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Mem implements DocBackupStorage {
  final map = <String, String>{};
  @override
  String? read(String key) => map[key];
  @override
  Future<void> write(String key, String value) async => map[key] = value;
  @override
  Future<void> delete(String key) async => map.remove(key);
  @override
  Iterable<String> keys() => map.keys;
}

void main() {
  late _Mem mem;
  var now = DateTime(2026, 12, 14, 10);
  late DocBackupStore store;
  setUp(() {
    mem = _Mem();
    now = DateTime(2026, 12, 14, 10);
    store = DocBackupStore(mem, now: () => now);
  });

  test('키 — 회사:사용자:문서 번호(없으면 양식 번호)', () {
    expect(
      docBackupKey(companyId: '1', userId: '12', requestId: 7),
      'carev-doc:1:12:7',
    );
    expect(
      docBackupKey(companyId: '1', userId: '12', templateId: 3),
      'carev-doc:1:12:t3',
    );
  });

  test('저장하고 다시 읽는다', () async {
    await store.save(
      'carev-doc:1:12:7',
      html: '<p>글</p>',
      title: '제목',
      docRev: 3,
    );
    final b = (await store.load('carev-doc:1:12:7'))!;
    expect(b.html, '<p>글</p>');
    expect(b.title, '제목');
    expect(b.docRev, 3);
  });

  test('7일이 지나면 열 때 지워진다', () async {
    await store.save('carev-doc:1:12:7', html: '<p>글</p>');
    now = now.add(const Duration(days: 6, hours: 23));
    expect(await store.load('carev-doc:1:12:7'), isNotNull);
    now = now.add(const Duration(hours: 2));
    expect(await store.load('carev-doc:1:12:7'), isNull);
    expect(mem.map, isEmpty);
  });

  test('깨진 값은 지우고 null', () async {
    mem.map['carev-doc:1:12:7'] = '{깨짐';
    expect(await store.load('carev-doc:1:12:7'), isNull);
    expect(mem.map, isEmpty);
  });

  test('purgeExpired — 만료·깨진 것만 지우고 다른 키는 건드리지 않는다', () async {
    await store.save('carev-doc:1:12:1', html: 'a');
    now = now.add(const Duration(days: 8));
    await store.save('carev-doc:1:12:2', html: 'b'); // 새것
    mem.map['carev-doc:1:12:3'] = 'zzz';
    mem.map['user_data'] = '{}';
    final n = await store.purgeExpired();
    expect(n, 2);
    expect(mem.map.keys.toSet(), {'carev-doc:1:12:2', 'user_data'});
  });

  test('clearAll(로그아웃) — 백업만 전부 지운다', () async {
    await store.save('carev-doc:1:12:1', html: 'a');
    await store.save('carev-doc:2:99:t5', html: 'b');
    mem.map['token'] = 'x';
    await store.clearAll();
    expect(mem.map.keys.toList(), ['token']);
  });

  test('실제 저장소 — 로그아웃(StorageService.clear)이 문서 백업을 지운다', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.init();
    await storage.docBackups.save(
      docBackupKey(companyId: '1', userId: '12', requestId: 7),
      html: '<p>글</p>',
    );
    expect(await storage.docBackups.load('carev-doc:1:12:7'), isNotNull);
    await storage.clear(); // 로그아웃
    expect(await storage.docBackups.load('carev-doc:1:12:7'), isNull);
    expect(storage.allKeys().where((k) => k.startsWith('carev-doc:')), isEmpty);
  });
}
