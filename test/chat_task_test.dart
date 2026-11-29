import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/chat_message.dart';
import 'package:frontend_app/models/chat_room.dart';
import 'package:frontend_app/models/chat_task.dart';
import 'package:frontend_app/providers/chat_provider.dart';
import 'package:frontend_app/services/api_service.dart';
import 'package:frontend_app/utils/chat_task_strip.dart';
import 'package:frontend_app/widgets/chat/chat_task_strip.dart';
import 'package:frontend_app/widgets/chat/reply_quote_text.dart';

Map<String, dynamic> _msgJson(
  int id, {
  Map<String, dynamic>? task,
  String content = '@요양팀 목욕 순서 확인',
}) => {
  'id': id,
  'chatRoomId': 9,
  'senderId': '20',
  'senderName': '이사무',
  'type': 'TEXT',
  'content': content,
  'createdAt': '2026-11-28T09:00:00',
  'task': task,
};

Map<String, dynamic> _task(
  String status, {
  String? assignee,
  String? doneBy,
  String? doneAt,
}) => {
  'id': 5,
  'teams': ['요양팀'],
  'status': status,
  'assigneeId': assignee == null ? null : '12',
  'assigneeName': assignee,
  'completedByName': doneBy,
  'completedAt': doneAt,
};

class _TaskApi implements ApiService {
  final List<String> calls = [];
  Map<String, dynamic> response = {};
  Object? failWith;

  @override
  Future<Map<String, dynamic>> chatTaskAction({
    required int messageId,
    required String action,
    String? userId,
    String? userName,
  }) async {
    if (failWith != null) throw failWith!;
    calls.add('$action:$messageId:${userId ?? ''}:${userName ?? ''}');
    return response;
  }

  @override
  Future<Map<String, dynamic>> makeChatTask(int messageId, {String? dueDate}) async {
    if (failWith != null) throw failWith!;
    calls.add('make:$messageId${dueDate == null ? '' : ':$dueDate'}');
    return response;
  }

  @override
  Future<Map<String, dynamic>> getChatMentionTargets(int roomId) async => {
    'teams': [
      {
        'name': '요양팀',
        'members': [
          {'userId': '12', 'name': '박소향'},
        ],
      },
    ],
    'elders': [
      {'id': 1, 'name': '김복순'},
    ],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ChatRoom _room() => ChatRoom(
  id: 9,
  name: '직원방',
  companyId: 1,
  createdBy: '1',
  createdByName: '시설장',
  createdAt: DateTime(2026, 11, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatTask 모델', () {
    test('메시지 JSON의 task를 읽고, 없으면 null', () {
      final m = ChatMessage.fromJson(
        _msgJson(1, task: _task('ASSIGNED', assignee: '박소향')),
      );
      expect(m.task!.status, ChatTaskStatus.assigned);
      expect(m.task!.teams, ['요양팀']);
      expect(m.task!.assigneeName, '박소향');
      expect(ChatMessage.fromJson(_msgJson(2)).task, isNull);
    });

    test('teams가 쉼표 글자로 와도 읽는다', () {
      final t = ChatTask.fromJson({
        'id': 1,
        'teams': '요양팀,사무팀',
        'status': 'OPEN',
      });
      expect(t.teams, ['요양팀', '사무팀']);
    });

    test('모르는 상태는 열림으로', () {
      expect(ChatTaskStatus.parse('???'), ChatTaskStatus.open);
    });

    test('copyWith·toJson이 task를 보존한다', () {
      final m = ChatMessage.fromJson(_msgJson(1, task: _task('OPEN')));
      expect(m.copyWith(content: 'x').task, isNotNull);
      expect((m.toJson()['task'] as Map)['status'], 'OPEN');
    });
  });

  group('업무 띠 상태 → 문구·단추', () {
    test('OPEN', () {
      final spec = chatTaskStripSpec(ChatTask.fromJson(_task('OPEN')));
      expect(spec.label, '담당 대기');
      expect(spec.actions.take(2), [ChatTaskAction.take, ChatTaskAction.assign]);
      expect(spec.actions.take(2).map((a) => a.label), ['내가 할게요', '전달']);
    });

    test('ASSIGNED', () {
      final spec = chatTaskStripSpec(
        ChatTask.fromJson(_task('ASSIGNED', assignee: '박소향')),
      );
      expect(spec.label, '담당 박소향');
      expect(spec.actions, [ChatTaskAction.complete, ChatTaskAction.assign]);
    });

    test('DONE', () {
      final spec = chatTaskStripSpec(
        ChatTask.fromJson(
          _task('DONE', doneBy: '박소향', doneAt: '2026-11-28T14:20:00'),
        ),
      );
      expect(spec.label, '완료 · 박소향 · 14:20');
      expect(spec.actions, [ChatTaskAction.reopen]);
      expect(spec.done, isTrue);
    });

    testWidgets('띠 위젯 — 단추를 누르면 그 동작이 올라간다', (tester) async {
      final tapped = <ChatTaskAction>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatTaskStrip(
              task: ChatTask.fromJson(_task('OPEN')),
              onAction: tapped.add,
            ),
          ),
        ),
      );
      expect(find.text('담당 대기'), findsOneWidget);
      await tester.tap(find.text('내가 할게요'));
      await tester.tap(find.text('전달'));
      expect(tapped, [ChatTaskAction.take, ChatTaskAction.assign]);
    });

