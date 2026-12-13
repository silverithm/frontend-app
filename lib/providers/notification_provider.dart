import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../services/api_service.dart';

/// 알림함 종류 칩 — 서버 kind 값과 화면 이름. 순서가 칩 순서다.
enum NotificationKind {
  all(null, '전체'),
  approval('approval', '결재'),
  vacation('vacation', '휴무'),
  chat('chat', '채팅'),
  notice('notice', '공지·회의록'),
  work('work', '업무·일정');

  const NotificationKind(this.query, this.label);

  /// 서버에 보내는 값(null = 전부)
  final String? query;
  final String label;
}

class NotificationProvider with ChangeNotifier {
  NotificationProvider({ApiService? apiService})
    : _api = apiService ?? ApiService();

  final ApiService _api;

  List<NotificationItem> _notifications = [];
  bool _isLoading = false;
  String _errorMessage = '';

  /// 지금 보고 있는 종류 칩
  NotificationKind _kind = NotificationKind.all;

  /// 더 앞 알림이 서버에 남아 있다
  bool _hasMore = false;
  bool _isLoadingMore = false;

  /// 안 읽은 알림 수(종류와 상관없이 전체) — 한 쪽만 받으므로 서버가 센 값을 쓴다
  int _unreadCount = 0;

  /// 늦게 도착한 응답이 새 요청 결과를 덮지 않게 요청마다 번호를 붙인다
  int _generation = 0;

  List<NotificationItem> get notifications => _notifications;
  bool get isLoading => _isLoading;
  String get errorMessage => _errorMessage;
  int get unreadCount => _unreadCount;
  NotificationKind get kind => _kind;
  bool get hasMore => _hasMore;
  bool get isLoadingMore => _isLoadingMore;

  void setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void setError(String error) {
    _errorMessage = error;
    notifyListeners();
  }

  void clearError() {
    _errorMessage = '';
    notifyListeners();
  }

  /// 알림함 첫 쪽을 다시 받는다(지금 고른 종류). [resetKind]면 '전체'로 돌아간다 — 종을 새로 열 때.
  ///
  /// 예전엔 사람 id로 알림을 통째로 받았다. 관리자는 1만 건 가까이(9할이 채팅)를 앱을 켤 때·돌아올 때·
  /// 앱을 보는 중 푸시가 올 때마다 다시 받았다(2026-11-28). 이제 30건씩, 받는 사람은 서버가 토큰으로 정한다
  /// (관리자의 두 식별자 — 원시 id와 admin_ id — 도 서버가 함께 본다).
  Future<void> loadNotifications({bool resetKind = false}) async {
    if (resetKind) _kind = NotificationKind.all;
    final generation = ++_generation;
    try {
      setLoading(true);
      clearError();

      final response = await _api.getNotificationInbox(kind: _kind.query);
      if (generation != _generation) return; // 그새 종류를 바꿨다

      _notifications = _parseItems(response['notifications']);
      _hasMore = response['hasMore'] == true;
      _unreadCount =
          _parseCount(response['unreadCount']) ??
          _notifications.where((n) => n.isUnread).length;
      notifyListeners();
    } catch (e) {
      if (generation != _generation) return;
      setError('알림을 불러올 수 없습니다: $e');
      _notifications = [];
      _hasMore = false;
      notifyListeners();
    } finally {
      if (generation == _generation) setLoading(false);
    }
  }

  /// 종류 칩을 바꾼다 — 그 종류의 첫 쪽부터
  Future<void> selectKind(NotificationKind kind) async {
    if (_kind == kind && _notifications.isNotEmpty) return;
    _kind = kind;
    _notifications = [];
    _hasMore = false;
    notifyListeners();
    await loadNotifications();
  }

