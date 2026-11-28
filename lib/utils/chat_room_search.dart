import '../models/chat_room.dart';

/// 채팅방 목록 검색 — 방 이름과 목록에 실려 오는 참여자 이름(avatars, 많아야 4명)으로 거른다.
/// 웹 채팅방 검색(chatRoomSearch.ts)과 같은 규칙: 앞뒤 공백·대소문자 무시, 빈 검색어면 그대로.
/// 순서(고정한 방 먼저·최근순)는 받은 목록 그대로 둔다.
List<ChatRoom> filterChatRooms(List<ChatRoom> rooms, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return rooms;
  return rooms.where((room) {
    if (room.name.toLowerCase().contains(q)) return true;
    for (final a in room.avatars) {
      if (a.userName.toLowerCase().contains(q)) return true;
    }
    for (final p in room.participants) {
      if (p.userName.toLowerCase().contains(q)) return true;
    }
    return false;
  }).toList();
}
