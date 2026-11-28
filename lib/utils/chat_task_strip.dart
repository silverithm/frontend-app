import '../models/chat_task.dart';

/// 말풍선 아래 업무 띠가 어떤 모양인지 — 상태 하나로 문구와 단추가 정해진다(CONTRACT F2).
enum ChatTaskAction {
  take('내가 할게요'),
  assign('전달'),
  complete('완료'),
  reopen('되돌리기');

  const ChatTaskAction(this.label);
  final String label;
}

class ChatTaskStripSpec {
  const ChatTaskStripSpec({
    required this.label,
    required this.actions,
    this.done = false,
  });

  /// 띠 왼쪽 글
  final String label;
  final List<ChatTaskAction> actions;
  final bool done;
}

/// 24시간 "14:20"
String taskClock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

ChatTaskStripSpec chatTaskStripSpec(ChatTask task) {
  switch (task.status) {
    case ChatTaskStatus.open:
      final teams = task.teams.isEmpty ? '팀' : task.teams.join('·');
      return ChatTaskStripSpec(
        label: '$teams 업무',
        actions: const [ChatTaskAction.take, ChatTaskAction.assign],
      );
    case ChatTaskStatus.assigned:
      return ChatTaskStripSpec(
        label: '담당 ${task.assigneeName ?? ''}'.trim(),
        actions: const [ChatTaskAction.complete, ChatTaskAction.assign],
      );
    case ChatTaskStatus.done:
      final parts = <String>[
        '완료',
        if (task.completedByName != null) task.completedByName!,
        if (task.completedAt != null) taskClock(task.completedAt!),
      ];
      return ChatTaskStripSpec(
        label: parts.join(' · '),
        actions: const [ChatTaskAction.reopen],
        done: true,
      );
  }
}