  /// 다음 쪽(더 앞 알림)을 이어 붙인다
  Future<void> loadMore() async {
    if (!_hasMore || _isLoadingMore || _isLoading || _notifications.isEmpty) {
      return;
    }
    final lastId = int.tryParse(_notifications.last.id);
    if (lastId == null) return;
    final generation = _generation;
    _isLoadingMore = true;
    notifyListeners();
    try {
      final response = await _api.getNotificationInbox(
        kind: _kind.query,
        beforeId: lastId,
      );
      if (generation != _generation) return;
      final seen = {for (final n in _notifications) n.id};
      _notifications = [
        ..._notifications,
        ..._parseItems(
          response['notifications'],
        ).where((n) => !seen.contains(n.id)),
      ];
      _hasMore = response['hasMore'] == true;
      final count = _parseCount(response['unreadCount']);
      if (count != null) _unreadCount = count;
    } catch (e) {
      // 다음 쪽만 실패 — 받은 목록은 그대로 두고, 끝까지 내리면 다시 시도한다
      print('[NotificationProvider] 다음 쪽 받기 실패: $e');
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  static List<NotificationItem> _parseItems(Object? raw) {
    if (raw is! List) return [];
    return [
      for (final n in raw)
        if (n is Map) NotificationItem.fromJson(Map<String, dynamic>.from(n)),
    ];
  }

  static int? _parseCount(Object? raw) =>
      raw is num ? raw.toInt() : int.tryParse(raw?.toString() ?? '');

  Future<void> markAsRead(String notificationId) async {
    final index = _notifications.indexWhere((n) => n.id == notificationId);
    if (index == -1) return;

    // 즉시 UI 업데이트
    if (_notifications[index].isUnread && _unreadCount > 0) _unreadCount--;
    _notifications[index].isUnread = false;
    notifyListeners();

    // 백엔드 API 호출
    try {
      await _api.markNotificationAsRead(notificationId: notificationId);
    } catch (e) {
      print('[NotificationProvider] 읽음 처리 API 실패: $e');
    }
  }

  /// [alsoUserId]는 loadNotifications와 같은 이유 — 관리자는 식별자가 둘이라
  /// 한쪽만 읽음 처리하면 나머지가 안 읽음으로 남아 배지가 계속 켜져 있다.
  Future<void> markAllAsRead(String userId, {String? alsoUserId}) async {
    // 즉시 UI 업데이트
    for (var notification in _notifications) {
      notification.isUnread = false;
    }
    _unreadCount = 0;
    notifyListeners();

    // 백엔드 API 호출
    for (final id in <String>{userId, if (alsoUserId != null) alsoUserId}) {
      try {
        await _api.markAllNotificationsAsRead(userId: id);
      } catch (e) {
        print('[NotificationProvider] 전체 읽음 처리 API 실패: $e');
      }
    }
  }
}

class NotificationItem {
  final String id;
  final String title;
  final String message;
  final String type; // 'vacation_approved', 'vacation_rejected', 'system'

  /// 새 종류 이름 — 옛 앱이 결재 상세로 열도록 type은 'approval'(또는 'general')로 두고 여기에 담아 온다.
  /// 있으면 이 값을 먼저 보고, 없으면 [type]을 본다.
  final String? subType;

  /// 이 알림이 가리키는 대상의 id — 채팅방, 공지, 회의록, 결재 문서 등.
  /// 서버가 relatedEntityId로 늘 함께 내려주는데 앱이 읽지 않아, 알림을 눌러도
  /// 그 대상까지 못 가고 목록에서 멈췄다(채팅 알림이 방이 아니라 목록으로 가던 이유).
  final int? relatedEntityId;

  /// 대상의 종류 — 일정 알림은 type이 `general`이라 이 값(schedule…)으로 갈 곳을 안다
  final String? relatedEntityType;

  /// 알림을 일으킨 사람 — 채팅식 번호('12' 직원, 'admin_3' 시설장). 서버 V1.111.0(2026-11-19)부터
  /// 내려온다. 그 전에 생긴 알림은 비어 있어 [actorName]으로 글에서 이름을 읽는다.
  final String? actorId;

  final DateTime createdAt;
  bool isUnread;

  NotificationItem({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    this.subType,
    required this.createdAt,
    this.relatedEntityId,
    this.relatedEntityType,
    this.actorId,
    this.isUnread = true,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: json['id']?.toString() ?? '',
      title: json['title'] ?? '',
      message: json['message'] ?? '',
      type: json['type'] ?? 'system',
      subType: () {
        final raw = json['subType']?.toString().trim() ?? '';
        return raw.isEmpty ? null : raw;
      }(),
      relatedEntityId: int.tryParse(json['relatedEntityId']?.toString() ?? ''),
      relatedEntityType: json['relatedEntityType']?.toString(),
      actorId: () {
        final raw = json['actorId']?.toString().trim() ?? '';
        return raw.isEmpty ? null : raw;
      }(),
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      isUnread: !(json['isRead'] ?? false),
    );
  }

  // 이름(직책) — 웹 notificationActor.ts와 같은 규칙. 한글·영문으로 시작, 20자 안쪽.
  static const String _namePattern =
      r'([가-힣A-Za-z][가-힣A-Za-z ·]{0,18}?)\s*(?:\([^)]{1,20}\))?';
  static final RegExp _chatSender = RegExp('^\\s*$_namePattern\\s*\$');
  static final RegExp _sentenceSubject = RegExp(
    '^\\s*$_namePattern\\s*님(?:이|의|께서)\\s',
  );

  /// 알림을 일으킨 사람 이름 — 사진 찾기용. 채팅은 제목이 보낸 사람, 휴무 신청·결재·업무·회의록은
  /// 글이 "한희정(조리원)님이 …"로 시작한다. 가입 요청은 아직 직원이 아니라 찾지 않는다.
  /// 이동·아이콘을 정할 때 보는 종류 — subType이 먼저
  String get effectiveType => subType ?? type;

  String? get actorName {
    final kind = effectiveType.toLowerCase();
    RegExpMatch? match;
    if (kind == 'chat') {
      match = _chatSender.firstMatch(title);
    } else if (kind == 'vacation_submitted' ||
        kind == 'approval' ||
        kind == 'approval_circulation' ||
        kind == 'approval_delegation' ||
        kind == 'work_task' ||
        kind == 'meeting_minutes') {
      match = _sentenceSubject.firstMatch(message);
    }
    final name = match?.group(1)?.trim();
    return (name == null || name.isEmpty) ? null : name;
  }

  /// 알림 종류마다 아이콘·색 — 예전에는 휴무 승인·반려 말고는 모두 회색 종이었다
  IconData get icon {
    final type = effectiveType;
    switch (type) {
      case 'vacation_approved':
        return Icons.check_circle;
      case 'vacation_rejected':
        return Icons.cancel;
      case 'system':
        return Icons.info;
      case 'chat':
        return Icons.chat_bubble_outline_rounded;
      case 'approval':
        return Icons.fact_check_outlined;
      case 'approval_reminder':
        return Icons.schedule_rounded;
      case 'approval_delegation':
        return Icons.swap_horiz_rounded;
      case 'approval_circulation':
        return Icons.mark_email_read_outlined;
      case 'work_task':
        return Icons.checklist_rounded;
      case 'notice':
        return Icons.campaign_outlined;
      case 'meeting_minutes':
        return Icons.edit_note_rounded;
    }
    if (type.startsWith('vacation')) return Icons.beach_access_outlined;
    if (type.startsWith('member_join')) return Icons.person_add_alt_1_outlined;
    if (relatedEntityType?.startsWith('schedule') ?? false) {
      return Icons.event_outlined;
    }
    return Icons.notifications;
  }

  /// 알림 머리 아이콘 색 — 색은 상태에만 쓴다(웹 DESIGN.md '색은 상태만').
  /// 휴무 승인·거절만 결과(상태)라 초록·빨강이고, 나머지 종류는 모두 기본 틸이다 —
  /// 예전에는 업무=노랑·일정=파랑처럼 종류마다 색을 돌려 써서 대기(노랑)·정보(파랑)와 섞였다.
  Color get color {
    switch (type) {
      case 'vacation_approved':
        return AppSemanticColors.statusSuccessIcon;
      case 'vacation_rejected':
        return AppSemanticColors.statusErrorIcon;
    }
    return AppSemanticColors.brandDefault;
  }

  String get timeAgo {
    final now = DateTime.now();
    final difference = now.difference(createdAt);

    if (difference.inDays >= 7) {
      // 일주일이 넘으면 '9일 전'처럼 다시 세어야 하는 표기 대신 날짜로 — 채팅 목록·공지 카드와 같은 기준(7일)
      return '${createdAt.month}/${createdAt.day}';
    } else if (difference.inDays > 0) {
      return '${difference.inDays}일 전';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}시간 전';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}분 전';
    } else {
      return '방금 전';
    }
  }
}
