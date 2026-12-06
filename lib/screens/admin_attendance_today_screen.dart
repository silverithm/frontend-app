import 'package:flutter/material.dart';

import '../models/attendance.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/attendance_qr.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_empty_state.dart';
import '../widgets/common/app_tag.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';

/// 관리자 "오늘 출퇴근" — 읽기 전용. 수정·월간 표는 웹에서 한다.
class AdminAttendanceTodayScreen extends StatefulWidget {
  const AdminAttendanceTodayScreen({super.key, this.apiService, this.today});

  final ApiService? apiService;

  /// 시험용 — "오늘"을 고정한다
  final DateTime? today;

  @override
  State<AdminAttendanceTodayScreen> createState() =>
      _AdminAttendanceTodayScreenState();
}

class _AdminAttendanceTodayScreenState
    extends State<AdminAttendanceTodayScreen> {
  late final ApiService _api = widget.apiService ?? ApiService();
  AttendanceDaily? _data;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _dateKey {
    final d = widget.today ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final res = await _api.getAttendanceDaily(_dateKey);
      if (!mounted) return;
      setState(() {
        _data = AttendanceDaily.fromJson(res);
        _loading = false;
      });
    } catch (e) {
      debugPrint('[Attendance] 오늘 현황 불러오기 실패: $e');
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: const CareVAppBar(title: '오늘 출퇴근'),
      body: _loading && data == null
          ? const Center(child: CircularProgressIndicator())
          : _failed && data == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '현황을 불러오지 못했어요',
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppSemanticColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space3),
                  SeedButton(
                    label: '다시 불러오기',
                    variant: SeedButtonVariant.neutralWeak,
                    onPressed: _load,
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: _Body(data: data!),
            ),
    );
  }
}

/// 사람 줄에 붙일 한 줄 상태
String attendanceRowStatus(AttendanceRow r) {
  if (r.vacation != null && !r.hasCheckedIn) return r.vacation!;
  if (r.hasCheckedOut) return '퇴근';
  if (r.hasCheckedIn) return '근무 중';
  return '출근 전';
}

class _Body extends StatelessWidget {
  const _Body({required this.data});

  final AttendanceDaily data;

  @override
  Widget build(BuildContext context) {
    final c = data.counts;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.space4),
      children: [
        Row(
          children: [
            _CountChip(label: '출근', value: c.checkedIn, strong: true),
            const SizedBox(width: AppSpacing.space2),
            _CountChip(label: '퇴근', value: c.checkedOut),
            const SizedBox(width: AppSpacing.space2),
            _CountChip(label: '아직', value: c.notYet),
            const SizedBox(width: AppSpacing.space2),
            _CountChip(label: '휴무', value: c.onVacation),
          ],
        ),
        const SizedBox(height: AppSpacing.space4),
        if (data.rows.isEmpty)
          const AppEmptyState(icon: Icons.groups_outlined, title: '표시할 직원이 없어요')
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.space1),
            child: Column(
              children: [for (final r in data.rows) _PersonRow(row: r)],
            ),
          ),
        if (data.rejected.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.space5),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.space2),
            child: Text(
              '오늘 인정되지 않은 시도',
              style: AppTypography.labelLarge.copyWith(
                color: AppSemanticColors.textSecondary,
              ),
            ),
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.space1),
            child: Column(
              children: [for (final r in data.rejected) _RejectedRow(scan: r)],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.space4),
        Text(
          '시간 고치기와 월간 표는 웹 관리자 화면에서 할 수 있어요.',
          style: AppTypography.bodySmall.copyWith(
            color: AppSemanticColors.textTertiary,
          ),
        ),
      ],
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final int value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        label: '$label $value명',
        excludeSemantics: true,
        child: AppCard(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.space3,
            horizontal: AppSpacing.space2,
          ),
          child: Column(
            children: [
              Text(
                '$value',
                style: AppTypography.heading4.copyWith(
                  color: strong
                      ? AppSemanticColors.interactivePrimaryDefault
                      : AppSemanticColors.textPrimary,
                ),
              ),
              Text(
                label,
                style: AppTypography.bodySmall.copyWith(
                  color: AppSemanticColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.row});

  final AttendanceRow row;

  @override
  Widget build(BuildContext context) {
    final sub = [
      if (row.team != null) row.team!,
      if (row.position != null) row.position!,
    ].join(' · ');
    final times = row.hasCheckedIn
        ? '${row.checkInTime} → ${row.checkOutTime ?? '--:--'}'
        : '';
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4,
          vertical: AppSpacing.space2,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          row.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyLarge.copyWith(
                            color: AppSemanticColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (row.admin) ...[
                        const SizedBox(width: AppSpacing.space1_5),
                        const AppTag(label: '관리자'),
                      ],
                    ],
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppSemanticColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  attendanceRowStatus(row),
                  style: AppTypography.labelLarge.copyWith(
                    color: row.hasCheckedIn
                        ? AppSemanticColors.interactivePrimaryDefault
                        : AppSemanticColors.textTertiary,
                  ),
                ),
                if (times.isNotEmpty)
                  Text(
                    times,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
                if (row.homePlaceLine != null)
                  Text(
                    row.homePlaceLine!,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "어르신 댁 · 김순자 댁에서 320m" — 이름은 서버의 elderName으로 만든다
String _homeRejectReason(RejectedScan scan) {
  final label = homePlaceLabel('HOME', scan.place, scan.elderName)!;
  final d = scan.distanceM == null ? '' : ' ${distanceLabel(scan.distanceM!)}';
  final isNamed = label != '어르신 댁';
  return isNamed ? '$label 댁에서$d' : '어르신 댁 · 댁에서$d';
}

class _RejectedRow extends StatelessWidget {
  const _RejectedRow({required this.scan});

  final RejectedScan scan;

  @override
  Widget build(BuildContext context) {
    final reason = switch (scan.code) {
      QrCheckCode.outOfRange when scan.isHome => _homeRejectReason(scan),
      QrCheckCode.outOfRange =>
        scan.distanceM == null
            ? '센터 밖'
            : '센터 밖 ${distanceLabel(scan.distanceM!)}',
      QrCheckCode.lowAccuracy => '위치 부정확',
      QrCheckCode.badQr => '잘못된 QR',
      QrCheckCode.siteNotSet => '센터 위치 없음',
      _ => '인정 안 됨',
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4,
          vertical: AppSpacing.space2,
        ),
        child: Row(
          children: [
            Expanded(
              flex: 1,
              child: Text(
                scan.memberName,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppSemanticColors.textPrimary,
                ),
              ),
            ),
            Flexible(
              flex: 2,
              child: Text(
                '${clockLabel(scan.time)} · $reason',
                textAlign: TextAlign.end,
                style: AppTypography.bodySmall.copyWith(
                  color: AppSemanticColors.statusErrorText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
