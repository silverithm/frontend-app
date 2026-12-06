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
import 'attendance_card_variant.dart';
import 'home_check_flow.dart';
import 'home_check_sheets.dart';

/// 홈의 출퇴근 칸 — 오늘 상태 한 줄 + 큰 단추(QR 찍고 출근/퇴근하기).
///
/// 송영 담당(`ways.home`)이면 어르신 댁에서 찍는 단추가 더 붙는다(시안 A1·A2·A3).
/// 관리자도 같은 칸을 맨 위에 본다(시안 B1·B2·B3).
class AttendanceHomeCard extends StatelessWidget {
  const AttendanceHomeCard({
    super.key,
    this.scannerScreenBuilder,
    this.isAdmin = false,
    this.homeVariant,
    this.adminVariant,
  });

  /// 시험용 — 스캐너 화면을 갈아 끼운다
  final WidgetBuilder? scannerScreenBuilder;

  /// 관리자 계정의 홈인지
  final bool isAdmin;

  /// 시안을 정해 그릴 때(시험·캡처) — 비우면 [homeCardVariant]·[adminCardVariant]
  final HomeCardVariant? homeVariant;
  final AdminCardVariant? adminVariant;

  Future<void> _scan(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: scannerScreenBuilder ?? (_) => const AttendanceScanScreen(),
      ),
    );
  }

  Future<void> _home(BuildContext context) => HomeCheckFlow.run(context);

  /// A3·B3 — 방식을 고른 뒤 찍는다
  Future<void> _pick(BuildContext context, AttendanceDay? today) async {
    final way = await AttendanceWayPickerSheet.show(
      context,
      actionLabel: _pickLabel(today),
    );
    if (!context.mounted) return;
    if (way == 'qr') {
      await _scan(context);
    } else if (way == 'home') {
      await _home(context);
    }
  }

  static String _pickLabel(AttendanceDay? today) {
    switch (todayStateOf(today)) {
      case TodayAttendanceState.before:
        return '출근할까요';
      case TodayAttendanceState.working:
        return '퇴근할까요';
      case TodayAttendanceState.done:
        return '퇴근을 다시 찍을까요';
    }
  }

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

  /// A1 — 두 단추 나란히, 같은 무게
  Widget _a1(BuildContext context, bool done) {
    return Row(
      children: [
        Expanded(
          child: SeedButton(
            key: const ValueKey('attendance-action'),
            label: 'QR 찍기',
            variant: _v(done),
            size: SeedButtonSize.large,
            prefixIcon: Icons.qr_code_scanner_rounded,
            onPressed: () => _scan(context),
          ),
        ),
        const SizedBox(width: AppSpacing.space2),
        Expanded(
          child: SeedButton(
            key: const ValueKey('attendance-action-home'),
            label: '어르신 댁에서',
            variant: _v(done),
            size: SeedButtonSize.large,
            prefixIcon: Icons.location_on_outlined,
            onPressed: () => _home(context),
          ),
        ),
      ],
    );
  }

  /// A2 — 어르신 댁 먼저(큰 단추) + 아래 글자 단추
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

  /// A3 — 한 단추 → 시트에서 고르기
  Widget _a3(BuildContext context, AttendanceDay? today, bool done) {
    final label = switch (todayStateOf(today)) {
      TodayAttendanceState.before => '출근하기',
      TodayAttendanceState.working => '퇴근하기',
      TodayAttendanceState.done => '퇴근 다시 찍기',
    };
    return SeedButton(
      key: const ValueKey('attendance-action'),
      label: label,
      variant: _v(done),
      size: SeedButtonSize.large,
      prefixIcon: Icons.how_to_reg_outlined,
      onPressed: () => _pick(context, today),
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
    final aVariant = homeVariant ?? homeCardVariant;
    final bVariant = adminVariant ?? adminCardVariant;

    if (isAdmin && bVariant == AdminCardVariant.b3) {
      return _AdminStrip(
        status: failed
            ? '불러오지 못했어요'
            : (todayStateOf(today) == TodayAttendanceState.before
                  ? '아직 안 찍었어요'
                  : status),
        done: done,
        working: working,
        actionLabel: canHome ? '찍기' : 'QR 찍기',
        onAction: () => canHome ? _pick(context, today) : _scan(context),
        onTapBody: () => _openRecords(context),
      );
    }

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
                    Text(
                      '출퇴근',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppSemanticColors.textSecondary,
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
            switch (aVariant) {
              HomeCardVariant.a1 => _a1(context, done),
              HomeCardVariant.a2 => _a2(context, loaded ? today : null, done),
              HomeCardVariant.a3 => _a3(context, loaded ? today : null, done),
            },
          if (isAdmin && bVariant == AdminCardVariant.b2)
            _StaffLine(counts: counts, onTap: () => _openStaffToday(context)),
        ],
      ),
    );
  }
}

/// B2 — 카드 아래 한 줄 "직원 출근 12 · 아직 3명 >"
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

/// B3 — 얇은 한 줄 띠 "출퇴근 · 아직 안 찍었어요 [QR 찍기]"
class _AdminStrip extends StatelessWidget {
  const _AdminStrip({
    required this.status,
    required this.done,
    required this.working,
    required this.actionLabel,
    required this.onAction,
    required this.onTapBody,
  });

  final String status;
  final bool done;
  final bool working;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback onTapBody;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space4,
        vertical: AppSpacing.space2,
      ),
      child: Row(
        children: [
          const Icon(
            Icons.how_to_reg_outlined,
            size: 20,
            color: AppSemanticColors.interactivePrimaryDefault,
            semanticLabel: '출퇴근',
          ),
          const SizedBox(width: AppSpacing.space2),
          Expanded(
            child: Text.rich(
              key: const ValueKey('attendance-status'),
              TextSpan(
                children: [
                  TextSpan(
                    text: '출퇴근 · ',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
                  TextSpan(
                    text: status,
                    style: AppTypography.labelLarge.copyWith(
                      color: (working || done)
                          ? AppSemanticColors.interactivePrimaryDefault
                          : AppSemanticColors.textPrimary,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SeedButton(
            key: const ValueKey('attendance-action'),
            label: actionLabel,
            variant: done
                ? SeedButtonVariant.neutralWeak
                : SeedButtonVariant.brandSolid,
            size: SeedButtonSize.small,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}
