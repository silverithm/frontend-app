import '../models/chat_task.dart';

/// 말풍선 아래 업무 띠가 어떤 모양인지 — 상태 하나로 문구와 단추가 정해진다(CONTRACT F2).
enum ChatTaskAction {
  take('내가 할게요'),
  assign('전달'),
  complete('완료'),
  reopen('되돌리기'),
  dismiss('업무 아님');

  const ChatTaskAction(this.label);
  final String label;
}

class ChatTaskStripSpec {
  const ChatTaskStripSpec({
    required this.label,
    required this.actions,
    this.done = false,
    this.hidden = false,
  });

  /// 띠 왼쪽 글
  final String label;
  final List<ChatTaskAction> actions;
  final bool done;

  /// 업무에서 뺀 글 — 띠를 아예 그리지 않는다
  final bool hidden;
}

/// 띠를 보는 사람 — 누가 어떤 단추를 볼지 정한다(CONTRACT B1). 서버가 똑같이 막으니 여기는 보이기만.
class ChatTaskViewer {
  const ChatTaskViewer({
    required this.myId,
    this.isAdmin = false,
    this.senderId,
    this.myTeams = const [],
  });

  /// 채팅 id (`admin_1`·`12`)
  final String myId;
  final bool isAdmin;

  /// 글을 쓴 사람(요청자)
  final String? senderId;

  /// 내가 들어 있는 팀 이름들(mention-targets에서)
  final List<String> myTeams;

  bool get _isRequester => senderId != null && senderId == myId;
}

/// 24시간 "14:20"
String taskClock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// [viewer]가 없으면 권한을 따지지 않고 모든 단추를 낸다(옛 호출·시안용).
ChatTaskStripSpec chatTaskStripSpec(ChatTask task, {ChatTaskViewer? viewer}) {
  final v = viewer;
  final isRequester = v?._isRequester ?? true;
  final isAdmin = v?.isAdmin ?? true;
  final isAssignee = v == null || (task.assigneeId != null && task.assigneeId == v.myId);
  final isCompleter = v == null || (task.completedById != null && task.completedById == v.myId);
  final inTeam = v == null || task.teams.any(v.myTeams.contains);
  final manager = isRequester || isAdmin;

  switch (task.status) {
    case ChatTaskStatus.open:
      final teams = task.teams.isEmpty ? '팀' : task.teams.join('·');
      return ChatTaskStripSpec(
        label: '$teams 업무',
        actions: [
          ChatTaskAction.take,
          ChatTaskAction.assign,
          // 열린 채로 바로 끝내기 — 요청자·관리자·그 팀 사람
          if (manager || inTeam) ChatTaskAction.complete,
          // 팀 인사말까지 업무가 된 글을 빼기 — 요청자·관리자만
          if (manager) ChatTaskAction.dismiss,
        ],
      );
    case ChatTaskStatus.assigned:
      final canAct = isAssignee || manager;
      return ChatTaskStripSpec(
        label: '담당 ${task.assigneeName ?? ''}'.trim(),
        actions: [
          if (canAct) ChatTaskAction.complete,
          if (canAct) ChatTaskAction.assign,
        ],
      );
    case ChatTaskStatus.done:
      final parts = <String>[
        '완료',
        if (task.completedByName != null) task.completedByName!,
        if (task.completedAt != null) taskClock(task.completedAt!),
      ];
      return ChatTaskStripSpec(
        label: parts.join(' · '),
        actions: [
          if (isCompleter || isAssignee || manager) ChatTaskAction.reopen,
        ],
        done: true,
      );
    case ChatTaskStatus.dismissed:
      return const ChatTaskStripSpec(label: '', actions: [], hidden: true);
  }
}
