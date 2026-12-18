import 'package:flutter/material.dart';

import '../../services/attendance_location.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/attendance_qr.dart';
import '../common/app_sheet_frame.dart';
import '../seed/seed_button.dart';

/// 결과 시트를 닫은 단추 — 주 단추 · 보조(어르신 댁 등록) · 지도 · 다시 출근하기 · 닫기
enum AttendanceSheetChoice { primary, extra, map, again, dismiss }

/// 결과 시트 — [AttendanceResultView] 하나를 그대로 그린다.
/// 돌려주는 값: true = 주 단추(확인·퇴근으로 기록·다시 찍기), false/null = 닫기.
class AttendanceResultSheet extends StatelessWidget {
  const AttendanceResultSheet({super.key, required this.view});

  final AttendanceResultView view;

  static Future<bool?> show(
    BuildContext context,
    AttendanceResultView view,
  ) async {
    final r = await showAppSheet<AttendanceSheetChoice>(
      context,
      builder: (_) => AttendanceResultSheet(view: view),
    );
    return r == null ? null : r == AttendanceSheetChoice.primary;
  }

  /// 보조 단추(extraLabel)가 있는 시트 — 어느 단추로 닫혔는지 그대로 돌려준다(바깥을 눌러 닫으면 null).
  static Future<AttendanceSheetChoice?> showChoice(
    BuildContext context,
    AttendanceResultView view,
  ) {
    return showAppSheet<AttendanceSheetChoice>(
      context,
      builder: (_) => AttendanceResultSheet(view: view),
    );
  }

