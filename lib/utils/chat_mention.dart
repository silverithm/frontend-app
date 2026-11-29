import '../models/chat_participant.dart';

/// 채팅 @호출 — 팀·직원·어르신 후보와 본문 속 호출 찾기(CONTRACT F2·F3·F4).
///
/// 본문은 그냥 글자다(`@요양팀 오늘 목욕 순서 확인 @김복순`). 서버도 웹도 같은 규칙으로
/// "아는 이름"을 찾아 칠한다 — 이름 바로 뒤 글자가 글자·숫자가 아니어야 한 토큰이다.

/// 처음 만들어 주는 기본 팀 — 팀은 기관마다 만들고 순서도 서버가 정한다.
/// 방의 팀 목록을 아직 못 받았을 때만 본문 속 호출을 칠하는 대체용.
const kPresetTeams = ['사무팀', '간호팀', '요양팀', '지원팀'];

class MentionTeam {
  const MentionTeam({required this.name, this.members = const []});

  final String name;
  final List<MentionTeamMember> members;

  factory MentionTeam.fromJson(Map<String, dynamic> json) {
    final raw = json['members'];
    return MentionTeam(
      name: json['name']?.toString() ?? '',
      members: raw is List
          ? [
              for (final m in raw)
                if (m is Map<String, dynamic>) MentionTeamMember.fromJson(m),
            ]
          : const [],
    );
  }
}

class MentionTeamMember {
  const MentionTeamMember({
    required this.userId,
    required this.name,
    this.position,
  });

  final String userId;
  final String name;
  final String? position;

  factory MentionTeamMember.fromJson(Map<String, dynamic> json) {
    return MentionTeamMember(
      userId: json['userId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      position: json['position']?.toString(),
    );
  }
}

class MentionElder {
  const MentionElder({required this.id, required this.name});

  final String id;
  final String name;

  factory MentionElder.fromJson(Map<String, dynamic> json) {
    return MentionElder(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
    );
  }
}

/// `GET /chat/rooms/{id}/mention-targets` 응답
class MentionTargets {
  const MentionTargets({this.teams = const [], this.elders = const []});

  static const empty = MentionTargets();

  final List<MentionTeam> teams;
  final List<MentionElder> elders;

  factory MentionTargets.fromJson(Map<String, dynamic> json) {
    final teams = json['teams'];
    final elders = json['elders'];
    return MentionTargets(
      teams: teams is List
          ? [
              for (final t in teams)
                if (t is Map<String, dynamic>) MentionTeam.fromJson(t),
            ]
          : const [],
      elders: elders is List
          ? [
              for (final e in elders)
                if (e is Map<String, dynamic>) MentionElder.fromJson(e),
            ]
          : const [],
    );
  }
}

// ── 후보 목록 (입력창에서 @를 눌렀을 때) ──

enum MentionKind { team, member, elder }

class MentionOption {
  const MentionOption({
    required this.kind,
    required this.name,
    this.subtitle,
    this.participant,
  });

  final MentionKind kind;

  /// 본문에 들어갈 이름(@ 뒤)
  final String name;

  /// 팀이면 "N명", 직원이면 직책
  final String? subtitle;

  /// 직원일 때만 — 프로필 사진용
  final ChatParticipant? participant;
}

/// 어르신은 이만큼만 보인다 — 82명을 한 번에 펼치지 않는다
const kMentionElderLimit = 8;

/// 직원은 이만큼만 — 기존 목록과 같은 한도
const kMentionMemberLimit = 5;

/// "@" 뒤 글자로 세 묶음(팀 · 직원 · 어르신) 후보를 추린다. 비어 있는 묶음은 빠진다.
/// 팀은 이 방에 참여자가 있는 팀만(서버가 이미 걸러 준다).
List<MentionOption> buildMentionOptions({
  required String query,
  required List<ChatParticipant> participants,
  required MentionTargets targets,
  String? myId,
}) {
  final q = query.toLowerCase();
  bool hit(String name) => q.isEmpty || name.toLowerCase().contains(q);

  final teams = [
    for (final t in targets.teams)
      if (t.name.isNotEmpty && hit(t.name))
        MentionOption(
          kind: MentionKind.team,
          name: t.name,
          subtitle: '${t.members.length}명',
        ),
  ];
  final members = [
    for (final p in participants)
      if (p.userId != myId && hit(p.userName))
        MentionOption(
          kind: MentionKind.member,
          name: p.userName,
          subtitle: p.position,
          participant: p,
        ),
  ].take(kMentionMemberLimit).toList();
  final elders = [
    for (final e in targets.elders)
      if (e.name.isNotEmpty && hit(e.name))
        MentionOption(kind: MentionKind.elder, name: e.name),
  ].take(kMentionElderLimit).toList();

  return [...teams, ...members, ...elders];
}

String mentionSectionTitle(MentionKind kind) {
  switch (kind) {
    case MentionKind.team:
      return '팀';
    case MentionKind.member:
      return '직원';
    case MentionKind.elder:
      return '어르신';
  }
}

// ── 본문 속 호출 찾기 ──

/// 칠할 때 쓰는 종류 — 내가 불린 것은 따로 세게 칠한다.
enum MentionStyleKind { member, me, team, elder }

/// 본문에서 "아는 이름"으로 인정할 목록
class MentionNames {
  const MentionNames({
    this.members = const {},
    this.teams = const {},
    this.elders = const {},
    this.myName = '',
  });

