import '../models/schedule.dart';

/// 일정 검색 — 웹 월간일정 검색(ScheduleSearchResults)과 같은 규칙(2026-11-28 '찾기 불편' 2차).
///
/// 서버는 제목·내용으로 찾고(searchQuery), 날짜 범위가 있어야 검색 분기를 탄다.
/// 범위는 오늘 기준 2년 전 ~ 1년 뒤.
class ScheduleSearchRange {
  const ScheduleSearchRange(this.startDate, this.endDate);
  final String startDate;
  final String endDate;
}

ScheduleSearchRange scheduleSearchRange(DateTime now) => ScheduleSearchRange(
  _ymd(DateTime(now.year - 2, now.month, now.day)),
  _ymd(DateTime(now.year + 1, now.month, now.day)),
);

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 달 묶음 하나 — '2026년 11월'
class ScheduleMonthGroup {
  const ScheduleMonthGroup(this.year, this.month, this.items);
  final int year;
  final int month;
  final List<Schedule> items;

  String get label => '$year년 $month월';
}

/// 시작일의 달로 묶는다. 달은 최신부터, 달 안은 날짜·시간 순(종일이 먼저).
List<ScheduleMonthGroup> groupSchedulesByMonth(List<Schedule> schedules) {
  final map = <int, List<Schedule>>{};
  for (final s in schedules) {
    final key = s.startDate.year * 100 + s.startDate.month;
    map.putIfAbsent(key, () => []).add(s);
  }
  final keys = map.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final key in keys)
      ScheduleMonthGroup(
        key ~/ 100,
        key % 100,
        map[key]!..sort((a, b) {
          final byDay = a.startDate.compareTo(b.startDate);
          if (byDay != 0) return byDay;
          // 종일('')이 시간 있는 일정보다 먼저
          final at = a.isAllDay ? '' : (a.startTime ?? '');
          final bt = b.isAllDay ? '' : (b.startTime ?? '');
          return at.compareTo(bt);
        }),
      ),
  ];
}
