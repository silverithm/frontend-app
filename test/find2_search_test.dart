import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/chat_room.dart';
import 'package:frontend_app/models/schedule.dart';
import 'package:frontend_app/screens/schedule_search_screen.dart';
import 'package:frontend_app/services/api_service.dart';
import 'package:frontend_app/utils/chat_room_search.dart';
import 'package:frontend_app/utils/schedule_search.dart';

ChatRoom _room(int id, String name, {List<String> people = const []}) => ChatRoom(
  id: id,
  name: name,
  companyId: 1,
  createdBy: '1',
  createdByName: '시설장',
  createdAt: DateTime(2026, 11, 1),
  avatars: [for (final p in people) ChatRoomAvatar(userId: p, userName: p)],
);

Schedule _schedule(int id, String title, DateTime day, {String? time, bool allDay = false}) =>
    Schedule(
      id: id,
      title: title,
      category: 'MEETING',
      startDate: day,
      startTime: time,
      isAllDay: allDay,
      companyId: 1,
    );

class _FakeScheduleApi implements ApiService {
  final List<Map<String, String?>> calls = [];
  List<Map<String, dynamic>> result = [];

  @override
  Future<Map<String, dynamic>> getSchedules({
    required String companyId,
    String? startDate,
    String? endDate,
    String? category,
    int? labelId,
    String? searchQuery,
  }) async {
    calls.add({'start': startDate, 'end': endDate, 'q': searchQuery});
    return {'schedules': result};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('채팅방 목록 검색', () {
    final rooms = [
      _room(1, '전체 공지방', people: ['김민지', '이수나']),
      _room(2, '조리실', people: ['오하늘']),
      _room(3, 'Night Shift'),
    ];

    test('빈 검색어면 그대로(같은 순서)', () {
      expect(filterChatRooms(rooms, '  '), same(rooms));
    });

    test('방 이름·참여자 이름, 대소문자·앞뒤 공백 무시', () {
      expect(filterChatRooms(rooms, '조리').map((r) => r.id), [2]);
      expect(filterChatRooms(rooms, ' 이수나 ').map((r) => r.id), [1]);
      expect(filterChatRooms(rooms, 'night').map((r) => r.id), [3]);
      expect(filterChatRooms(rooms, '없는방'), isEmpty);
    });
  });

  group('일정 검색', () {
    test('범위는 오늘 기준 2년 전 ~ 1년 뒤(웹과 같다)', () {
      final r = scheduleSearchRange(DateTime(2026, 11, 28));
      expect(r.startDate, '2024-11-28');
      expect(r.endDate, '2027-11-28');
    });

    test('달은 최신부터, 달 안은 날짜·시간 순(종일 먼저)', () {
      final groups = groupSchedulesByMonth([
        _schedule(1, '9월 회의', DateTime(2026, 9, 3), time: '14:00'),
        _schedule(2, '11월 오후', DateTime(2026, 11, 5), time: '15:00'),
        _schedule(3, '11월 종일', DateTime(2026, 11, 5), allDay: true),
        _schedule(4, '11월 초', DateTime(2026, 11, 1), time: '09:00'),
        _schedule(5, '작년 12월', DateTime(2025, 12, 24)),
      ]);
      expect(groups.map((g) => g.label), ['2026년 11월', '2026년 9월', '2025년 12월']);
      expect(groups.first.items.map((s) => s.id), [4, 3, 2]);
    });

    testWidgets('검색어를 넣으면 범위와 함께 찾고, 누르면 그 일정을 돌려준다', (tester) async {
      final api = _FakeScheduleApi()
        ..result = [
          {
            'id': 7,
            'title': '가족 간담회',
            'category': 'EVENT',
            'startDate': '2026-03-14',
            'startTime': '10:00:00',
            'isAllDay': false,
            'companyId': 1,
          },
        ];
      Schedule? picked;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await Navigator.of(context).push<Schedule>(
                MaterialPageRoute(
                  builder: (_) => ScheduleSearchScreen(companyId: '1', api: api),
                ),
              );
            },
            child: const Text('열기'),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.text('지난 일정도 찾을 수 있어요'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '간담회');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(api.calls.single['q'], '간담회');
      expect(api.calls.single['start'], isNotNull);
      expect(find.text('2026년 3월 · 1건'), findsOneWidget);
      await tester.tap(find.text('가족 간담회'));
      await tester.pumpAndSettle();
      expect(picked?.id, 7);
    });

    testWidgets('결과가 없으면 안내, 지우면 처음 안내로', (tester) async {
      final api = _FakeScheduleApi();
      await tester.pumpWidget(MaterialApp(
        home: ScheduleSearchScreen(companyId: '1', api: api),
      ));
      await tester.enterText(find.byType(TextField), '없는일정');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('찾는 일정이 없어요'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(find.text('지난 일정도 찾을 수 있어요'), findsOneWidget);
    });
  });
}
