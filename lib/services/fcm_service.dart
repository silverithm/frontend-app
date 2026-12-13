import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../services/api_service.dart';
import '../models/fcm_token_update_dto.dart';
import '../screens/my_vacation_screen.dart';
import '../screens/approval_hub_screen.dart';
import '../screens/approval_delegation_screen.dart';
import '../screens/admin_user_management_screen.dart';
import '../screens/notice_detail_screen.dart';
import '../screens/notice_list_screen.dart';
import '../screens/chat_room_list_screen.dart';
import '../screens/calendar_screen.dart';
import '../screens/meeting_minutes_detail_screen.dart';
import '../screens/meeting_minutes_list_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/admin_vacation_management_screen.dart';
import '../screens/approval_detail_loader_screen.dart';
import '../screens/work_task_list_screen.dart';
import 'push_navigation_gate.dart';

/// 알림 data의 type이 어떤 화면으로 이어져야 하는지를 나타낸다.
enum FCMDestination {
  vacation,
  vacationApproval,
  approval,
  notice,
  chat,
  schedule,
  meetingMinutes,
  memberManagement,
  myProfile,
  workTask,

  /// 대결을 맡았다는 알림 — 대결 지정 화면
  approvalDelegation,
  unknown,
}

/// 알림 type 문자열 → 이동할 화면 종류. Navigator/BuildContext에 의존하지 않는
/// 순수 함수라 단위 테스트로 매핑 누락을 바로 잡아낼 수 있다.
///
/// [relatedEntityType]은 알림함 항목에만 있다. 일정 알림은 알림함의 종류 칸에 따로 자리가 없어
/// `general`로 저장되고, 무엇인지는 relatedEntityType(schedule·schedule_start_reminder …)이 말한다.
/// 푸시는 data의 type이 처음부터 `schedule`이라 이 값이 필요 없다.
FCMDestination resolveFCMDestination(String type, {String? relatedEntityType}) {
  // 백엔드 타입: vacation_*, chat, schedule, notice, approval, work_task 등
  //
  // 휴가 '신청' 알림은 관리자에게만 간다(VacationService.sendVacationSubmittedNotificationToAdmins).
  // 받는 사람이 할 일은 승인/반려인데 '내 휴무'로 보내면 정작 그 신청을 볼 수 없다.
  if (type == 'vacation_submitted') return FCMDestination.vacationApproval;
  // vacation_approved·rejected, 마감 임박(vacation_deadline_reminder)·조정(vacation_adjustment),
  // 알림함의 vacation_reminder까지 — 모두 내 휴무에서 처리한다
  if (type.startsWith('vacation')) return FCMDestination.vacation;

  switch (type) {
    case 'approval':
    // 미결재 알림·공람도 문서 하나를 가리킨다 — 결재 상세로
    case 'approval_reminder':
    case 'approval_circulation':
      return FCMDestination.approval;
    case 'approval_delegation':
      return FCMDestination.approvalDelegation;
    case 'notice':
      return FCMDestination.notice;
    case 'chat':
      return FCMDestination.chat;
    case 'schedule':
      return FCMDestination.schedule;
    case 'meeting_minutes':
      return FCMDestination.meetingMinutes;
    case 'member_join_requested':
    case 'member_withdrawal':
      return FCMDestination.memberManagement;
    case 'member_join_approved':
    case 'member_join_rejected':
      return FCMDestination.myProfile;
    case 'work_task':
      return FCMDestination.workTask;
  }
  if (relatedEntityType != null && relatedEntityType.startsWith('schedule')) {
    return FCMDestination.schedule;
  }
  return FCMDestination.unknown;
}

