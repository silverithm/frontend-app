import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// 카메라가 못 켜진 이유
enum CameraProblem { permissionDenied, unavailable }

/// 스캐너 뒤에서 화면으로 올라오는 사건 — 위젯 시험에서는 이 두 콜백만 직접 부른다.
class QrScannerEvents {
  const QrScannerEvents({required this.onDetected, required this.onProblem});

  /// QR에서 읽은 글자(주소인지는 화면이 가린다)
  final ValueChanged<String> onDetected;
  final ValueChanged<CameraProblem> onProblem;
}

/// 카메라 영상을 그리는 위젯을 만드는 함수 — mobile_scanner를 이 뒤에 숨겨 둔다.
/// 시험에서는 가짜 위젯을 돌려주고 [QrScannerEvents]를 붙잡아 읽은 값을 흉내 낸다.
typedef QrScannerBuilder =
    Widget Function(BuildContext context, QrScannerEvents events);

/// 실제 카메라 스캐너
Widget mobileScannerBuilder(BuildContext context, QrScannerEvents events) {
  return _MobileQrScanner(events: events);
}

class _MobileQrScanner extends StatefulWidget {
  const _MobileQrScanner({required this.events});

  final QrScannerEvents events;

  @override
  State<_MobileQrScanner> createState() => _MobileQrScannerState();
}

class _MobileQrScannerState extends State<_MobileQrScanner> {
  late final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.normal,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MobileScanner(
      controller: _controller,
      onDetect: (capture) {
        for (final barcode in capture.barcodes) {
          final raw = barcode.rawValue;
          if (raw != null && raw.isNotEmpty) {
            widget.events.onDetected(raw);
            break;
          }
        }
      },
      errorBuilder: (context, error) {
        final problem =
            error.errorCode == MobileScannerErrorCode.permissionDenied
            ? CameraProblem.permissionDenied
            : CameraProblem.unavailable;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.events.onProblem(problem);
        });
        return const ColoredBox(color: Colors.black);
      },
    );
  }
}
