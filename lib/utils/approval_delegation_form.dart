import '../models/approval_flow.dart';

/// 내가 맡긴 대결인가 — 위임자가 나인지. 관리자는 'admin_3', 직원은 '12' 꼴(chatUserId)로 비교하고,
/// 서버가 번호를 안 주면 이름으로 가린다.
bool delegationIsMine(
  ApprovalDelegation d, {
  required String myKey,
  required String myName,
}) {
  final id = d.fromRefId;
  final type = d.fromType;
  if (id != null && type != null && type.isNotEmpty) {
    final key = type.toUpperCase() == 'ADMIN' ? 'admin_$id' : '$id';
    return key == myKey;
  }
  return d.fromName.isNotEmpty && d.fromName == myName;
}

/// "12월 14일 ~ 12월 20일" (해가 다르면 해도 적는다)
String delegationPeriodText(DateTime? start, DateTime? end) {
  String f(DateTime d, {required bool withYear}) =>
      '${withYear ? '${d.year}년 ' : ''}${d.month}월 ${d.day}일';
  if (start == null || end == null) return '';
  final sameYear = start.year == end.year && start.year == DateTime.now().year;
  return '${f(start, withYear: !sameYear)} ~ ${f(end, withYear: !sameYear)}';
}

/// 대결 지정 입력 검사 — 오류 문구(해요체), 문제 없으면 null
String? validateDelegationInput({
  required bool hasTarget,
  required DateTime? start,
  required DateTime? end,
  required bool templateScope,
  required bool hasTemplate,
}) {
  if (!hasTarget) return '대신 결재할 사람을 골라 주세요';
  if (start == null || end == null) return '기간을 정해 주세요';
  if (end.isBefore(start)) return '끝나는 날이 시작하는 날보다 앞서 있어요';
  if (end.difference(start).inDays > 365) return '기간은 최대 1년까지 정할 수 있어요';
  if (templateScope && !hasTemplate) return '위임할 양식을 골라 주세요';
  return null;
}