  ({Color bg, Color fg, IconData icon, String label}) get _look {
    switch (view.tone) {
      case AttendanceTone.success:
        return (
          bg: AppSemanticColors.statusSuccessBackground,
          fg: AppSemanticColors.statusSuccessIcon,
          icon: Icons.check_circle_rounded,
          label: '완료',
        );
      case AttendanceTone.warning:
        return (
          bg: AppSemanticColors.statusWarningBackground,
          fg: AppSemanticColors.statusWarningIcon,
          icon: Icons.info_rounded,
          label: '주의',
        );
      case AttendanceTone.error:
        return (
          bg: AppSemanticColors.statusErrorBackground,
          fg: AppSemanticColors.statusErrorIcon,
          icon: Icons.location_off_rounded,
          label: '실패',
        );
      case AttendanceTone.neutral:
        return (
          bg: AppSemanticColors.surfaceSelected,
          fg: AppSemanticColors.interactivePrimaryDefault,
          icon: Icons.help_outline_rounded,
          label: '확인',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = _look;
    final needsCancel =
        view.askCheckOut || view.canRetry || view.cancelLabel != null;
    return AppSheetFrame(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: look.bg, shape: BoxShape.circle),
            child: Icon(
              look.icon,
              size: 28,
              color: look.fg,
              semanticLabel: look.label,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.space3_5),
        Semantics(
          header: true,
          child: Text(
            view.title,
            style: AppTypography.heading5.copyWith(
              color: AppSemanticColors.textPrimary,
            ),
          ),
        ),
        if (view.detail != null && view.detail!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.space2),
          Text(
            view.detail!,
            style: AppTypography.heading4.copyWith(
              color: look.fg,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.space1_5),
        Text(
          view.message,
          style: AppTypography.bodyMedium.copyWith(
            color: AppSemanticColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.space6),
        AppSheetActions(
          cancel: needsCancel
              ? SeedButton(
                  label: view.cancelLabel ?? (view.askCheckOut ? '아니요' : '닫기'),
                  variant: SeedButtonVariant.neutralWeak,
                  size: SeedButtonSize.large,
                  onPressed: () =>
                      Navigator.of(context).pop(AttendanceSheetChoice.dismiss),
                )
              : null,
          confirm: SeedButton(
            label: view.primaryLabel,
            size: SeedButtonSize.large,
            onPressed: () =>
                Navigator.of(context).pop(AttendanceSheetChoice.primary),
          ),
        ),
        if (view.againLabel != null) ...[
          const SizedBox(height: AppSpacing.space2),
          SeedButton(
            key: const ValueKey('attendance-sheet-again'),
            label: view.againLabel!,
            variant: SeedButtonVariant.brandGhost,
            size: SeedButtonSize.large,
            prefixIcon: Icons.login_rounded,
            onPressed: () =>
                Navigator.of(context).pop(AttendanceSheetChoice.again),
          ),
        ],
        if (view.extraLabel != null) ...[
          const SizedBox(height: AppSpacing.space2),
          SeedButton(
            key: const ValueKey('attendance-sheet-extra'),
            label: view.extraLabel!,
            variant: SeedButtonVariant.brandGhost,
            size: SeedButtonSize.large,
            prefixIcon: Icons.add_location_alt_outlined,
            onPressed: () =>
                Navigator.of(context).pop(AttendanceSheetChoice.extra),
          ),
        ],
        if (view.mapLabel != null) ...[
          const SizedBox(height: AppSpacing.space2),
          SeedButton(
            key: const ValueKey('attendance-sheet-map'),
            label: view.mapLabel!,
            variant: SeedButtonVariant.brandGhost,
            size: SeedButtonSize.large,
            prefixIcon: Icons.map_outlined,
            onPressed: () =>
                Navigator.of(context).pop(AttendanceSheetChoice.map),
          ),
        ],
      ],
    );
  }
}

/// 카메라·위치를 쓸 수 없을 때의 안내 문구
class AttendancePermissionCopy {
  const AttendancePermissionCopy({
    required this.title,
    required this.message,
    required this.icon,
    required this.showSettings,
  });

  final String title;
  final String message;
  final IconData icon;

  /// "설정 열기"를 보일지 — 이번만 거절했으면 다시 시도로 충분하다
  final bool showSettings;

  static const camera = AttendancePermissionCopy(
    title: '카메라를 쓸 수 없어요',
    message: 'QR을 찍으려면 카메라 권한이 필요해요. 설정에서 카메라를 허용해 주세요.',
    icon: Icons.no_photography_outlined,
    showSettings: true,
  );

  static AttendancePermissionCopy forLocation(LocationFailure failure) {
    switch (failure) {
      case LocationFailure.denied:
        return const AttendancePermissionCopy(
          title: '위치 권한이 필요해요',
          message: '어디서 출퇴근했는지 확인하려고 현재 위치를 써요. 출퇴근하는 순간에만 확인해요.',
          icon: Icons.location_disabled_rounded,
          showSettings: false,
        );
      case LocationFailure.deniedForever:
        return const AttendancePermissionCopy(
          title: '위치 권한이 꺼져 있어요',
          message:
              '출퇴근하려면 위치 권한이 필요해요. 설정에서 케어브이의 위치를 "앱 사용 중 허용"으로 바꿔 주세요.',
          icon: Icons.location_disabled_rounded,
          showSettings: true,
        );
      case LocationFailure.serviceOff:
        return const AttendancePermissionCopy(
          title: '기기 위치가 꺼져 있어요',
          message: '휴대폰의 위치(GPS)를 켠 뒤 다시 해 주세요.',
          icon: Icons.location_off_rounded,
          showSettings: true,
        );
      case LocationFailure.unavailable:
        return const AttendancePermissionCopy(
          title: '위치를 확인하지 못했어요',
          message: '위치 신호가 약해요. 건물 밖이나 창가에서 잠시 뒤 다시 해 주세요.',
          icon: Icons.location_searching_rounded,
          showSettings: false,
        );
    }
  }
}

/// 권한 안내 — 전체 화면(카메라)과 시트(위치) 둘 다에서 쓰는 알맹이.
class AttendancePermissionBody extends StatelessWidget {
  const AttendancePermissionBody({
    super.key,
    required this.copy,
    required this.onOpenSettings,
    required this.onRetry,
    this.onDark = false,
  });

  final AttendancePermissionCopy copy;
  final VoidCallback onOpenSettings;
  final VoidCallback onRetry;

  /// 검은 카메라 바탕 위인지(글자색)
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final titleColor = onDark
        ? AppSemanticColors.textInverse
        : AppSemanticColors.textPrimary;
    final bodyColor = onDark
        ? AppSemanticColors.textInverse.withValues(alpha: 0.8)
        : AppSemanticColors.textSecondary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(copy.icon, size: 40, color: titleColor, semanticLabel: '권한 안내'),
        const SizedBox(height: AppSpacing.space3),
        Text(
          copy.title,
          textAlign: TextAlign.center,
          style: AppTypography.heading5.copyWith(color: titleColor),
        ),
        const SizedBox(height: AppSpacing.space1_5),
        Text(
          copy.message,
          textAlign: TextAlign.center,
          style: AppTypography.bodyMedium.copyWith(color: bodyColor),
        ),
        const SizedBox(height: AppSpacing.space6),
        if (copy.showSettings) ...[
          SeedButton(
            label: '설정 열기',
            size: SeedButtonSize.large,
            onPressed: onOpenSettings,
          ),
          const SizedBox(height: AppSpacing.space2),
        ],
        SeedButton(
          label: '다시 시도',
          size: SeedButtonSize.large,
          variant: copy.showSettings
              ? SeedButtonVariant.neutralWeak
              : SeedButtonVariant.brandSolid,
          onPressed: onRetry,
        ),
      ],
    );
  }
}

/// 위치 권한·꺼짐 안내 시트. 돌려주는 값: true = 다시 시도, 그 밖 = 닫기.
class LocationPermissionSheet extends StatelessWidget {
  const LocationPermissionSheet({
    super.key,
    required this.failure,
    required this.onOpenSettings,
  });

  final LocationFailure failure;
  final VoidCallback onOpenSettings;

  static Future<bool?> show(
    BuildContext context, {
    required LocationFailure failure,
    required VoidCallback onOpenSettings,
  }) {
    return showAppSheet<bool>(
      context,
      builder: (_) => LocationPermissionSheet(
        failure: failure,
        onOpenSettings: onOpenSettings,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppSheetFrame(
      children: [
        AttendancePermissionBody(
          copy: AttendancePermissionCopy.forLocation(failure),
          onOpenSettings: onOpenSettings,
          onRetry: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}