    testWidgets('완료 띠에는 되돌리기만 있다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatTaskStrip(
              task: ChatTask.fromJson(
                _task('DONE', doneBy: '박소향', doneAt: '2026-11-28T14:20:00'),
              ),
              onAction: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('되돌리기'), findsOneWidget);
      expect(find.text('내가 할게요'), findsNothing);
    });
  });

  group('업무 띠 권한 (CONTRACT B1)', () {
    ChatTask t(String status, {String? assigneeId, String? doneId}) =>
        ChatTask.fromJson({
          ..._task(status, assignee: assigneeId == null ? null : '담당'),
          'assigneeId': assigneeId,
          'completedById': doneId,
        });
    ChatTaskViewer who(
      String id, {
      bool admin = false,
      List<String> teams = const [],
    }) => ChatTaskViewer(
      myId: id,
      isAdmin: admin,
      senderId: '20',
      myTeams: teams,
    );
    List<ChatTaskAction> acts(ChatTask task, ChatTaskViewer v) =>
        chatTaskStripSpec(task, viewer: v).actions;

    test('OPEN 띠 — 누구에게나 맡기·전달 두 단추만 (완료는 맡은 뒤, 빼기는 길게 누르기 메뉴)', () {
      for (final v in [who('99'), who('20'), who('99', admin: true), who('99', teams: ['요양팀'])]) {
        expect(acts(t('OPEN'), v), [ChatTaskAction.take, ChatTaskAction.assign]);
      }
    });

    test('업무에서 빼기 — 아무도 안 맡은 업무, 요청자·관리자만', () {
      expect(canDismissChatTask(t('OPEN'), who('20')), isTrue);
      expect(canDismissChatTask(t('OPEN'), who('99', admin: true)), isTrue);
      expect(canDismissChatTask(t('OPEN'), who('99')), isFalse);
      expect(canDismissChatTask(t('OPEN'), who('99', teams: ['요양팀'])), isFalse);
      expect(canDismissChatTask(t('ASSIGNED', assigneeId: '12'), who('20')), isFalse);
      expect(canDismissChatTask(t('DONE', assigneeId: '12', doneId: '13'), who('20')), isFalse);
      expect(canDismissChatTask(null, who('20')), isFalse);
    });

    test('ASSIGNED — 담당자·요청자·관리자만 완료·전달', () {
      final task = t('ASSIGNED', assigneeId: '12');
      expect(acts(task, who('99')), isEmpty);
      expect(acts(task, who('12')), [
        ChatTaskAction.complete,
        ChatTaskAction.assign,
      ]);
      expect(acts(task, who('20')), isNotEmpty);
      expect(acts(task, who('99', admin: true)), isNotEmpty);
    });

    test('DONE — 완료한 사람·담당자·요청자·관리자만 되돌리기', () {
      final task = t('DONE', assigneeId: '12', doneId: '13');
      expect(acts(task, who('99')), isEmpty);
      expect(acts(task, who('13')), [ChatTaskAction.reopen]);
      expect(acts(task, who('12')), [ChatTaskAction.reopen]);
      expect(acts(task, who('20')), [ChatTaskAction.reopen]);
      expect(acts(task, who('99', admin: true)), [ChatTaskAction.reopen]);
    });

    test('DISMISSED — 띠를 그리지 않는다', () {
      final spec = chatTaskStripSpec(t('DISMISSED'), viewer: who('20'));
      expect(spec.hidden, isTrue);
      expect(ChatTaskStatus.parse('dismissed'), ChatTaskStatus.dismissed);
    });

    testWidgets('DISMISSED 위젯은 아무것도 없다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatTaskStrip(task: t('DISMISSED'), onAction: (_) {}),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('chat-task-strip')), findsNothing);
    });

    testWidgets('OPEN 띠에는 업무 아님·완료가 없다 (요청자가 봐도)', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatTaskStrip(
              task: t('OPEN'),
              viewer: who('20'),
              onAction: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('내가 할게요'), findsOneWidget);
      expect(find.text('전달'), findsOneWidget);
      expect(find.text('업무 아님'), findsNothing);
      expect(find.text('완료'), findsNothing);
    });
  });

  group('ChatProvider — TASK_UPDATED·업무 조작', () {
    ChatProvider make(_TaskApi api) {
      final p = ChatProvider(apiService: api);
      p.debugSeed(
        room: _room(),
        messages: [
          ChatMessage.fromJson(_msgJson(11, task: _task('OPEN'))),
          ChatMessage.fromJson(_msgJson(10, content: '다른 글')),
        ],
      );
      return p;
    }

    test('TASK_UPDATED는 id로 찾아 말풍선을 갈아끼운다', () {
      final p = make(_TaskApi());
      p.debugHandleIncoming(
        json.encode({
          'type': 'TASK_UPDATED',
          'roomId': 9,
          'message': _msgJson(11, task: _task('ASSIGNED', assignee: '박소향')),
        }),
      );
      expect(p.messages.length, 2);
      expect(p.messages.first.task!.status, ChatTaskStatus.assigned);
      expect(p.messages.last.content, '다른 글');
    });

    test('다른 방의 TASK_UPDATED·목록에 없는 id는 무시', () {
      final p = make(_TaskApi());
      p.debugHandleIncoming(
        json.encode({
          'type': 'TASK_UPDATED',
          'roomId': 77,
          'message': _msgJson(11, task: _task('DONE')),
        }),
      );
      expect(p.messages.first.task!.status, ChatTaskStatus.open);
      p.debugHandleIncoming(
        json.encode({
          'type': 'TASK_UPDATED',
          'roomId': 9,
          'message': _msgJson(999, task: _task('DONE')),
        }),
      );
      expect(p.messages.length, 2);
    });

    test('내가 할게요 — 서버가 돌려준 메시지로 바로 바뀐다', () async {
      final api = _TaskApi()
        ..response = _msgJson(11, task: _task('ASSIGNED', assignee: '나'));
      final p = make(api);
      final ok = await p.takeTask(p.messages.first);
      expect(ok, isTrue);
      expect(api.calls.single, startsWith('take:11'));
      expect(p.messages.first.task!.assigneeName, '나');
    });

    test('업무로 만들기 — 서버가 돌려준 메시지로 바뀌고, 실패하면 서버 사유', () async {
      final api = _TaskApi()
        ..response = _msgJson(10, task: _task('OPEN'));
      final p = make(api);
      expect(p.messages.last.task, isNull);
      expect(await p.makeTask(p.messages.last), isTrue);
      expect(api.calls.single, 'make:10');
      expect(p.messages.last.task!.status, ChatTaskStatus.open);

      api.failWith = ApiException('이미 업무예요', 409);
      expect(await p.makeTask(p.messages.last), isFalse);
      expect(p.errorMessage, '이미 업무예요');
    });

    test('전달은 userId·userName을 함께 보낸다', () async {
      final api = _TaskApi()
        ..response = {
          'message': _msgJson(11, task: _task('ASSIGNED', assignee: '박소향')),
        };
      final p = make(api);
      await p.assignTask(p.messages.first, userId: '12', userName: '박소향');
      expect(api.calls.single, 'assign:11:12:박소향');
      expect(p.messages.first.task!.status, ChatTaskStatus.assigned);
    });

    test('완료·되돌리기 호출, 실패하면 오류 문구', () async {
      final api = _TaskApi()..response = _msgJson(11, task: _task('DONE'));
      final p = make(api);
      await p.completeTask(p.messages.first);
      await p.reopenTask(p.messages.first);
      await p.dismissTask(p.messages.first);
      expect(api.calls.map((c) => c.split(':').first), [
        'complete',
        'reopen',
        'dismiss',
      ]);

      api.failWith = Exception('x');
      final ok = await p.completeTask(p.messages.first);
      expect(ok, isFalse);
      expect(p.errorMessage, isNotEmpty);

      // 서버의 한글 사유(이미 다른 사람이 맡음 409)는 그대로 보인다
      api.failWith = ApiException('박소향님이 이미 맡았어요', 409);
      await p.takeTask(p.messages.first);
      expect(p.errorMessage, '박소향님이 이미 맡았어요');
    });

    test('업무 없는 메시지·임시 말풍선에는 호출하지 않는다', () async {
      final api = _TaskApi();
      final p = make(api);
      expect(await p.takeTask(p.messages.last), isFalse);
      expect(api.calls, isEmpty);
    });

    test('mention-targets를 받아 두고 방별로 돌려준다', () async {
      final p = make(_TaskApi());
      expect(p.mentionTargetsFor(9).teams, isEmpty);
      await p.loadMentionTargets(9);
      expect(p.mentionTargetsFor(9).teams.single.name, '요양팀');
      expect(p.mentionTargetsFor(9).elders.single.name, '김복순');
      expect(p.mentionTargetsFor(8).teams, isEmpty);
    });
  });

  group('답장 인용 줄 수', () {
    const long =
        '어제 저녁에 말씀드린 목욕 순서 변경 건 다시 한번 정리해서 말씀드립니다. '
        '1층 어르신부터 먼저 하고 2층은 오후에 합니다. 휠체어 어르신은 따로 시간을 잡아 주세요. '
        '그리고 보호자 연락은 사무팀에서 하고 요양팀은 기록만 남겨 주세요. 감사합니다 수고하세요.';

    Future<bool> exceeds(WidgetTester tester, int maxLines) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              child: ReplyQuoteText(long, maxLines: maxLines),
            ),
          ),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byType(RichText).first,
      );
      return paragraph.didExceedMaxLines;
    }

    testWidgets('말풍선 3줄', (tester) async {
      expect(kReplyQuoteBubbleMaxLines, 3);
      expect(await exceeds(tester, kReplyQuoteBubbleMaxLines), isTrue);
      final h = tester.getSize(find.byType(ReplyQuoteText)).height;
      expect(h, lessThanOrEqualTo(3 * 24));
    });

    testWidgets('입력창 미리보기 2줄', (tester) async {
      expect(kReplyQuoteComposerMaxLines, 2);
      expect(await exceeds(tester, kReplyQuoteComposerMaxLines), isTrue);
      final h2 = tester.getSize(find.byType(ReplyQuoteText)).height;
      await exceeds(tester, 3);
      final h3 = tester.getSize(find.byType(ReplyQuoteText)).height;
      expect(h2, lessThan(h3));
    });

    testWidgets('짧은 글은 줄이지 않는다', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              child: ReplyQuoteText('네 알겠습니다', maxLines: 3),
            ),
          ),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byType(RichText).first,
      );
      expect(paragraph.didExceedMaxLines, isFalse);
    });
  });
}
