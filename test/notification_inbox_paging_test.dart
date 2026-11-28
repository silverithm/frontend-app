import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/providers/notification_provider.dart';
import 'package:frontend_app/services/api_service.dart';

Map<String, dynamic> _row(int id, {String type = 'chat', bool read = false}) => {
  'id': id,
  'title': '제목$id',
  'message': '내용',
  'type': type,
  'createdAt': '2026-11-28T09:00:00',
  'isRead': read,
};

/// 서버 알림함을 흉내 낸다 — 종류별로 id 내림차순 [pageSize]개씩
class _FakeInboxApi implements ApiService {
  _FakeInboxApi(this.rows);
  final List<Map<String, dynamic>> rows;
  final List<String> calls = [];
  int pageSize = 2;
  int unread = 5;

  static const kinds = {
    'approval': {'approval'},
    'chat': {'chat'},
  };

  @override
  Future<Map<String, dynamic>> getNotificationInbox({
    String? kind,
    int? beforeId,
    int size = 30,
  }) async {
    calls.add('${kind ?? 'all'}:${beforeId ?? '-'}');
    final matched = rows
        .where((r) => kind == null || kinds[kind]!.contains(r['type']))
        .where((r) => beforeId == null || (r['id'] as int) < beforeId)
        .toList();
    return {
      'notifications': matched.take(pageSize).toList(),
      'hasMore': matched.length > pageSize,
      'unreadCount': unread,
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeInboxApi api;
  late NotificationProvider provider;

  setUp(() {
    api = _FakeInboxApi([
      _row(9),
      _row(8, type: 'approval'),
      _row(7),
      _row(6),
      _row(5, type: 'approval', read: true),
    ]);
    provider = NotificationProvider(apiService: api);
  });

  test('첫 쪽만 받고, 안 읽은 수는 서버 값으로 — 통째로 받지 않는다', () async {
    await provider.loadNotifications();
    expect(provider.notifications.map((n) => n.id), ['9', '8']);
    expect(provider.hasMore, isTrue);
    expect(provider.unreadCount, 5);
    expect(api.calls, ['all:-']);
  });

  test('끝까지 내리면 마지막 id 앞부터 이어 붙이고, 끝나면 더 부르지 않는다', () async {
    await provider.loadNotifications();
    await provider.loadMore();
    await provider.loadMore();
    await provider.loadMore(); // 더 없음
    expect(provider.notifications.map((n) => n.id), ['9', '8', '7', '6', '5']);
    expect(provider.hasMore, isFalse);
    expect(api.calls, ['all:-', 'all:8', 'all:6']);
  });

  test('종류 칩을 바꾸면 그 종류 첫 쪽부터, 종을 다시 열면 전체로', () async {
    await provider.loadNotifications();
    await provider.selectKind(NotificationKind.approval);
    expect(provider.kind, NotificationKind.approval);
    expect(provider.notifications.map((n) => n.id), ['8', '5']);
    expect(provider.hasMore, isFalse);

    await provider.loadNotifications(resetKind: true);
    expect(provider.kind, NotificationKind.all);
    expect(api.calls, ['all:-', 'approval:-', 'all:-']);
  });

  test('하나 읽으면 배지 수가 하나 준다, 모두 읽으면 0', () async {
    await provider.loadNotifications();
    await provider.markAsRead('9');
    expect(provider.unreadCount, 4);
    await provider.markAsRead('9'); // 이미 읽음 — 또 줄지 않는다
    expect(provider.unreadCount, 4);
    await provider.markAllAsRead('3', alsoUserId: 'admin_3');
    expect(provider.unreadCount, 0);
  });
}
