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

/// 업무 담당자 한 명 — 업무진행도의 담당자(여럿일 수 있다)
class ChatTaskPerson {
  const ChatTaskPerson({required this.id, this.name});

  final String id;
  final String? name;

  factory ChatTaskPerson.fromJson(Map<String, dynamic> json) => ChatTaskPerson(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString(),
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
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
    this.assignees = const [],
    this.progress = 0,
    this.dueDate,
    this.importance,
    this.workTaskId,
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

  /// 업무진행도 담당자 전부(서버 G). 알약·권한은 이것을 쓴다 — 없으면 [assigneeId] 하나로 대신한다
  final List<ChatTaskPerson> assignees;

  /// 업무진행도 진행률 0~100
  final int progress;

  /// 기한(날짜만)
  final DateTime? dueDate;
  final String? importance;

  /// 짝이 된 업무진행도 업무 — 알약을 눌러 연다
  final int? workTaskId;

  /// 담당자 목록 — 새 필드가 없으면(옛 서버) 채팅이 기억한 한 명
  List<ChatTaskPerson> get allAssignees {
    if (assignees.isNotEmpty) return assignees;
    if (assigneeId != null) {
      return [ChatTaskPerson(id: assigneeId!, name: assigneeName)];
    }
    return const [];
  }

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
      assignees: [
        if (json['assignees'] is List)
          for (final a in json['assignees'] as List)
            if (a is Map<String, dynamic>) ChatTaskPerson.fromJson(a),
      ],
      progress: ((json['progress'] as num?)?.toInt() ?? 0).clamp(0, 100),
      dueDate: _date(json['dueDate']),
      importance: _s(json['importance']),
      workTaskId: (json['workTaskId'] as num?)?.toInt(),
    );
  }

  static DateTime? _date(Object? raw) {
    final t = _s(raw);
    if (t == null || t.length < 10) return null;
    final d = DateTime.tryParse(t.substring(0, 10));
    return d == null ? null : DateTime(d.year, d.month, d.day);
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
    'assignees': [for (final a in assignees) a.toJson()],
    'progress': progress,
    'dueDate': dueDate == null
        ? null
        : '${dueDate!.year.toString().padLeft(4, '0')}-'
              '${dueDate!.month.toString().padLeft(2, '0')}-'
              '${dueDate!.day.toString().padLeft(2, '0')}',
    'importance': importance,
    'workTaskId': workTaskId,
  };
}