/// 알림에서 열어야 할 화면. **푸시(FCM)와 앱 안 알림함이 같은 함수를 쓴다.**
///
/// 예전에는 두 곳이 각자 매핑을 갖고 있었고, 알림함 쪽이 뒤처져 있었다 — 채팅 알림을
/// 눌러도 방이 아니라 목록에서 멈추고, 회의록·가입요청은 아예 아무 일도 일어나지 않았다.
/// 규칙이 한 곳에 있어야 한쪽만 낡는 일이 없다.
///
/// [entityId]는 그 알림이 가리키는 대상의 id다. 푸시는 data의 roomId/noticeId/minutesId/
/// scheduleId/requestId/taskId로, 알림함은 저장된 relatedEntityId로 같은 값을 받는다.
/// 대상을 못 찾으면(id 없음) 목록 화면으로라도 보내고, 목록조차 없는 종류만 null이다.
Widget? screenForNotification(
  FCMDestination destination, {
  int? entityId,
  DateTime? scheduleDate,
}) {
  switch (destination) {
    case FCMDestination.vacation:
      return const MyVacationScreen();
    case FCMDestination.vacationApproval:
      return const AdminVacationManagementScreen();
    case FCMDestination.approval:
      // 결재 알림은 문서 하나를 가리킨다(결재할 차례·승인·반려) — 결재함 목록에서 다시
      // 찾게 하지 않고 그 문서를 연다. 번호가 없을 때만 결재함으로.
      return entityId != null
          ? ApprovalDetailLoaderScreen(approvalId: entityId)
          : const ApprovalHubScreen(initialTab: 1);
    case FCMDestination.notice:
      return entityId != null
          ? NoticeDetailScreen(noticeId: entityId)
          : const NoticeListScreen();
    case FCMDestination.chat:
      // roomId가 있으면 목록에서 멈추지 않고 그 대화까지 연다
      return ChatRoomListScreen(initialRoomId: entityId);
    case FCMDestination.schedule:
      // 일정은 별도 상세 화면이 없어 그 날짜의 달력을 펴 주고, id가 있으면 그 카드를 강조한다
      return CalendarScreen(
        initialScheduleDate: scheduleDate,
        highlightedScheduleId: entityId,
      );
    case FCMDestination.meetingMinutes:
      return entityId != null
          ? MeetingMinutesDetailScreen(minutesId: entityId)
          : const MeetingMinutesListScreen();
    case FCMDestination.memberManagement:
      return const AdminUserManagementScreen();
    case FCMDestination.myProfile:
      return const ProfileScreen();
    case FCMDestination.workTask:
      // 배정 알림은 그 업무를, 매일 아침 알림은 가장 급한 업무를 가리킨다
      return WorkTaskListScreen(openTaskId: entityId);
    case FCMDestination.approvalDelegation:
      return const ApprovalDelegationScreen();
    case FCMDestination.unknown:
      return null;
  }
}

/// 푸시 data에서 [screenForNotification]에 넘길 대상 id를 꺼낸다.
/// 종류마다 키 이름이 다르다(roomId/noticeId/minutesId/scheduleId/requestId/taskId).
int? entityIdFromFCMData(FCMDestination destination, Map<String, dynamic> data) {
  String? raw;
  switch (destination) {
    case FCMDestination.chat:
      raw = data['roomId']?.toString();
      break;
    case FCMDestination.notice:
      raw = data['noticeId']?.toString();
      break;
    case FCMDestination.meetingMinutes:
      raw = data['minutesId']?.toString();
      break;
    case FCMDestination.schedule:
      raw = data['scheduleId']?.toString();
      break;
    case FCMDestination.approval:
      final a = data['requestId']?.toString() ?? '';
      raw = a.isNotEmpty ? a : data['approvalId']?.toString();
      break;
    case FCMDestination.workTask:
      raw = data['taskId']?.toString();
      break;
    default:
      raw = null;
  }
  return raw == null ? null : int.tryParse(raw);
}

class FCMService {
  static final FCMService _instance = FCMService._internal();
  factory FCMService() => _instance;
  FCMService._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  String? _currentToken;

  // 토큰 재갱신 시 서버 전송을 위한 사용자 정보 저장
  String? _currentUserId;
  bool _isAdmin = false;

  /// 알림 탭으로 화면을 이동할 때 쓰는 전역 네비게이터 키.
  /// 예전엔 AuthWrapper의 BuildContext를 캐싱해 썼는데(`_globalContext`), 화면 스택이
  /// 바뀌거나 그 위젯이 재구성되는 사이에 `context.mounted`가 false가 되면 조용히
  /// 실패했다 (회의록 서명 알림을 눌러도 안 열리던 사고의 원인 중 하나).
  /// MaterialApp(ShadcnApp)에 직접 물린 이 키는 앱이 살아있는 한 항상 유효하다.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// 알림 탭 이동은 로그인된 메인 화면이 뜬 뒤에만 한다([PushNavigationGate] 참고).
  late final PushNavigationGate _navigationGate =
      PushNavigationGate(_openScreenFor);
  void Function(RemoteMessage)? onForegroundMessage;

