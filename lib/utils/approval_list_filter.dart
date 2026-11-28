import '../models/approval.dart';

/// 결재 관리(앱) 기간 — 2026-11-28 '찾기 불편' 2차.
///
/// 앱은 결재함을 날짜 없이 불러 서버 기본값(최근 1개월)만 받았다. 그래서 한 달이 지난 문서는
/// 앱 어디에서도 찾을 수 없었다. 기간은 모두 '오늘까지 최근 N'이라 넓힐수록 앞 기간을 포함한다 —
/// 같은 목록으로 세는 '내 차례' 배지(홈·하단 탭)가 기간을 넓혀도 줄어들지 않는다.
enum ApprovalPeriod {
  month1('최근 1개월', 1),
  month3('최근 3개월', 3),
  month6('최근 6개월', 6),
  year1('최근 1년', 12);

  const ApprovalPeriod(this.label, this.months);

  final String label;
  final int months;

  /// 서버에 보낼 시작일(yyyy-MM-dd). 1개월은 서버 기본값과 같아 보내지 않는다(null).
  /// 서버 기본값과 같은 규칙(LocalDate.minusMonths): 오늘에서 N달 앞 같은 날, 그 달에 그날이 없으면 말일.
  String? startDateParam(DateTime now) {
    if (this == ApprovalPeriod.month1) return null;
    final start = _monthsBefore(now, months);
    return _ymd(start);
  }

  /// 끝은 늘 오늘
  String? endDateParam(DateTime now) =>
      this == ApprovalPeriod.month1 ? null : _ymd(now);
}

DateTime _monthsBefore(DateTime now, int months) {
  final target = DateTime(
    now.year,
    now.month - months,
    1,
  ); // 해 넘김은 DateTime이 맞춘다
  final lastDay = DateTime(target.year, target.month + 1, 0).day;
  return DateTime(
    target.year,
    target.month,
    now.day > lastDay ? lastDay : now.day,
  );
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 양식 거르기 선택지 하나 — 지금 받은 결재함에 실제로 있는 양식만(문서 많은 순).
class ApprovalTemplateOption {
  const ApprovalTemplateOption(this.templateId, this.name, this.count);
  final int templateId;
  final String name;
  final int count;
}

/// 받은 결재함에서 양식 목록을 뽑는다. 이름이 없는 문서(옛 응답)는 빼고, 문서 수가 많은 순, 같으면 이름순.
List<ApprovalTemplateOption> approvalTemplateOptions(
  List<ApprovalRequest> requests,
) {
  final names = <int, String>{};
  final counts = <int, int>{};
  for (final r in requests) {
    final name = r.templateName;
    if (name == null || name.isEmpty) continue;
    names[r.templateId] = name;
    counts[r.templateId] = (counts[r.templateId] ?? 0) + 1;
  }
  final options = [
    for (final id in names.keys)
      ApprovalTemplateOption(id, names[id]!, counts[id]!),
  ];
  options.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0 ? byCount : a.name.compareTo(b.name);
  });
  return options;
}

/// 칩에 넣을 짧은 이름 — 칩은 한 줄이라 긴 양식 이름이 넘치면 줄이 깨진다(글자 단위로 자른다)
String shortTemplateLabel(String name, {int max = 10}) {
  final runes = name.runes.toList();
  if (runes.length <= max) return name;
  return '${String.fromCharCodes(runes.take(max))}…';
}
