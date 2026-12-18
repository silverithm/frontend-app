import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/attendance.dart';
import '../../providers/attendance_provider.dart';
import '../../screens/attendance_map_screen.dart';
import '../../services/attendance_location.dart';
import '../../utils/attendance_map.dart';
import '../../utils/attendance_home.dart';
import '../../utils/attendance_qr.dart';
import 'attendance_result_sheet.dart';
import 'home_check_sheets.dart';

/// 어르신 댁 출퇴근 한 번의 흐름 — 위치 확인 중 → 결과 시트(→ 퇴근 확인·다시 시도·댁 등록).
class HomeCheckFlow {
  const HomeCheckFlow._();

  /// [onScan]은 '센터 안이에요' 결과에서 [QR 찍기]를 눌렀을 때 QR 스캔 화면을 여는 일.
  static Future<void> run(BuildContext context, {VoidCallback? onScan}) async {
    final provider = context.read<AttendanceProvider>();
    var mode = QrCheckMode.auto;
    // 퇴근 확인·다시 시도·등록 뒤 다시 찍기가 이어질 수 있어 반복문으로 푼다
    while (true) {
      if (!context.mounted) return;
      final outcome = await _check(context, provider, mode);
      if (!context.mounted) return;
      final next = await _show(context, provider, outcome, onScan);
      if (next == null) return;
      mode = next;
    }
  }

  /// 위치 확인 중 시트를 띄운 채 서버에 묻고, 끝나면 닫는다.
  static Future<HomeCheckOutcome> _check(
    BuildContext context,
    AttendanceProvider provider,
    QrCheckMode mode,
  ) async {
    final nav = Navigator.of(context, rootNavigator: true);
    HomeCheckingSheet.show(context);
    try {
      return await provider.submitHomeCheck(mode: mode);
    } finally {
      if (nav.mounted) nav.pop();
    }
  }

  /// 결과를 보이고, 이어서 다시 찍어야 하면 그 모드를 돌려준다(끝이면 null).
  static Future<QrCheckMode?> _show(
    BuildContext context,
    AttendanceProvider provider,
    HomeCheckOutcome outcome,
    VoidCallback? onScan,
  ) async {
    switch (outcome) {
      case HomeCheckLocationFailed(:final failure):
        final retry = await LocationPermissionSheet.show(
          context,
          failure: failure,
          onOpenSettings: () => provider.location.openSettings(),
        );
        return retry == true ? QrCheckMode.auto : null;
      case HomeCheckNetworkFailed(:final message):
        final retry = await AttendanceResultSheet.show(
          context,
          AttendanceResultView(
            title: '연결하지 못했어요',
            message: message,
            tone: AttendanceTone.error,
            primaryLabel: '다시 시도',
            canRetry: true,
          ),
        );
        return retry == true ? QrCheckMode.auto : null;
      case HomeCheckResponded(:final result, :final fix):
        final view = homeCheckResultView(result, hasMyPoint: fix != null);
        final choice = await AttendanceResultSheet.showChoice(context, view);
        if (!context.mounted || choice == null) return null;
        if (choice == AttendanceSheetChoice.map) {
          await _openMap(context, result, fix);
          // 지도를 닫으면 같은 결과를 다시 보여 준다(자리를 옮겨 다시 누를 수 있게)
          if (!context.mounted) return null;
          return _show(context, provider, outcome, onScan);
        }
        if (choice == AttendanceSheetChoice.again) return QrCheckMode.checkIn;
        if (choice == AttendanceSheetChoice.extra) {
          final registered = await register(context, provider);
          return registered ? QrCheckMode.auto : null;
        }
        if (choice == AttendanceSheetChoice.primary) {
          if (result.code == HomeCheckCode.atCenter) {
            onScan?.call();
            return null;
          }
          if (view.askCheckOut) return QrCheckMode.checkOut;
          if (view.canRetry) return QrCheckMode.auto;
        }
        return null;
    }
  }

  /// '지도에서 보기' — 내 위치·가장 가까운 댁·반경 원
  static Future<void> _openMap(
    BuildContext context,
    HomeCheckResult result,
    LocationFix? fix,
  ) async {
    final payload = homeCheckMapPayload(
      result: result,
      myLat: fix?.latitude,
      myLng: fix?.longitude,
      accuracyM: fix?.accuracyM,
    );
    if (payload == null) return;
    final d = result.distanceM;
    final near = result.elderName == null
        ? '가장 가까운 어르신 댁'
        : '가장 가까운 ${result.elderName} 어르신 댁';
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => AttendanceMapScreen(
          payload: payload,
          caption: d == null
              ? '$near까지 멀어요.'
              : '$near까지 ${distanceLabel(d)}예요.',
        ),
      ),
    );
  }

  /// 위치 없는 어르신 고르기 → 확인 → 등록. 등록되면 true(곧바로 다시 찍는다).
  static Future<bool> register(
    BuildContext context,
    AttendanceProvider provider,
  ) async {
    final elder = await HomeElderPickerSheet.show(
      context,
      load: provider.loadUnregisteredHomes,
    );
    if (elder == null || !context.mounted) return false;
    final ok = await HomeRegisterConfirmSheet.show(context, elder: elder);
    if (ok != true || !context.mounted) return false;

    final nav = Navigator.of(context, rootNavigator: true);
    HomeCheckingSheet.show(context, registering: true);
    final HomeRegisterOutcome outcome;
    try {
      outcome = await provider.registerHere(elder.elderlyId);
    } finally {
      if (nav.mounted) nav.pop();
    }
    if (!context.mounted) return false;
    switch (outcome) {
      case HomeRegistered():
        return true;
      case HomeRegisterLocationFailed(:final failure):
        await LocationPermissionSheet.show(
          context,
          failure: failure,
          onOpenSettings: () => provider.location.openSettings(),
        );
        return false;
      case HomeRegisterFailed(:final message):
        await AttendanceResultSheet.show(
          context,
          AttendanceResultView(
            title: '등록하지 못했어요',
            message: message,
            tone: AttendanceTone.error,
          ),
        );
        return false;
    }
  }
}
