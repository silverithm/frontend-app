/// 결재 흐름 묶음(합의·병렬, 대결, 공람, 관련 문서) — 앱이 이해한다고 서버에 알리는 머리글.
/// 이 머리글이 없으면 서버가 새 개념을 옛 모양으로 내려 준다.
const String flowClientHeaderName = 'X-Carev-Flow';
const String flowClientHeaderValue = '1';

/// 숫자(또는 숫자 글자)를 읽는다 — 없거나 이상하면 null
int? flowInt(dynamic v) {
  if (v is num) return v.toInt();
  return v == null ? null : int.tryParse(v.toString());
}

/// 알림 종류 — 서버·웹·앱이 함께 바꾼다(계약서 §3)
const String approvalReminderType = 'approval_reminder';
const String approvalDelegationType = 'approval_delegation';
const String approvalCirculationType = 'approval_circulation';

/// 결재 단계 역할 — 서버 roleLabel
const String stepRoleAgree = 'AGREE';
const String stepRoleFinal = 'FINAL';

/// 화면에 쓰는 이름. ‘전결’은 위임전결(양식별)에만 쓰고, 관리자 강제 승인은 ‘직권 승인’이다.
String stepRoleText(String roleLabel) {
  switch (roleLabel) {
    case stepRoleFinal:
      return '결재';
    case stepRoleAgree:
      return '합의';
    default:
      return '검토';
  }
}

/// 직권 승인으로 건너뛴 단계의 표기
const String skippedByForceText = '직권 승인으로 생략';

/// 관련 문서 한 건. 지금 보는 사람이 열람 권한이 없으면 [accessible]이 false이고 제목이 가려진다.
class ApprovalLink {
  const ApprovalLink({
    required this.id,
    required this.title,
    this.status,
    this.docNumberDisplay,
    this.accessible = true,
  });

  final int id;
  final String title;
  final String? status;
  final String? docNumberDisplay;
  final bool accessible;

  /// 서버 상태값을 화면 글자로 — 모르는 값은 그대로 두지 않고 비운다
  String? get statusText {
    switch (status?.toUpperCase()) {
      case 'APPROVED':
        return '승인됨';
      case 'REJECTED':
        return '반려됨';
      case 'PENDING':
        return '진행중';
      case 'DRAFT':
        return '임시저장';
    }
    return null;
  }

  factory ApprovalLink.fromJson(Map<String, dynamic> json) => ApprovalLink(
    id: flowInt(json['id']) ?? 0,
    title: json['title']?.toString() ?? '',
    status: json['status']?.toString(),
    docNumberDisplay: json['docNumberDisplay']?.toString(),
    accessible: json['accessible'] != false,
  );

  static List<ApprovalLink> listFrom(dynamic raw) => raw is List
      ? [
          for (final e in raw.whereType<Map>())
            ApprovalLink.fromJson(Map<String, dynamic>.from(e)),
        ]
      : const [];
}

/// 대결·위임전결 — scope ALL = 부재 기간 동안 모두(대결), TEMPLATE = 특정 양식(위임전결)
class ApprovalDelegation {
  const ApprovalDelegation({
    required this.id,
    required this.fromName,
    required this.toName,
    required this.startAt,
    required this.endAt,
    required this.scope,
    this.templateId,
    this.templateName,
    this.reason,
    this.status = '',
    this.fromType,
    this.fromRefId,
    this.toType,
    this.toRefId,
  });

  final int id;
  final String fromName;
  final String toName;
  final DateTime? startAt;
  final DateTime? endAt;
  final String scope; // ALL | TEMPLATE
  final int? templateId;
  final String? templateName;
  final String? reason;

  /// 서버가 센 상태 — 예정 | 진행 중 | 끝남 | 철회
  final String status;
  final String? fromType;
  final int? fromRefId;
  final String? toType;
  final int? toRefId;

  /// 서버는 양식 이름을 주지 않아 번호로 찾은 이름을 끼워 넣는다
  ApprovalDelegation withTemplateName(String name) => ApprovalDelegation(
    id: id,
    fromName: fromName,
    toName: toName,
    startAt: startAt,
    endAt: endAt,
    scope: scope,
    templateId: templateId,
    templateName: name,
    reason: reason,
    status: status,
    fromType: fromType,
    fromRefId: fromRefId,
    toType: toType,
    toRefId: toRefId,
  );

  bool get isTemplateScope => scope == 'TEMPLATE';
  bool get isRevoked => status == '철회';
  bool get isActive => status == '진행 중';

  /// 철회할 수 있는가 — 끝났거나 이미 철회된 것은 안 된다
  bool get canRevoke => status == '예정' || status == '진행 중';

  /// "전체 대결" / "OOO 양식 위임전결"
  String get scopeText => isTemplateScope
      ? '${templateName?.isNotEmpty == true ? templateName : '양식'} 위임전결'
      : '모든 결재 대결';

  factory ApprovalDelegation.fromJson(Map<String, dynamic> json) =>
      ApprovalDelegation(
        id: flowInt(json['id']) ?? 0,
        fromName: json['fromName']?.toString() ?? '',
        toName: json['toName']?.toString() ?? '',
        // 서버가 시간대(Z·+09:00)를 붙여 주면 폰의 시간으로 바꿔야 날짜가 하루 어긋나지 않는다
        startAt: DateTime.tryParse(
          json['startAt']?.toString() ?? '',
        )?.toLocal(),
        endAt: DateTime.tryParse(json['endAt']?.toString() ?? '')?.toLocal(),
        scope: json['scope']?.toString() == 'TEMPLATE' ? 'TEMPLATE' : 'ALL',
        templateId: flowInt(json['templateId']),
        templateName: json['templateName']?.toString(),
        reason: json['reason']?.toString(),
        status: json['status']?.toString() ?? '',
        fromType: json['fromType']?.toString(),
        // 서버 키는 fromId·toId (옛 이름 fromRefId도 받는다)
        fromRefId: flowInt(json['fromId'] ?? json['fromRefId']),
        toType: json['toType']?.toString(),
        toRefId: flowInt(json['toId'] ?? json['toRefId']),
      );
}
