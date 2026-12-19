import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/providers/chat_provider.dart';

/// 서버가 저장을 끝낸 뒤 응답을 읽다 걸려도 '전송 실패'로 보이지 않게 하는 규칙(R15).
void main() {
  test('{message: {...}} 응답에서 저장된 메시지를 꺼낸다', () {
    final m = ChatProvider.parseSavedMessage({
      'success': true,
      'message': {'id': 7, 'chatRoomId': 3, 'senderId': '1', 'senderName': '가', 'type': 'FILE', 'fileName': 'a.jpg'},
    });
    expect(m, isNotNull);
    expect(m!.id, 7);
  });

  test('메시지 본문이 그대로 와도 읽는다', () {
    final m = ChatProvider.parseSavedMessage({'id': 9, 'chatRoomId': 3, 'type': 'TEXT', 'content': '안녕'});
    expect(m?.id, 9);
  });

  test('읽을 수 없는 응답은 던지지 않고 null — 호출부가 실패로 다루지 않는다', () {
    expect(ChatProvider.parseSavedMessage({'message': 'ok'}), isNull);
    expect(ChatProvider.parseSavedMessage({'id': 'x', 'chatRoomId': 'y'}), isNull);
  });
}