  final Set<String> members;
  final Set<String> teams;
  final Set<String> elders;
  final String myName;

  /// 방의 참여자·mention-targets에서 만든다. 팀 목록을 못 받았으면 기본 팀 넷이 대신 들어간다.
  factory MentionNames.from({
    required List<ChatParticipant> participants,
    MentionTargets targets = MentionTargets.empty,
    String myName = '',
  }) {
    return MentionNames(
      members: {
        for (final p in participants)
          if (p.userName.isNotEmpty) p.userName,
      },
      teams: {
        // 서버가 준 팀이 있으면 그것만(지워진 팀 이름을 칠하지 않는다)
        if (targets.teams.isEmpty) ...kPresetTeams,
        for (final t in targets.teams)
          if (t.name.isNotEmpty) t.name,
      },
      elders: {
        for (final e in targets.elders)
          if (e.name.isNotEmpty) e.name,
      },
      myName: myName,
    );
  }
}

/// 본문 조각 — 호출이면 [kind]가 있다.
class MentionSegment {
  const MentionSegment(this.text, [this.kind]);

  final String text;
  final MentionStyleKind? kind;

  bool get isMention => kind != null;

  @override
  bool operator ==(Object other) =>
      other is MentionSegment && other.text == text && other.kind == kind;

  @override
  int get hashCode => Object.hash(text, kind);

  @override
  String toString() => 'MentionSegment($text, $kind)';
}

final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _unknownToken = RegExp(r'@[^\s@]+');

bool _isLetterOrDigit(String ch) => _letterOrDigit.hasMatch(ch);

/// 글을 호출과 그 밖 조각으로 가른다.
///
/// 규칙:
///  * `@` 앞이 글자·숫자면 호출이 아니다(이메일 `a@b.com`).
///  * `@` 뒤에서 **가장 긴** 아는 이름을 찾고, 이름 바로 뒤 글자가 글자·숫자면 그 이름은
///    쓰지 않는다(`@김복순이` 는 어르신 김복순이 아니다).
///  * 같은 이름이 여러 묶음에 있으면 팀 > 나 > 직원 > 어르신 순.
///  * 아는 이름이 하나도 안 맞아도 `@토큰`은 예전처럼 직원 호출로 칠한다 — 나간 사람·아직
///    못 받은 목록 때문에 호출이 칠해지지 않는 퇴보를 막는다.
List<MentionSegment> tokenizeMentions(String text, MentionNames names) {
  // 긴 이름부터 맞춰 보려고 한 번 정렬해 둔다
  final known = <String, MentionStyleKind>{};
  void add(Iterable<String> list, MentionStyleKind kind) {
    for (final n in list) {
      known.putIfAbsent(n, () => kind);
    }
  }

  add(names.teams, MentionStyleKind.team);
  if (names.myName.isNotEmpty) {
    known.putIfAbsent(names.myName, () => MentionStyleKind.me);
  }
  add(names.members, MentionStyleKind.member);
  add(names.elders, MentionStyleKind.elder);
  final ordered = known.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));

  final out = <MentionSegment>[];
  final plain = StringBuffer();
  void flush() {
    if (plain.isNotEmpty) {
      out.add(MentionSegment(plain.toString()));
      plain.clear();
    }
  }

  var i = 0;
  while (i < text.length) {
    final ch = text[i];
    if (ch != '@') {
      plain.write(ch);
      i++;
      continue;
    }
    if (i > 0 && _isLetterOrDigit(text[i - 1])) {
      plain.write(ch);
      i++;
      continue;
    }

    String? matched;
    for (final name in ordered) {
      if (!text.startsWith(name, i + 1)) continue;
      final end = i + 1 + name.length;
      if (end < text.length && _isLetterOrDigit(text[end])) continue;
      matched = name;
      break;
    }

    if (matched != null) {
      flush();
      out.add(MentionSegment('@$matched', known[matched]));
      i += 1 + matched.length;
      continue;
    }

    final fallback = _unknownToken.matchAsPrefix(text, i);
    if (fallback != null) {
      flush();
      final token = fallback.group(0)!;
      out.add(
        MentionSegment(
          token,
          names.myName.isNotEmpty && token == '@${names.myName}'
              ? MentionStyleKind.me
              : MentionStyleKind.member,
        ),
      );
      i = fallback.end;
      continue;
    }

    plain.write(ch);
    i++;
  }
  flush();
  return out;
}

// ── 전달할 사람 고르기 ──

/// 전달 대상 정렬 — 그 업무의 팀 사람이 먼저, 나머지는 이름순. 나는 뺀다.
List<ChatParticipant> orderAssignCandidates({
  required List<ChatParticipant> participants,
  required List<String> taskTeams,
  required MentionTargets targets,
  String? myId,
}) {
  final teamMemberIds = <String>{
    for (final t in targets.teams)
      if (taskTeams.contains(t.name))
        for (final m in t.members) m.userId,
  };
  final list = [
    for (final p in participants)
      if (p.isActive && p.userId != myId) p,
  ];
  list.sort((a, b) {
    final aTeam = teamMemberIds.contains(a.userId);
    final bTeam = teamMemberIds.contains(b.userId);
    if (aTeam != bTeam) return aTeam ? -1 : 1;
    return a.userName.compareTo(b.userName);
  });
  return list;
}
