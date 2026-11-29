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

/// 상태 알약 모양 — 담당 대기(중립) · 담당 있음(틸) · 완료(초록)
enum ChatTaskPill { waiting, assigned, done }

class ChatTaskStripSpec {
  const ChatTaskStripSpec({
    required this.label,
    required this.actions,
    this.done = false,
    this.hidden = false,
    this.pill = ChatTaskPill.waiting,
  });

  /// 푸터 왼쪽 상태 알약의 글
  final String label;
  final ChatTaskPill pill;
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
  // 업무진행도 담당자는 여럿일 수 있다 — 그중 누구든 담당자다(서버 G)
  final isAssignee = v == null || task.allAssignees.any((a) => a.id == v.myId);
  final isCompleter = v == null || (task.completedById != null && task.completedById == v.myId);
  final manager = isRequester || isAdmin;

  switch (task.status) {
    case ChatTaskStatus.open:
      // 팀 이름은 글 안 @팀 칩에 이미 있어 알약에 되풀이하지 않는다
      return ChatTaskStripSpec(
        label: '담당 대기',
        // 푸터에는 두 단추만 — 완료는 맡은 뒤에, '업무 아님'은 글 길게 누르기 메뉴에([canDismissChatTask]).
        // 넷을 다 얹으면 말풍선 안에서 두 줄로 꺾여 띠가 높아졌다
        actions: const [
          ChatTaskAction.take,
          ChatTaskAction.assign,
        ],
      );
    case ChatTaskStatus.assigned:
      final canAct = isAssignee || manager;
      return ChatTaskStripSpec(
        label: chatTaskAssignedLabel(task, v?.myId),
        pill: ChatTaskPill.assigned,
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
        pill: ChatTaskPill.done,
      );
    case ChatTaskStatus.dismissed:
      return const ChatTaskStripSpec(label: '', actions: [], hidden: true);
  }
}

/// 글 길게 누르기 메뉴의 '업무에서 빼기' — 아무도 안 맡은 업무, 요청한 사람·관리자만(서버 B1과 같다)
bool canDismissChatTask(ChatTask? task, ChatTaskViewer? viewer) {
  if (task == null || viewer == null) return false;
  if (task.status != ChatTaskStatus.open) return false;
  return viewer._isRequester || viewer.isAdmin;
}

/// 글 길게 누르기 메뉴의 '업무로 만들기' — 보낸 사람·관리자, 지우지 않은 글자 글, 업무가 없거나 뺀 글.
/// (서버 CONTRACT E와 같다. 업무를 뺀 글은 서버가 되살린다)
bool canMakeChatTask({
  required bool isText,
  required bool isDeleted,
  required ChatTask? task,
  required ChatTaskViewer? viewer,
}) {
  if (viewer == null || !isText || isDeleted) return false;
  if (task != null && task.status != ChatTaskStatus.dismissed) return false;
  return viewer._isRequester || viewer.isAdmin;
}

/// 담당 알약 글 — "담당 김민지", "담당 김민지 외 1", 내가 담당이면 "내가 맡음"(+ " 외 N"),
/// 진행률이 1~99%면 " · 60%"를 붙인다.
String chatTaskAssignedLabel(ChatTask task, String? myId) {
  final people = task.allAssignees;
  final mine = myId != null && people.any((a) => a.id == myId);
  final others = people.length - (mine ? 1 : 0);
  final String who;
  if (mine) {
    who = others > 0 ? '내가 맡음 외 $others' : '내가 맡음';
  } else {
    final first = (people.isEmpty ? null : people.first.name?.trim()) ?? '';
    final more = people.length - 1;
    who = '담당 $first${more > 0 ? ' 외 $more' : ''}'.trim();
  }
  final pct = task.progress;
  return pct >= 1 && pct <= 99 ? '$who · $pct%' : who;
}

/// 기한 칩 — "~11/30", 지났으면 빨간 "기한 지남". 기한이 없거나 끝난 업무에는 없다.
({String text, bool overdue})? chatTaskDueChip(ChatTask task, DateTime today) {
  final due = task.dueDate;
  if (due == null || task.status == ChatTaskStatus.done) return null;
  final t = DateTime(today.year, today.month, today.day);
  if (due.isBefore(t)) return (text: '기한 지남', overdue: true);
  return (text: '~${due.month}/${due.day}', overdue: false);
}

/// 입력창·'업무로 만들기' 시트의 기한 칩
enum ChatTaskDuePreset {
  none('없음'),
  today('오늘'),
  tomorrow('내일'),
  friday('이번 주 금'),
  custom('날짜…');

  const ChatTaskDuePreset(this.label);
  final String label;
}

/// '이번 주 금'은 월~수에만 — 목요일이면 내일과, 금요일이면 오늘과 같아지고, 주말엔 지난 날이다.
List<ChatTaskDuePreset> chatTaskDuePresets(DateTime now) => [
  ChatTaskDuePreset.none,
  ChatTaskDuePreset.today,
  ChatTaskDuePreset.tomorrow,
  if (now.weekday >= DateTime.monday && now.weekday <= DateTime.wednesday)
    ChatTaskDuePreset.friday,
  ChatTaskDuePreset.custom,
];

/// 칩 → 날짜. 없음은 null, 날짜…는 [custom](고른 날).
DateTime? resolveChatTaskDue(
  ChatTaskDuePreset preset,
  DateTime now, {
  DateTime? custom,
}) {
  final d = DateTime(now.year, now.month, now.day);
  switch (preset) {
    case ChatTaskDuePreset.none:
      return null;
    case ChatTaskDuePreset.today:
      return d;
    case ChatTaskDuePreset.tomorrow:
      return DateTime(d.year, d.month, d.day + 1);
    case ChatTaskDuePreset.friday:
      return DateTime(d.year, d.month, d.day + (DateTime.friday - d.weekday));
    case ChatTaskDuePreset.custom:
      return custom == null ? null : DateTime(custom.year, custom.month, custom.day);
  }
}

/// 서버로 보낼 'yyyy-MM-dd'
String? chatTaskDueWire(DateTime? due) => due == null
    ? null
    : '${due.year.toString().padLeft(4, '0')}-'
          '${due.month.toString().padLeft(2, '0')}-'
          '${due.day.toString().padLeft(2, '0')}';
