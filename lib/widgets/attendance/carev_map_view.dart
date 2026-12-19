import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/attendance_map.dart';
import '../seed/seed_button.dart';

/// 케어브이 지도(WebView `https://carev.kr/app-map`).
/// 내용은 [payload]로 넘기고(바뀔 때마다 `window.carevMapShow`), 점을 누르면 [onSelect].
/// 페이지가 준비되기 전에 받은 내용은 마지막 것 하나만 쌓아 두었다가 'ready'(또는 로딩 끝)에 보낸다.
/// 페이지를 못 열면 '지도를 열지 못했어요' + 다시 시도.
class CarevMapView extends StatefulWidget {
  const CarevMapView({
    super.key,
    required this.payload,
    this.onSelect,
    this.onScanSelect,
  });

  /// 지도에 보일 내용 — null이면 아직 데이터가 없는 것(지도는 열되 점은 없다)
  final Map<String, dynamic>? payload;
  final ValueChanged<int>? onSelect;

  /// 출퇴근 핀을 눌렀을 때(핀 id)
  final ValueChanged<String>? onScanSelect;

  /// 시험용 — 설정하면 WebView 대신 이 위젯을 그린다(시험 환경에는 WebView가 없다)
  @visibleForTesting
  static Widget Function(BuildContext context, Map<String, dynamic>? payload)?
  debugBuilder;

  /// 페이지가 'ready'를 못 보내도 이 시간이 지나면 못 연 것으로 본다
  static const Duration readyTimeout = Duration(seconds: 20);

  @override
  State<CarevMapView> createState() => _CarevMapViewState();
}

class _CarevMapViewState extends State<CarevMapView> {
  WebViewController? _controller;
  bool _ready = false;
  bool _failed = false;
  Timer? _timeout;

  /// 마지막으로 보낸 내용(JSON) — 같으면 다시 보내지 않아 지도가 제멋대로 다시 맞춰지지 않는다
  String? _lastJson;

  bool get _useWebView => CarevMapView.debugBuilder == null;

  @override
  void initState() {
    super.initState();
    if (_useWebView) _start();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  void _start() {
    _ready = false;
    _failed = false;
    _lastJson = null;
    _timeout?.cancel();
    final c = _controller ??= WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppSemanticColors.backgroundTertiary)
      ..addJavaScriptChannel('CarevMap', onMessageReceived: _onMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          // 로딩이 끝났는데 'ready'가 안 와도(옛 캐시 등) 한 번은 보내 본다 — 페이지가 줄에서 읽어 간다
          onPageFinished: (_) => _push(),
          // 지도 페이지 밖으로는 못 간다 — JS 채널이 붙은 채 남의 사이트로 가면 안 된다
          onNavigationRequest: (req) {
            if (isAllowedMapNavigation(req.url, isMainFrame: req.isMainFrame)) {
              return NavigationDecision.navigate;
            }
            _openExternal(req.url);
            return NavigationDecision.prevent;
          },
          onWebResourceError: (e) {
            debugPrint('[CarevMap] 로드 실패: ${e.description}');
            if (e.isForMainFrame ?? true) _fail();
          },
        ),
      );
    c.loadRequest(Uri.parse(appMapUrl));
    _timeout = Timer(CarevMapView.readyTimeout, () {
      if (!_ready) _fail();
    });
  }

  void _fail() {
    if (!mounted || _failed) return;
    _timeout?.cancel();
    setState(() => _failed = true);
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[CarevMap] 외부 링크 열기 실패: $e');
    }
  }

  void _onMessage(JavaScriptMessage m) {
    if (!mounted) return;
    final msg = parseCarevMapMessage(m.message);
    switch (msg) {
      case CarevMapReady():
        _ready = true;
        _timeout?.cancel();
        // 못 열었다고 봤어도 늦게라도 준비되면 되살린다
        if (_failed) setState(() => _failed = false);
        _push(force: true);
      case CarevMapSelect(:final id):
        widget.onSelect?.call(id);
      case CarevMapScanSelect(:final id):
        widget.onScanSelect?.call(id);
      case null:
        break;
    }
  }

  Future<void> _push({bool force = false}) async {
    final p = widget.payload;
    final c = _controller;
    if (p == null || c == null || _failed) return;
    final script = carevMapShowScript(p);
    if (!force && script == _lastJson) return;
    _lastJson = script;
    try {
      await c.runJavaScript(script);
    } catch (e) {
      debugPrint('[CarevMap] 내용 보내기 실패: $e');
    }
  }

  @override
  void didUpdateWidget(CarevMapView old) {
    super.didUpdateWidget(old);
    // 빌드마다 새 Map이 와도 내용(JSON)이 같으면 보내지 않는다
    if (_useWebView && !identical(old.payload, widget.payload)) _push();
  }

  void _retry() {
    setState(_start);
  }

  @override
  Widget build(BuildContext context) {
    final test = CarevMapView.debugBuilder;
    if (test != null) return test(context, widget.payload);
    if (_failed) return _MapFailed(onRetry: _retry);
    return Semantics(
      label: '지도',
      child: WebViewWidget(
        controller: _controller!,
        // 지도를 끌 때 바깥 목록이 가로채지 않게
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
        },
      ),
    );
  }
}

class _MapFailed extends StatelessWidget {
  const _MapFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppSemanticColors.backgroundTertiary,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.map_outlined,
            size: 32,
            color: AppSemanticColors.textTertiary,
          ),
          const SizedBox(height: AppSpacing.space2),
          Text(
            '지도를 열지 못했어요',
            style: AppTypography.bodyLarge.copyWith(
              color: AppSemanticColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.space3),
          SeedButton(
            label: '다시 시도',
            variant: SeedButtonVariant.neutralWeak,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}
