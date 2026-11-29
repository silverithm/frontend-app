import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/chat_task.dart';
import 'package:frontend_app/models/work_task.dart';
import 'package:frontend_app/services/chat_outbox.dart';
import 'package:frontend_app/utils/chat_task_strip.dart';
import 'package:frontend_app/widgets/chat/chat_task_strip.dart';
import 'package:frontend_app/widgets/chat/make_task_sheet.dart';

ChatTask _task({
  String status = 'ASSIGNED',
  List<Map<String, String>> assignees = const [
    {'id': '12', 'name': '김민지'},
    {'id': '13', 'name': '이서연'},
  ],
  int progress = 60,
  String? due,
  int? workTaskId = 77,
}) => ChatTask.fromJson({
  'id': 1,
  'teams': ['요양팀'],
  'status': status,
  'assignees': assignees,
  'progress': progress,
  'dueDate': due,
  'workTaskId': workTaskId,
});

void main() {
  group('ChatTask 새 필드', () {
    test('읽고 다시 쓴다', () {
      final t = _task(due: '2026-11-30');
      expect(t.assignees.length, 2);
      expect(t.progress, 60);
      expect(t.dueDate, DateTime(2026, 11, 30));
      expect(t.workTaskId, 77);
      final back = ChatTask.fromJson(t.toJson());
      expect(back.dueDate, DateTime(2026, 11, 30));
      expect(back.assignees.last.name, '이서연');
    });
    test('옛 서버(필드 없음)는 채팅이 기억한 한 명으로', () {
      final t = ChatTask.fromJson({
        'id': 1,
        'status': 'ASSIGNED',
        'assigneeId': '12',
        'assigneeName': '김민지',
      });
      expect(t.allAssignees.single.name, '김민지');
      expect(t.progress, 0);
      expect(t.workTaskId, isNull);
    });
  });

  group('담당 알약 글', () {
    test('외 N · 진행률', () {
      expect(chatTaskAssignedLabel(_task(), '99'), '담당 김민지 외 1 · 60%');
      expect(
        chatTaskAssignedLabel(_task(assignees: const [{'id': '12', 'name': '김민지'}], progress: 0), '99'),
        '담당 김민지',
      );
    });
    test('0%·100%에는 퍼센트를 붙이지 않는다', () {
      expect(chatTaskAssignedLabel(_task(progress: 0), '99'), '담당 김민지 외 1');
      expect(chatTaskAssignedLabel(_task(progress: 100), '99'), '담당 김민지 외 1');
    });
    test('내가 담당이면 내가 맡음', () {
      expect(chatTaskAssignedLabel(_task(), '13'), '내가 맡음 외 1 · 60%');
      expect(
        chatTaskAssignedLabel(_task(assignees: const [{'id': '13', 'name': '이서연'}], progress: 0), '13'),
        '내가 맡음',
      );
    });
  });

  test('담당자 누구든 완료·되돌리기를 할 수 있다(두 번째 담당자도)', () {
    final spec = chatTaskStripSpec(
      _task(),
      viewer: const ChatTaskViewer(myId: '13', senderId: '20'),
    );
    expect(spec.actions, contains(ChatTaskAction.complete));
    final stranger = chatTaskStripSpec(
      _task(),
      viewer: const ChatTaskViewer(myId: '55', senderId: '20'),
    );
    expect(stranger.actions, isEmpty);
  });

  group('기한 칩', () {
    final today = DateTime(2026, 11, 29);
    test('~월/일, 지나면 기한 지남, 끝난 업무엔 없음', () {
      expect(chatTaskDueChip(_task(due: '2026-11-30'), today)!.text, '~11/30');
      expect(chatTaskDueChip(_task(due: '2026-11-29'), today)!.overdue, isFalse);
      final late = chatTaskDueChip(_task(due: '2026-11-28'), today)!;
      expect(late.text, '기한 지남');
      expect(late.overdue, isTrue);
      expect(chatTaskDueChip(_task(due: '2026-11-28', status: 'DONE'), today), isNull);
      expect(chatTaskDueChip(_task(), today), isNull);
    });
  });

  group('기한 프리셋', () {
    final mon = DateTime(2026, 11, 23); // 월
    final thu = DateTime(2026, 11, 26);
    final sun = DateTime(2026, 11, 29);
    test('이번 주 금은 월~수에만', () {
      expect(chatTaskDuePresets(mon), contains(ChatTaskDuePreset.friday));
      expect(chatTaskDuePresets(thu), isNot(contains(ChatTaskDuePreset.friday)));
      expect(chatTaskDuePresets(sun), isNot(contains(ChatTaskDuePreset.friday)));
    });
    test('날짜로 바꾼다', () {
      expect(resolveChatTaskDue(ChatTaskDuePreset.none, mon), isNull);
      expect(resolveChatTaskDue(ChatTaskDuePreset.today, mon), DateTime(2026, 11, 23));
      expect(resolveChatTaskDue(ChatTaskDuePreset.tomorrow, sun), DateTime(2026, 11, 30));
      expect(resolveChatTaskDue(ChatTaskDuePreset.friday, mon), DateTime(2026, 11, 27));
      expect(
        resolveChatTaskDue(ChatTaskDuePreset.custom, mon, custom: DateTime(2026, 12, 3, 15)),
        DateTime(2026, 12, 3),
      );
      expect(resolveChatTaskDue(ChatTaskDuePreset.custom, mon), isNull);
    });
    test('보낼 글자', () {
      expect(chatTaskDueWire(DateTime(2026, 1, 5)), '2026-01-05');
      expect(chatTaskDueWire(null), isNull);
    });
  });

  test('OutboxEntry는 taskDueDate도 지킨다', () {
    final e = OutboxEntry(
      localId: 'l',
      clientMessageId: 'c',
      roomId: 1,
      senderId: '1',
      senderName: 'a',
      content: '@요양팀 x',
      asTask: true,
      taskDueDate: '2026-11-30',
      createdAt: DateTime(2026, 11, 29),
    );
    expect(OutboxEntry.fromJson(e.toJson()).taskDueDate, '2026-11-30');
    expect(e.asInSession().taskDueDate, '2026-11-30');
  });

  test('WorkTask 채팅 출처', () {
    final base = {'id': 1, 'content': 'x', 'importance': 'NORMAL', 'progress': 0};
    final linked = WorkTask.fromJson({
      ...base,
      'sourceChatRoomId': 3,
      'sourceChatMessageId': 9,
      'sourceChatRoomName': '요양보호사 1팀',
      'canOpenSourceChat': true,
    });
    expect(linked.hasSourceChat, isTrue);
    expect(linked.sourceChatRoomName, '요양보호사 1팀');
    expect(linked.canOpenSourceChat, isTrue);
    final plain = WorkTask.fromJson(base);
    expect(plain.hasSourceChat, isFalse);
    expect(plain.canOpenSourceChat, isFalse);
  });

  testWidgets('알약을 누르면 업무를 열고, 기한 칩이 보인다', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatTaskStrip(
            task: _task(due: '2026-11-30'),
            today: DateTime(2026, 11, 29),
            onAction: (_) {},
            onOpenWork: () => opened++,
          ),
        ),
      ),
    );
    expect(find.text('~11/30'), findsOneWidget);
    await tester.tap(find.text('담당 김민지 외 1 · 60%'));
    expect(opened, 1);
  });

  testWidgets('업무진행도 짝이 없으면 알약은 눌리지 않는다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatTaskStrip(
            task: _task(workTaskId: null),
            onAction: (_) {},
            onOpenWork: () => fail('열리면 안 된다'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('담당 김민지 외 1 · 60%'));
  });

  testWidgets('업무로 만들기 시트 — 기한을 골라 만든다', (tester) async {
    MakeTaskChoice? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async => result = await showAppSheetForTest(c),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('기관 직원 모두가 볼 수 있어요'), findsOneWidget);
    await tester.tap(find.text('내일'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, '업무로 만들기').evaluate().isEmpty
        ? find.text('업무로 만들기').last
        : find.widgetWithText(ElevatedButton, '업무로 만들기'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    expect(result!.dueDate, DateTime(now.year, now.month, now.day + 1));
  });
}

Future<MakeTaskChoice?> showAppSheetForTest(BuildContext c) => showModalBottomSheet<MakeTaskChoice>(
  context: c,
  isScrollControlled: true,
  builder: (_) => const MakeTaskSheet(preview: '@요양팀 오늘 목욕 순서 확인해 주세요'),
);
