import 'chat_mention.dart';

/// 입력창 '업무로 등록' 칩의 안내 한 줄
const kAsTaskHint = '보내면 업무 띠가 붙어 팀원 누구나 맡을 수 있어요';

/// 글에 이 방 팀을 부르는 `@팀이름` 이 들어 있는가 — 있어야 '업무로 등록' 칩이 뜬다.
/// [teamNames]는 mention-targets의 팀(기본 팀 목록은 쓰지 않는다 — 방에 없는 팀은 업무가 못 된다).
bool draftMentionsTeam(String text, Iterable<String> teamNames) {
  final names = teamNames.where((n) => n.isNotEmpty).toSet();
  if (names.isEmpty || !text.contains('@')) return false;
  final segments = tokenizeMentions(text, MentionNames(teams: names));
  return segments.any(
    (s) => s.kind == MentionStyleKind.team && names.contains(s.text.substring(1)),
  );
}

/// 보낼 때 asTask로 실을지 — 칩이 켜져 있고 팀 호출이 아직 글에 있을 때만
bool shouldSendAsTask({
  required bool chipOn,
  required String text,
  required Iterable<String> teamNames,
}) => chipOn && draftMentionsTeam(text, teamNames);
