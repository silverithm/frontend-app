import 'dart:async';

import 'package:flutter/material.dart';

import '../models/schedule.dart';
import '../models/schedule_colors.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/schedule_search.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_empty_state.dart';
import '../widgets/common/app_search_bar.dart';
import '../widgets/common/app_skeleton.dart';

/// 일정 검색 — 월간일정 머리의 돋보기(2026-11-28 '찾기 불편' 2차).
///
/// 달력은 한 달씩만 보여서 지난 일정을 찾으려면 달을 하나씩 넘겨야 했다. 서버는 이미 제목·내용
/// 검색을 받는다. 오늘 기준 2년 전 ~ 1년 뒤를 찾아 달별로 묶고, 하나를 누르면 그 일정을 돌려준다
/// (달력이 그 날짜로 가서 일정을 강조한다). 웹 월간일정 검색과 같은 범위·같은 묶음.
class ScheduleSearchScreen extends StatefulWidget {
  const ScheduleSearchScreen({super.key, required this.companyId, this.api});

  final String companyId;

  /// 테스트용 — 없으면 ApiService()
  final ApiService? api;

  @override
  State<ScheduleSearchScreen> createState() => _ScheduleSearchScreenState();
}

enum _Status { idle, loading, done, error }

class _ScheduleSearchScreenState extends State<ScheduleSearchScreen> {
  static const _debounce = Duration(milliseconds: 300);

  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _timer;

  /// 늦게 온 응답이 새 검색 결과를 덮지 않게
  int _requestId = 0;
  _Status _status = _Status.idle;
  List<Schedule> _results = [];

  @override
  void initState() {
    super.initState();
    // 돋보기를 눌러 들어왔으니 바로 쓸 수 있게
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _timer?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      _requestId++;
      setState(() {
        _status = _Status.idle;
        _results = [];
      });
      return;
    }
    setState(() => _status = _Status.loading);
    _timer = Timer(_debounce, () => _search(query));
  }

  Future<void> _search(String query) async {
    final requestId = ++_requestId;
    final range = scheduleSearchRange(DateTime.now());
    try {
      final response = await (widget.api ?? ApiService()).getSchedules(
        companyId: widget.companyId,
        startDate: range.startDate,
        endDate: range.endDate,
        searchQuery: query,
      );
      if (!mounted || requestId != _requestId) return;
      final raw = response['schedules'];
      setState(() {
        _results = [
          if (raw is List)
            for (final json in raw)
              if (json is Map)
                Schedule.fromJson(Map<String, dynamic>.from(json)),
        ];
        _status = _Status.done;
      });
    } catch (e) {
      if (!mounted || requestId != _requestId) return;
      debugPrint('[ScheduleSearch] 검색 실패: $e');
      setState(() => _status = _Status.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: AppBar(title: const Text('일정 검색')),
      body: Column(
        children: [
          AppSearchBar(
            controller: _controller,
            focusNode: _focusNode,
            label: '일정 검색',
            placeholder: '일정 제목·내용으로 찾기',
            onChanged: _onChanged,
            onClear: () {
              _controller.clear();
              _onChanged('');
            },
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_status) {
      case _Status.idle:
        return const AppEmptyState(
          icon: Icons.search_rounded,
          title: '지난 일정도 찾을 수 있어요',
          description: '2년 전부터 1년 뒤까지 제목·내용으로 찾습니다',
          topSpacing: AppSpacing.space10,
        );
      case _Status.loading:
        return AppSkeleton(
          child: Column(
            children: [
              for (var i = 0; i < 4; i++)
                const AppSkeletonListTile(
                  padding: EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenGutter,
                    vertical: AppSpacing.space3,
                  ),
                ),
            ],
          ),
        );
      case _Status.error:
        return AppEmptyState(
          icon: Icons.error_outline,
          title: '일정을 찾지 못했어요',
          description: '잠시 뒤 다시 시도해 주세요',
          actionLabel: '다시 시도',
          onAction: () => _onChanged(_controller.text),
          topSpacing: AppSpacing.space10,
        );
      case _Status.done:
        if (_results.isEmpty) {
          return const AppEmptyState(
            icon: Icons.search_off_rounded,
            title: '찾는 일정이 없어요',
            description: '다른 낱말로 찾아보세요',
            topSpacing: AppSpacing.space10,
          );
        }
        return _buildResults(groupSchedulesByMonth(_results));
    }
  }

  Widget _buildResults(List<ScheduleMonthGroup> groups) {
    // 달 머리글을 끼운 한 줄 목록 — 회의록 목록과 같은 모양
    final rows = <Object>[];
    for (final g in groups) {
      rows.add(g);
      rows.addAll(g.items);
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenGutter,
        AppSpacing.space1,
        AppSpacing.screenGutter,
        AppSpacing.space8,
      ),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];
        if (row is ScheduleMonthGroup) {
          return Padding(
            padding: EdgeInsets.only(
              top: index == 0 ? AppSpacing.space2 : AppSpacing.space4,
              bottom: AppSpacing.space2,
            ),
            child: Semantics(
              header: true,
              child: Text(
                '${row.label} · ${row.items.length}건',
                style: AppTypography.labelLarge.copyWith(
                  color: AppSemanticColors.textSecondary,
                ),
              ),
            ),
          );
        }
        final schedule = row as Schedule;
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.cardGap),
          child: _ResultCard(
            schedule: schedule,
            onTap: () => Navigator.of(context).pop(schedule),
          ),
        );
      },
    );
  }
}

/// 결과 한 장 — 날짜 칸 · 색 점 · 제목 · 시간·구분·장소
class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.schedule, required this.onTap});
  final Schedule schedule;
  final VoidCallback onTap;

  static const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

  @override
  Widget build(BuildContext context) {
    final d = schedule.startDate;
    final meta = [
      schedule.timeText,
      schedule.categoryText,
      if ((schedule.location ?? '').trim().isNotEmpty) schedule.location!.trim(),
    ].join(' · ');
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                Text(
                  '${d.day}',
                  style: AppTypography.heading5.copyWith(
                    color: AppSemanticColors.textPrimary,
                  ),
                ),
                Text(
                  '${d.month}월 ${_weekdays[d.weekday - 1]}',
                  style: AppTypography.caption.copyWith(
                    color: AppSemanticColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.space3),
          Container(
            width: 4,
            height: 36,
            decoration: BoxDecoration(
              color: scheduleDisplayColor(schedule),
              borderRadius: BorderRadius.circular(AppBorderRadius.full),
            ),
          ),
          const SizedBox(width: AppSpacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  schedule.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyLarge.copyWith(
                    color: AppSemanticColors.textPrimary,
                    fontWeight: AppTypography.fontWeightSemibold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppSemanticColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppSemanticColors.textTertiary,
          ),
        ],
      ),
    );
  }
}
