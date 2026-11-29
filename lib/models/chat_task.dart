/// 채팅 업무 — 팀을 부른(@요양팀) 글에 서버가 붙이는 업무 한 건(CONTRACT F2).
/// 글자 그대로의 메시지에 `task`로 실려 온다. 상태 규칙은 서버가 정하고 앱은 그린다.
enum ChatTaskStatus {
  open,
  assigned,
  done,

  /// 요청자·관리자가 '업무 아님'으로 뺀 것 — 띠를 그리지 않는다
  dismissed;

  static ChatTaskStatus parse(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'ASSIGNED':
        return ChatTaskStatus.assigned;
      case 'DONE':
        return ChatTaskStatus.done;
      case 'DISMISSED':
        return ChatTaskStatus.dismissed;
      case 'OPEN':
      default:
        return ChatTaskStatus.open;
    }
  }

  String get wire => name.toUpperCase();
}

class ChatTask {
  const ChatTask({
    required this.id,
    this.teams = const [],
    this.status = ChatTaskStatus.open,
    this.assigneeId,
    this.assigneeName,
    this.assignedByName,
    this.assignedAt,
    this.completedById,
    this.completedByName,
    this.completedAt,
  });

  final int id;
  final List<String> teams;
  final ChatTaskStatus status;
  final String? assigneeId;
  final String? assigneeName;
  final String? assignedByName;
  final DateTime? assignedAt;
  final String? completedById;
  final String? completedByName;
  final DateTime? completedAt;

  static String? _s(Object? v) {
    final s = v?.toString();
    return (s == null || s.isEmpty || s == 'null') ? null : s;
  }

  factory ChatTask.fromJson(Map<String, dynamic> json) {
    final rawTeams = json['teams'];
    final List<String> teams;
    if (rawTeams is List) {
      teams = [
        for (final t in rawTeams)
          if (t != null && t.toString().trim().isNotEmpty) t.toString().trim(),
      ];
    } else if (rawTeams is String) {
      // 서버 저장 모양(쉼표로 이은 글자)이 그대로 와도 읽는다
      teams = [
        for (final t in rawTeams.split(','))
          if (t.trim().isNotEmpty) t.trim(),
      ];
    } else {
      teams = const [];
    }
    return ChatTask(
      id: (json['id'] as num?)?.toInt() ?? 0,
      teams: teams,
      status: ChatTaskStatus.parse(_s(json['status'])),
      assigneeId: _s(json['assigneeId']),
      assigneeName: _s(json['assigneeName']),
      assignedByName: _s(json['assignedByName']),
      assignedAt: DateTime.tryParse(_s(json['assignedAt']) ?? ''),
      completedById: _s(json['completedById']),
      completedByName: _s(json['completedByName']),
      completedAt: DateTime.tryParse(_s(json['completedAt']) ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'teams': teams,
    'status': status.wire,
    'assigneeId': assigneeId,
    'assigneeName': assigneeName,
    'assignedByName': assignedByName,
    'assignedAt': assignedAt?.toIso8601String(),
    'completedById': completedById,
    'completedByName': completedByName,
    'completedAt': completedAt?.toIso8601String(),
  };
}
