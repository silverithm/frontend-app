import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/chat_task.dart';
import 'package:frontend_app/services/chat_outbox.dart';
import 'package:frontend_app/utils/chat_task_compose.dart';
import 'package:frontend_app/utils/chat_task_strip.dart';

void main() {
  const teams = ['요양팀', '간호팀'];

  group('draftMentionsTeam', () {
    test('방의 팀을 부르면 true', () {
      expect(draftMentionsTeam('@요양팀 오늘 목욕 순서 확인해 주세요', teams), isTrue);
      expect(draftMentionsTeam('확인 부탁 @간호팀', teams), isTrue);
    });
    test('팀이 없거나 모르는 팀·직원·이메일이면 false', () {
      expect(draftMentionsTeam('안녕하세요', teams), isFalse);
      expect(draftMentionsTeam('@김복순 확인', teams), isFalse);
      expect(draftMentionsTeam('a@요양팀.com', teams), isFalse);
      expect(draftMentionsTeam('@요양팀 확인', const []), isFalse);
      expect(draftMentionsTeam('@주방팀 확인', teams), isFalse);
    });
    test('팀 이름 뒤에 글자가 붙으면 호출이 아니다', () {
      expect(draftMentionsTeam('@요양팀장님 확인', teams), isFalse);
    });
  });

  test('shouldSendAsTask — 칩이 켜져 있고 팀이 남아 있을 때만', () {
    bool f(bool on, String t) =>
        shouldSendAsTask(chipOn: on, text: t, teamNames: teams);
    expect(f(true, '@요양팀 확인'), isTrue);
    expect(f(false, '@요양팀 확인'), isFalse);
    expect(f(true, '확인'), isFalse);
  });

  group('canMakeChatTask', () {
    const me = ChatTaskViewer(myId: '20', senderId: '20');
    const other = ChatTaskViewer(myId: '30', senderId: '20');
    const admin = ChatTaskViewer(myId: '1', isAdmin: true, senderId: '20');
    bool can(ChatTaskViewer? v, {ChatTask? task, bool text = true, bool del = false}) =>
        canMakeChatTask(isText: text, isDeleted: del, task: task, viewer: v);

    test('보낸 사람·관리자만', () {
      expect(can(me), isTrue);
      expect(can(admin), isTrue);
      expect(can(other), isFalse);
      expect(can(null), isFalse);
    });
    test('글자 글이고 지우지 않았을 때만', () {
      expect(can(me, text: false), isFalse);
      expect(can(me, del: true), isFalse);
    });
    test('업무가 있으면 안 되고 뺀 업무는 된다', () {
      expect(can(me, task: const ChatTask(id: 1)), isFalse);
      expect(
        can(me, task: const ChatTask(id: 1, status: ChatTaskStatus.done)),
        isFalse,
      );
      expect(
        can(me, task: const ChatTask(id: 1, status: ChatTaskStatus.dismissed)),
        isTrue,
      );
    });
  });

  test('알약은 팀 이름을 되풀이하지 않는다', () {
    expect(chatTaskStripSpec(const ChatTask(id: 1, teams: ['요양팀'])).label, '담당 대기');
    final mine = chatTaskStripSpec(
      const ChatTask(
        id: 1,
        status: ChatTaskStatus.assigned,
        assigneeId: '20',
        assigneeName: '나',
      ),
      viewer: const ChatTaskViewer(myId: '20'),
    );
    expect(mine.label, '내가 맡음');
    expect(mine.pill, ChatTaskPill.assigned);
  });

  test('OutboxEntry는 asTask를 저장·복원·재전송 때 유지한다', () {
    final e = OutboxEntry(
      localId: 'l',
      clientMessageId: 'c',
      roomId: 1,
      senderId: '20',
      senderName: '나',
      content: '@요양팀 확인',
      asTask: true,
      createdAt: DateTime(2026, 11, 29),
    );
    expect(e.toJson()['asTask'], true);
    expect(OutboxEntry.fromJson(e.toJson()).asTask, isTrue);
    expect(e.asInSession().asTask, isTrue);
    expect(OutboxEntry.fromJson({...e.toJson()}..remove('asTask')).asTask, isFalse);
  });
}
