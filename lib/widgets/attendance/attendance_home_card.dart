import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/attendance.dart';
import '../../providers/attendance_provider.dart';
import '../../screens/admin_attendance_today_screen.dart';
import '../../screens/attendance_scan_screen.dart';
import '../../screens/my_attendance_screen.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/attendance_home.dart';
import '../../utils/attendance_qr.dart';
import '../common/app_card.dart';
import '../seed/seed_button.dart';
import 'home_check_flow.dart';

/// 홈의 출퇴근 칸 — 오늘 상태 한 줄 + 큰 단추(QR로 출근하기/퇴근하기).
///
/// 어르신 댁 출퇴근이 켜져 있으면(`ways.home`) 어르신 댁에서 찍는 큰 단추 + 글자 단추 "센터에서는 QR로".
/// 관리자도 같은 칸을 맨 위에 보고, 아래에 직원 출근 현황 한 줄이 붙는다.
class AttendanceHomeCard extends StatelessWidget {
  const AttendanceHomeCard({
    super.key,
    this.scannerScreenBuilder,
    this.isAdmin = false,
  });

  /// 시험용 — 스캐너 화면을 갈아 끼운다
  final WidgetBuilder? scannerScreenBuilder;

  /// 관리자 계정의 홈인지
  final bool isAdmin;

  Future<void> _scan(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: scannerScreenBuilder ?? (_) => const AttendanceScanScreen(),
      ),
    );
  }

  Future<void> _home(BuildContext context) =>
      HomeCheckFlow.run(context, onScan: () => _scan(context));

  void _openStaffToday(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AdminAttendanceTodayScreen()),
    );
  }

  void _openRecords(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const MyAttendanceScreen()));
  }

  /// 평소 큰 단추 — QR 찍고 출근/퇴근하기
  Widget _qrButton(BuildContext context, AttendanceDay? today, bool done) {
    return SeedButton(
      key: const ValueKey('attendance-action'),
      label: todayActionLabel(today),
      // 퇴근을 마쳤으면 옅게 — 하루가 끝났는데 진한 '퇴근하기'가 또 찍으라는 것처럼 보였다
      variant: done
          ? SeedButtonVariant.neutralWeak
          : SeedButtonVariant.brandSolid,
      size: SeedButtonSize.large,
      prefixIcon: Icons.qr_code_scanner_rounded,
      onPressed: () => _scan(context),
    );
  }

  SeedButtonVariant _v(bool done) =>
      done ? SeedButtonVariant.neutralWeak : SeedButtonVariant.brandSolid;

  /// 어르신 댁 먼저(큰 단추) + 아래 글자 단추
  Widget _a2(BuildContext context, AttendanceDay? today, bool done) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SeedButton(
          key: const ValueKey('attendance-action-home'),
          label: homeActionLabel(today),
          variant: _v(done),
          size: SeedButtonSize.large,
          prefixIcon: Icons.location_on_outlined,
          onPressed: () => _home(context),
        ),
        const SizedBox(height: AppSpacing.space1),
        SeedButton(
          key: const ValueKey('attendance-action'),
          label: '센터에서는 QR로 찍기',
          variant: SeedButtonVariant.brandGhost,
          size: SeedButtonSize.medium,
          prefixIcon: Icons.qr_code_scanner_rounded,
          onPressed: () => _scan(context),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AttendanceProvider>();
    final today = provider.today;
    final state = provider.todayState;
    final loaded = provider.todayStatus == AttendanceLoadStatus.loaded;
    final failed = provider.todayStatus == AttendanceLoadStatus.error;

    final status = failed ? '불러오지 못했어요' : todayStatusLabel(today);
    final working = state == TodayAttendanceState.working;
    final done = state == TodayAttendanceState.done;
    final canHome = provider.ways.home;

    final placeLine = today?.homePlaceLine;
    final counts = provider.staffCounts;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: AppSemanticColors.surfaceSelected,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.how_to_reg_outlined,
                  size: 22,
                  color: AppSemanticColors.interactivePrimaryDefault,
                  semanticLabel: '출퇴근',
                ),
              ),
              const SizedBox(width: AppSpacing.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 칸 제목은 초록 — 2026-12-18 "제목에 초록색" (상태 글자가 이 칸의 주인공이라 크기는 그대로)
                    Semantics(
                      header: true,
                      child: Text(
                        '출퇴근',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppSemanticColors.sectionTitle,
                          fontWeight: AppTypography.fontWeightSemibold,
                        ),
                      ),
                    ),
                    Text(
                      status,
                      key: const ValueKey('attendance-status'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.heading5.copyWith(
                        color: (working || done)
                            ? AppSemanticColors.interactivePrimaryDefault
                            : AppSemanticColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSpacing.minTouchTarget,
                ),
                child: TextButton(
                  onPressed: () => _openRecords(context),
                  child: Text(
                    '내 기록',
                    style: AppTypography.labelLarge.copyWith(
                      color: AppSemanticColors.textLink,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (done && today?.checkInTime != null) ...[
            const SizedBox(height: AppSpacing.space1),
            Padding(
              padding: const EdgeInsets.only(left: 52),
              child: Text(
                [
                  '출근 ${today!.checkInTime}',
                  if (placeLine != null) placeLine,
                  '오늘 기록을 마쳤어요',
                ].join(' · '),
                style: AppTypography.bodySmall.copyWith(
                  color: AppSemanticColors.textSecondary,
                ),
              ),
            ),
          ],
          if (working && today?.checkInTime != null) ...[
            const SizedBox(height: AppSpacing.space1),
            Padding(
              padding: const EdgeInsets.only(left: 52),
              child: Text(
                [
                  if (placeLine != null) placeLine,
                  '퇴근할 때 한 번 더 찍어 주세요',
                ].join(' · '),
                style: AppTypography.bodySmall.copyWith(
                  color: AppSemanticColors.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.space3),
          if (!canHome)
            _qrButton(context, loaded ? today : null, done)
          else
            _a2(context, loaded ? today : null, done),
          if (isAdmin)
            _StaffLine(counts: counts, onTap: () => _openStaffToday(context)),
        ],
      ),
    );
  }
}

/// 카드 아래 한 줄 "직원 출근 12 · 아직 3명 >"
class _StaffLine extends StatelessWidget {
  const _StaffLine({required this.counts, required this.onTap});

  final AttendanceCounts? counts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = counts;
    final text = c == null
        ? '직원 출퇴근 현황 보기'
        : '직원 출근 ${c.checkedIn} · 아직 ${c.notYet}명';
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1, color: AppSemanticColors.borderDefault),
          InkWell(
            key: const ValueKey('attendance-staff-line'),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTouchTarget,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.groups_outlined,
                    size: 20,
                    color: AppSemanticColors.textSecondary,
                    semanticLabel: '직원',
                  ),
                  const SizedBox(width: AppSpacing.space2),
                  Expanded(
                    child: Text(
                      text,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppSemanticColors.textPrimary,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppSemanticColors.textTertiary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
