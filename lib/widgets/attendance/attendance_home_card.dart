import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/attendance.dart';
import '../../providers/attendance_provider.dart';
import '../../screens/attendance_scan_screen.dart';
import '../../screens/my_attendance_screen.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/attendance_qr.dart';
import '../common/app_card.dart';
import '../seed/seed_button.dart';

/// 직원 홈의 출퇴근 칸 — 오늘 상태 한 줄 + 큰 단추 하나(QR 찍고 출근/퇴근하기).
class AttendanceHomeCard extends StatelessWidget {
  const AttendanceHomeCard({super.key, this.scannerScreenBuilder});

  /// 시험용 — 스캐너 화면을 갈아 끼운다
  final WidgetBuilder? scannerScreenBuilder;

  Future<void> _scan(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: scannerScreenBuilder ?? (_) => const AttendanceScanScreen(),
      ),
    );
  }

  void _openRecords(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const MyAttendanceScreen()));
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
                '출근 ${today!.checkInTime} · 오늘 기록을 마쳤어요',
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
                '퇴근할 때 한 번 더 찍어 주세요',
                style: AppTypography.bodySmall.copyWith(
                  color: AppSemanticColors.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.space3),
          SeedButton(
            key: const ValueKey('attendance-action'),
            label: todayActionLabel(loaded ? today : null),
            // 퇴근을 마쳤으면 옅게 — 하루가 끝났는데 진한 '퇴근하기'가 또 찍으라는 것처럼 보였다
            variant: done
                ? SeedButtonVariant.neutralWeak
                : SeedButtonVariant.brandSolid,
            size: SeedButtonSize.large,
            prefixIcon: Icons.qr_code_scanner_rounded,
            onPressed: () => _scan(context),
          ),
        ],
      ),
    );
  }
}