  /// 로그인된 메인 화면이 떴다 — 그 전에 누른 알림이 있으면 이제 그 화면으로 간다.
  void attachSession() => _navigationGate.open();

  /// 메인 화면이 내려갔다(로그아웃 등) — 그 뒤 누른 알림은 다시 로그인될 때까지 기다린다.
  void detachSession() => _navigationGate.close();

  /// FCM 서비스 초기화
  Future<void> initialize() async {
    try {
      // 로컬 알림 설정 (권한 요청보다 먼저)
      await _initializeLocalNotifications();
      // 앱이 꺼진 뒤 남아 있던 로컬 알림(안드로이드 포그라운드 알림)을 눌러 켜진 경우 —
      // 이 탭은 onDidReceiveNotificationResponse로 오지 않는다
      await _handleLocalNotificationLaunch();

      // 알림 권한 요청
      await _requestPermissions();

      // iOS 포그라운드 알림 표시 옵션 설정
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await _firebaseMessaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
        log('[FCM] iOS 포그라운드 알림 표시 옵션 설정 완료');

        // iOS에서 APNS 토큰 수동 설정
        await _setAPNSToken();
      }

      // FCM 토큰 획득 (서버 전송은 로그인 후 실행)
      await _getTokenOnly();

      // 토큰 갱신 리스너 설정
      _setupTokenRefreshListener();

      // 메시지 리스너 설정
      _setupMessageListeners();

      log('[FCM] FCM 서비스 초기화 완료');
    } catch (e) {
      log('[FCM] FCM 서비스 초기화 실패: $e');
    }
  }
  
  /// 알림 권한 요청
  Future<void> _requestPermissions() async {
    NotificationSettings settings = await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      announcement: false,
    );
    
    log('[FCM] 알림 권한 상태: ${settings.authorizationStatus}');
  }
  
  /// iOS에서 APNS 토큰 수동 설정
  Future<void> _setAPNSToken() async {
    try {
      // Firebase Messaging v15+ 에서는 setAPNSToken이 제거됨
      // 대신 getAPNSToken()을 여러 번 호출하여 토큰 활성화
      for (int i = 0; i < 5; i++) {
        try {
          final apnsToken = await _firebaseMessaging.getAPNSToken();
          if (apnsToken != null && apnsToken.isNotEmpty) {
            log('[FCM] APNS 토큰 확인됨 (시도 ${i + 1}): ${apnsToken.substring(0, 20)}...');
            return;
          }
        } catch (e) {
          log('[FCM] APNS 토큰 확인 시도 ${i + 1} 실패: $e');
        }
        
        await Future.delayed(Duration(milliseconds: 500));
      }
      
      log('[FCM] APNS 토큰 설정 시간 초과');
    } catch (e) {
      log('[FCM] APNS 토큰 설정 실패: $e');
    }
  }
  
  /// 로컬 알림 초기화
  Future<void> _initializeLocalNotifications() async {
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/carev_icon');
    
    const DarwinInitializationSettings initializationSettingsiOS =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
      requestCriticalPermission: false,
    );
    
    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsiOS,
    );
    
    await _localNotifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );
    
    // iOS 로컬 알림 권한 별도 요청
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await _requestIOSLocalNotificationPermissions();
    }
    
    // Android 알림 채널 생성
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'high_importance_channel',
      'High Importance Notifications',
      description: '중요한 알림을 위한 채널',
      importance: Importance.high,
    );
    
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }
  
  /// iOS 로컬 알림 권한 요청
  Future<void> _requestIOSLocalNotificationPermissions() async {
    final iosImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
    
    if (iosImplementation != null) {
      final bool? result = await iosImplementation.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      log('[FCM] iOS 로컬 알림 권한 요청 결과: $result');
    }
  }
  
  /// FCM 토큰만 획득 (서버 전송 없이)
  Future<void> _getTokenOnly() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        // iOS는 APNs 디바이스 토큰이 먼저 도착해야 FCM 토큰이 발급된다.
        // 첫 설치 직후에는 권한 팝업 → APNs 등록까지 수십 초가 걸릴 수 있어,
        // 짧게 몇 번 찔러보고 포기하면 토큰이 영영 등록되지 않는다 (실제 발생한 버그).
        log('[FCM] iOS FCM 토큰 획득 — APNS 토큰 대기 시작');
        await _waitForAPNSToken();

        try {
          final token = await _firebaseMessaging.getToken();
          if (token != null && token.isNotEmpty) {
            _currentToken = token;
            log('[FCM] FCM 토큰 획득 성공: ${token.substring(0, 20)}...');
            return;
          }
        } catch (e) {
          log('[FCM] FCM 토큰 획득 실패: $e');
        }

        // 아직 실패 — APNs 등록이 늦는 것뿐일 수 있으니 백그라운드에서 계속 재시도.
        // 성공하면 저장된 사용자 정보로 서버 업로드까지 이어진다.
        log('[FCM] FCM 토큰 미획득 — 백그라운드 재시도 예약');
        _scheduleTokenRetry();
        return;
      }

      // Android는 기존 로직
      final token = await _firebaseMessaging.getToken();
      if (token != null) {
        _currentToken = token;
        log('[FCM] FCM 토큰 획득: ${token.substring(0, 20)}...');
      }
    } catch (e) {
      log('[FCM] FCM 토큰 획득 실패: $e');
    }
  }
  
  /// iOS 시뮬레이터 여부 확인
  bool _isIOSSimulator() {
    if (!kIsWeb && Platform.isIOS) {
      // iOS 시뮬레이터는 x86_64 또는 arm64 아키텍처를 사용
      // 하지만 더 정확한 방법은 없으므로 기본적으로 false 반환
      // 실제로는 네이티브 코드에서 확인해야 하지만, 
      // 여기서는 APNS 토큰 획득 실패로 판단
      return false;
    }
    return false;
  }
  
  /// FCM 토큰 획득 실패 시 백그라운드 재시도 (15초 간격, 최대 20회 = 5분).
  /// 성공하면 로그인돼 있는 경우 서버 업로드까지 수행한다.
  Timer? _tokenRetryTimer;
  int _tokenRetryCount = 0;

  void _scheduleTokenRetry() {
    _tokenRetryTimer?.cancel();
    _tokenRetryCount = 0;
    _tokenRetryTimer = Timer.periodic(const Duration(seconds: 15), (timer) async {
      _tokenRetryCount++;
      if (_currentToken != null || _tokenRetryCount > 20) {
        timer.cancel();
        return;
      }
      try {
        final token = await _firebaseMessaging.getToken();
        if (token != null && token.isNotEmpty) {
          timer.cancel();
          _currentToken = token;
          log('[FCM] 재시도 ${_tokenRetryCount}회차에 FCM 토큰 획득: ${token.substring(0, 20)}...');
          if (_currentUserId != null && _currentUserId!.isNotEmpty) {
            if (_isAdmin) {
              await ApiService().updateAdminFcmToken(
                  userId: _currentUserId!, fcmToken: token);
            } else {
              await ApiService().updateFcmToken(
                  memberId: _currentUserId!, fcmToken: token);
            }
            log('[FCM] 재시도 획득 토큰 서버 전송 완료');
          }
        }
      } catch (e) {
        log('[FCM] 토큰 재시도 ${_tokenRetryCount}/20 실패: $e');
      }
    });
  }

  /// iOS에서 APNS 토큰이 설정될 때까지 대기 (최대 30초)
  Future<void> _waitForAPNSToken() async {
    const maxAttempts = 30;
    const delay = Duration(seconds: 1);

    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        final apnsToken = await _firebaseMessaging.getAPNSToken();
        if (apnsToken != null) {
          log('[FCM] APNS 토큰 확인됨: ${apnsToken.substring(0, 20)}...');
          return;
        }
      } catch (e) {
        log('[FCM] APNS 토큰 확인 시도 ${attempt + 1}/$maxAttempts: $e');
      }
      
      if (attempt < maxAttempts - 1) {
        await Future.delayed(delay);
      }
    }
    
    log('[FCM] APNS 토큰 대기 시간 초과, FCM 토큰 획득을 계속 진행합니다.');
  }

  
  /// 토큰 갱신 리스너 설정
  void _setupTokenRefreshListener() {
    _firebaseMessaging.onTokenRefresh.listen((newToken) async {
      log('[FCM] FCM 토큰 갱신됨: ${newToken.substring(0, 20)}...');
      _currentToken = newToken;

      // 로그인 상태인 경우 (사용자 ID가 저장되어 있는 경우) 서버로 재전송
      if (_currentUserId != null && _currentUserId!.isNotEmpty) {
        log('[FCM] 토큰 갱신 - 서버로 재전송 시작 (userId: $_currentUserId, isAdmin: $_isAdmin)');
        try {
          if (_isAdmin) {
            await ApiService().updateAdminFcmToken(
              userId: _currentUserId!,
              fcmToken: newToken,
            );
          } else {
            await ApiService().updateFcmToken(
              memberId: _currentUserId!,
              fcmToken: newToken,
            );
          }
          log('[FCM] 토큰 갱신 후 서버 전송 완료');
        } catch (e) {
          log('[FCM] 토큰 갱신 후 서버 전송 실패: $e');
        }
      } else {
        log('[FCM] 토큰 갱신됨 - 로그인 상태 아님, 서버 전송 건너뜀');
      }
    });
  }
  
  /// 메시지 리스너 설정
  void _setupMessageListeners() {
    // 포그라운드 메시지 처리
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
    
    // 백그라운드 메시지 클릭 처리
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageOpenedApp);
    
    // 앱이 종료된 상태에서 알림 클릭으로 앱이 시작된 경우
    _handleInitialMessage();
  }
  
  /// 포그라운드 메시지 처리
  void _handleForegroundMessage(RemoteMessage message) {
    log('[FCM] 포그라운드 메시지 수신: ${message.notification?.title}');
    log('[FCM] 메시지 내용: ${message.notification?.body}');
    log('[FCM] 메시지 데이터: ${message.data}');

    // iOS는 setForegroundNotificationPresentationOptions(alert: true)로 시스템이
    // 원본 푸시를 이미 배너로 띄운다 — 여기서 로컬 알림까지 만들면 같은 알림이 2개 뜬다.
    // Android는 포그라운드 자동 표시가 없으므로 로컬 알림이 필요하다.
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      _showLocalNotification(message);
    }

    // 포그라운드 콜백 호출
    onForegroundMessage?.call(message);
  }
  
  /// 로컬 알림 표시
  Future<void> _showLocalNotification(RemoteMessage message) async {
    log('[FCM] 로컬 알림 표시 시작');
    
    final notification = message.notification;
    if (notification != null) {
      log('[FCM] 알림 제목: ${notification.title}');
      log('[FCM] 알림 내용: ${notification.body}');
      
      const AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
        'high_importance_channel',
        'High Importance Notifications',
        channelDescription: '중요한 알림을 위한 채널',
        importance: Importance.high,
        priority: Priority.high,
        showWhen: true,
        icon: '@mipmap/carev_icon',
        playSound: true,
        enableVibration: true,
      );
      
      const DarwinNotificationDetails iOSPlatformChannelSpecifics =
          DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
      );
      
      const NotificationDetails platformChannelSpecifics =
          NotificationDetails(
        android: androidPlatformChannelSpecifics,
        iOS: iOSPlatformChannelSpecifics,
      );
      
      try {
        // 고유한 ID 생성 (시간 기반)
        final notificationId = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        
        await _localNotifications.show(
          notificationId,
          notification.title,
          notification.body,
          platformChannelSpecifics,
          payload: json.encode(message.data),
        );
        log('[FCM] 로컬 알림 표시 완료 (ID: $notificationId)');
      } catch (e) {
        log('[FCM] 로컬 알림 표시 실패: $e');
      }
    } else {
      log('[FCM] 알림 데이터가 없음');
    }
  }
  
  /// 백그라운드에서 알림 클릭 처리
  void _handleMessageOpenedApp(RemoteMessage message) {
    log('[FCM] 백그라운드 알림 클릭: ${message.notification?.title}');
    _handleNotificationNavigation(message);
  }
  
  /// 앱 종료 상태에서 알림 클릭으로 시작된 경우 처리
  Future<void> _handleInitialMessage() async {
    final initialMessage = await _firebaseMessaging.getInitialMessage();
    if (initialMessage != null) {
      log('[FCM] 앱 시작 알림 클릭: ${initialMessage.notification?.title}');
      _handleNotificationNavigation(initialMessage);
    }
  }
  
  /// 로컬 알림 클릭 처리
  void _onNotificationTapped(NotificationResponse response) {
    log('[FCM] 로컬 알림 클릭: ${response.payload}');
    _handlePayload(response.payload);
  }

  Future<void> _handleLocalNotificationLaunch() async {
    try {
      final details = await _localNotifications.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp != true) return;
      log('[FCM] 로컬 알림으로 앱 시작: ${details!.notificationResponse?.payload}');
      _handlePayload(details.notificationResponse?.payload);
    } catch (e) {
      log('[FCM] 로컬 알림 시작 정보 확인 실패: $e');
    }
  }

  void _handlePayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final data = json.decode(payload) as Map<String, dynamic>;
      _navigationGate.handle(data);
    } catch (e) {
      log('[FCM] 알림 페이로드 파싱 실패: $e');
    }
  }

  /// 알림 클릭 시 네비게이션 처리
  void _handleNotificationNavigation(RemoteMessage message) {
    log('[FCM] 알림 네비게이션: ${message.data}');
    _navigationGate.handle(message.data);
  }

  /// 타입별 화면 이동 — [PushNavigationGate]가 로그인된 메인 화면이 뜬 뒤에만 부른다.
  void _openScreenFor(Map<String, dynamic> data) {
    // 새 종류는 subType에 담겨 온다(옛 앱 호환으로 type은 approval) — 있으면 먼저 본다
    final sub = data['subType']?.toString() ?? '';
    final type = sub.isNotEmpty ? sub : (data['type']?.toString() ?? '');
    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      // 메인 화면이 떠 있으면 네비게이터는 늘 있다 — 여기 오면 순서가 어긋난 것이다
      log('[FCM] 네비게이터 없음 — 알림 이동 못 함 (type: $type, data: $data)');
      return;
    }

    final destination = resolveFCMDestination(type);
    final entityId = entityIdFromFCMData(destination, data);
    final scheduleDate = DateTime.tryParse(data['scheduleDate']?.toString() ?? '');
    log('[FCM] 알림 이동 처리 시작 (type: $type, destination: $destination, data: $data)');

    // 화면 선택 규칙은 알림함과 함께 쓴다 — 한쪽만 낡으면 "알람은 뜨는데 눌러도
    // 엉뚱한 데로 가는" 사고가 조용히 재발한다.
    final screen = screenForNotification(
      destination,
      entityId: entityId,
      scheduleDate: scheduleDate,
    );

    if (screen == null) {
      log('[FCM] 알 수 없는 알림 type — 이동하지 않음 (type: "$type", data: $data)');
      return;
    }

    navigator.push(MaterialPageRoute(builder: (_) => screen));
  }

  /// 현재 FCM 토큰 반환
  String? get currentToken => _currentToken;
  
  /// 로그인 후 토큰 서버 전송 (직원용)
  Future<void> sendTokenToServer(String memberId) async {
    log('[FCM] sendTokenToServer 호출됨 (memberId: $memberId)');
    log('[FCM] 현재 토큰 상태: ${_currentToken != null ? '있음 (${_currentToken!.length}자)' : '없음'}');

    // 토큰 재갱신 시 사용할 사용자 정보 저장
    _currentUserId = memberId;
    _isAdmin = false;

    if (_currentToken != null && _currentToken!.isNotEmpty) {
      try {
        log('[FCM] 서버로 토큰 전송 시작...');
        await ApiService().updateFcmToken(
          memberId: memberId,
          fcmToken: _currentToken!,
        );
        log('[FCM] 로그인 후 토큰 전송 완료 (memberId: $memberId)');
      } catch (e) {
        log('[FCM] 로그인 후 토큰 전송 실패: $e');
      }
    } else {
      log('[FCM] FCM 토큰이 없어 서버 전송 불가');
      log('[FCM] 토큰 재획득 시도...');

      // 토큰이 없다면 다시 획득 시도
      await _getTokenOnly();

      if (_currentToken != null && _currentToken!.isNotEmpty) {
        try {
          log('[FCM] 재획득된 토큰으로 서버 전송 시작...');
          await ApiService().updateFcmToken(
            memberId: memberId,
            fcmToken: _currentToken!,
          );
          log('[FCM] 토큰 재획득 후 전송 완료 (memberId: $memberId)');
        } catch (e) {
          log('[FCM] 토큰 재획득 후 전송 실패: $e');
        }
      } else {
        log('[FCM] 토큰 재획득도 실패 - 서버 전송 불가');
      }
    }
  }

  /// 로그인 후 Admin 토큰 서버 전송 (관리자용)
  Future<void> sendAdminTokenToServer(String userId) async {
    log('[FCM] sendAdminTokenToServer 호출됨 (userId: $userId)');
    log('[FCM] 현재 토큰 상태: ${_currentToken != null ? '있음 (${_currentToken!.length}자)' : '없음'}');

    // 토큰 재갱신 시 사용할 사용자 정보 저장
    _currentUserId = userId;
    _isAdmin = true;

    if (_currentToken != null && _currentToken!.isNotEmpty) {
      try {
        log('[FCM] 서버로 토큰 전송 시작...');
        await ApiService().updateAdminFcmToken(
          userId: userId,
          fcmToken: _currentToken!,
        );
        log('[FCM] 로그인 후 토큰 전송 완료 (userId: $userId)');
      } catch (e) {
        log('[FCM] 로그인 후 토큰 전송 실패: $e');
      }
    } else {
      log('[FCM] FCM 토큰이 없어 서버 전송 불가');
      log('[FCM] 토큰 재획득 시도...');

      // 토큰이 없다면 다시 획득 시도
      await _getTokenOnly();

      if (_currentToken != null && _currentToken!.isNotEmpty) {
        try {
          log('[FCM] 재획득된 토큰으로 서버 전송 시작...');
          await ApiService().updateAdminFcmToken(
            userId: userId,
            fcmToken: _currentToken!,
          );
          log('[FCM] 토큰 재획득 후 전송 완료 (userId: $userId)');
        } catch (e) {
          log('[FCM] 토큰 재획득 후 전송 실패: $e');
        }
      } else {
        log('[FCM] 토큰 재획득도 실패 - 서버 전송 불가');
      }
    }
  }

  /// 로그아웃 시 사용자 정보 초기화
  void clearUserInfo() {
    log('[FCM] 사용자 정보 초기화');
    _currentUserId = null;
    _isAdmin = false;
  }

  /// 로그아웃 시 토큰 폐기: 서버에서 삭제 + 기기 토큰 재발급 무효화.
  /// 이후 다른 계정으로 로그인해도 이전 계정으로 알림이 가지 않는다.
  Future<void> revokeToken() async {
    final userId = _currentUserId;
    final isAdmin = _isAdmin;
    // 이 기기 토큰을 함께 보내야 서버가 이 기기만 해제한다.
    // 안 보내면 같은 계정으로 쓰던 다른 기기까지 알림이 멈춘다.
    final deviceToken = _currentToken;
    clearUserInfo();

    // 서버에서 토큰 제거 (실패해도 로그아웃 흐름은 계속)
    if (userId != null) {
      try {
        if (isAdmin) {
          await ApiService().deleteAdminFcmToken(
            userId: userId,
            fcmToken: deviceToken,
          );
        } else {
          await ApiService().deleteFcmToken(
            memberId: userId,
            fcmToken: deviceToken,
          );
        }
        log('[FCM] 서버 토큰 삭제 완료 (userId: $userId, admin: $isAdmin)');
      } catch (e) {
        log('[FCM] 서버 토큰 삭제 실패: $e');
      }
    }

    // 기기 토큰 무효화 — 다음 로그인 시 새 토큰 발급
    try {
      await _firebaseMessaging.deleteToken();
      _currentToken = null;
      log('[FCM] 기기 FCM 토큰 삭제 완료');
    } catch (e) {
      log('[FCM] 기기 FCM 토큰 삭제 실패: $e');
    }
  }
}

/// 백그라운드 메시지 핸들러 (최상위 함수로 정의)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  log('[FCM] 백그라운드 메시지 수신: ${message.notification?.title}');
  // 백그라운드에서 필요한 처리 로직
}