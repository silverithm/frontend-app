import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/attendance.dart';
import '../providers/attendance_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/attendance_qr.dart';
import '../widgets/attendance/attendance_result_sheet.dart';
import '../widgets/attendance/qr_scanner_view.dart';

/// QR 출퇴근 스캐너 — 전체 화면 카메라 + 네모 틀 + 안내.
///
/// 읽은 주소가 출퇴근 QR이면 위치를 얻어 서버에 보내고, 결과를 시트로 보여준다.
/// 출근·퇴근이 기록되면 시트를 닫을 때 이 화면도 닫는다(true를 돌려준다).
class AttendanceScanScreen extends StatefulWidget {
  const AttendanceScanScreen({super.key, this.scannerBuilder});

  /// 시험용으로 갈아 끼운다 — 비우면 실제 카메라
  final QrScannerBuilder? scannerBuilder;

  @override
  State<AttendanceScanScreen> createState() => _AttendanceScanScreenState();
}

class _AttendanceScanScreenState extends State<AttendanceScanScreen> {
  bool _busy = false;

  /// 위치·서버 응답을 기다리는 동안만 true — 시트가 떠 있을 땐 돌지 않는다
  bool _checking = false;
  CameraProblem? _problem;
  String? _hint;
  int _cameraKey = 0;

  void _onDetected(String raw) {
    if (_busy || !mounted) return;
    final url = parseAttendQrUrl(raw);
    if (url == null) {
      if (_hint == null) {
        setState(() => _hint = '케어브이 출퇴근 QR이 아니에요. 센터에 붙은 QR을 찍어 주세요.');
      }
      return;
    }
    _handleUrl(url);
  }

  Future<void> _handleUrl(String url) async {
    setState(() {
      _busy = true;
      _checking = true;
      _hint = null;
    });
    final provider = context.read<AttendanceProvider>();
    var outcome = await provider.submitScan(url);
    // 퇴근 확인을 거쳐 한 번 더 보낼 수 있어 반복문으로 푼다
    while (mounted) {
      setState(() => _checking = false);
      final next = await _showOutcome(provider, outcome);
      if (next == null) break;
      if (mounted) setState(() => _checking = true);
      outcome = await provider.submitScan(next, mode: QrCheckMode.checkOut);
    }
    if (mounted) setState(() => _busy = false);
  }

  /// 결과를 시트로 보이고, 퇴근 확인을 받았으면 다시 보낼 QR 주소를 돌려준다(끝이면 null).
  Future<String?> _showOutcome(
    AttendanceProvider provider,
    AttendanceScanOutcome outcome,
  ) async {
    switch (outcome) {
      case AttendanceScanLocationFailed(:final failure):
        // '다시 시도'는 시트만 닫는다 — QR이 아직 화면에 있으니 다시 읽으면 된다
        await LocationPermissionSheet.show(
          context,
          failure: failure,
          onOpenSettings: () => provider.location.openSettings(),
        );
        return null;
      case AttendanceScanNetworkFailed(:final message):
        await AttendanceResultSheet.show(
          context,
          AttendanceResultView(
            title: '연결하지 못했어요',
            message: message,
            tone: AttendanceTone.error,
          ),
        );
        return null;
      case AttendanceScanResponded(:final result, :final qrUrl):
        final view = attendanceResultView(result);
        final primary = await AttendanceResultSheet.show(context, view);
        if (!mounted) return null;
        if (view.askCheckOut) {
          if (primary == true) {
            return qrUrl;
          }
          return null;
        }
        final recorded =
            result.code == QrCheckCode.checkIn ||
            result.code == QrCheckCode.checkOut;
        if (recorded) {
          Navigator.of(context).pop(true);
        }
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final builder = widget.scannerBuilder ?? mobileScannerBuilder;
    final problem = _problem;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (problem == null)
            KeyedSubtree(
              key: ValueKey(_cameraKey),
              child: builder(
                context,
                QrScannerEvents(
                  onDetected: _onDetected,
                  onProblem: (p) {
                    if (mounted) setState(() => _problem = p);
                  },
                ),
              ),
            )
          else
            _CameraProblemView(
              problem: problem,
              onOpenSettings: () =>
                  context.read<AttendanceProvider>().location.openSettings(),
              onRetry: () => setState(() {
                _problem = null;
                _cameraKey++;
              }),
            ),
          if (problem == null) const _ScanFrame(),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.space2),
                child: IconButton(
                  tooltip: '닫기',
                  constraints: const BoxConstraints(
                    minWidth: AppSpacing.minTouchTarget,
                    minHeight: AppSpacing.minTouchTarget,
                  ),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppSemanticColors.textInverse,
                    semanticLabel: '닫기',
                  ),
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ),
            ),
          ),
          if (problem == null)
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.space6),
                  child: _GuideText(busy: _checking, hint: _hint),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScanFrame extends StatelessWidget {
  const _ScanFrame();

  @override
  Widget build(BuildContext context) {
    final side = MediaQuery.sizeOf(context).width * 0.66;
    return IgnorePointer(
      child: Center(
        child: Semantics(
          label: 'QR 코드를 이 네모 안에 맞춰 주세요',
          child: Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppBorderRadius.xl2),
              border: Border.all(
                color: AppSemanticColors.textInverse,
                width: 3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GuideText extends StatelessWidget {
  const _GuideText({required this.busy, required this.hint});

  final bool busy;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final text = busy
        ? '위치를 확인하고 있어요…'
        : (hint ?? '센터에 붙은 출퇴근 QR을\n네모 안에 맞춰 주세요');
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppBorderRadius.xl),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4,
          vertical: AppSpacing.space3,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy) ...[
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppSemanticColors.textInverse,
                ),
              ),
              const SizedBox(width: AppSpacing.space2_5),
            ],
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppSemanticColors.textInverse,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CameraProblemView extends StatelessWidget {
  const _CameraProblemView({
    required this.problem,
    required this.onOpenSettings,
    required this.onRetry,
  });

  final CameraProblem problem;
  final VoidCallback onOpenSettings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final copy = problem == CameraProblem.permissionDenied
        ? AttendancePermissionCopy.camera
        : const AttendancePermissionCopy(
            title: '카메라를 켜지 못했어요',
            message: '다른 앱이 카메라를 쓰고 있지 않은지 확인하고 다시 시도해 주세요.',
            icon: Icons.videocam_off_outlined,
            showSettings: false,
          );
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: AttendancePermissionBody(
              copy: copy,
              onDark: true,
              onOpenSettings: onOpenSettings,
              onRetry: onRetry,
            ),
          ),
        ),
      ),
    );
  }
}
