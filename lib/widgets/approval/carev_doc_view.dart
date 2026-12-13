import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/doc_editor.dart';
import '../seed/seed_button.dart';

/// 화면이 웹뷰 편집기에 시키는 일(저장 직전 본문 받기·날짜 칸 채우기·찾기).
/// 위젯이 붙을 때 [attach]로 연결된다.
class CarevDocController {
  Future<String?> Function()? _getHtml;
  void Function(String key, String value)? _setField;
  void Function(String text)? _find;

  /// 위젯(또는 시험용 가짜)이 자기 일을 연결한다
  void attach({
    Future<String?> Function()? getHtml,
    void Function(String key, String value)? setField,
    void Function(String text)? find,
  }) {
    _getHtml = getHtml;
    _setField = setField;
    _find = find;
  }

  void detach() => attach();

  bool get isAttached => _getHtml != null;

  /// 편집기에 있는 지금 본문 HTML — 편집기가 아직 없으면 null
  Future<String?> getHtml() async => _getHtml?.call();

  void setField(String key, String value) => _setField?.call(key, value);

  void find(String text) => _find?.call(text);
}

/// 케어브이 문서 편집기·뷰어(WebView `https://carev.kr/doc-editor`, 계약서 §2).
///
/// - `ready`를 받은 뒤 `window.__carevDocInit(payload)`를 부른다. 같은 내용은 다시 보내지 않는다.
/// - 메인 프레임은 편집기 페이지 밖으로 못 간다(밖 링크는 외부 브라우저).
/// - 20초 안에 `ready`가 안 오면 '문서를 열지 못했어요' + 다시 시도.
/// - [autoHeight](보기 모드): 웹이 알려 준 `height`만큼 늘어나고 웹뷰 자체는 세로로 스크롤하지 않는다.
///   넓은 표는 웹뷰 안에서 가로로만 스크롤한다.
class CarevDocView extends StatefulWidget {
  const CarevDocView({
    super.key,
    required this.payload,
    this.controller,
    this.autoHeight = false,
    this.onChange,
    this.onPickDate,
    this.onToast,
    this.onReady,
    this.payloadForRetry,
    this.semanticLabel = '문서',
  });

  /// 처음에 넘길 내용(`__carevDocInit`) — 바뀌면(같은 JSON이 아니면) 다시 보낸다
  final Map<String, dynamic> payload;
  final CarevDocController? controller;

  /// 보기 모드 — 높이를 문서에 맞추고 세로 스크롤은 바깥에 맡긴다
  final bool autoHeight;
  final void Function(String html, bool dirty)? onChange;
  final void Function(String key, String? value)? onPickDate;
  final ValueChanged<String>? onToast;
  final VoidCallback? onReady;

  /// 다시 시도할 때 쓸 내용(작성 중인 최신 글) — 없으면 [payload]
  final Map<String, dynamic> Function()? payloadForRetry;
  final String semanticLabel;

  /// 시험용 — 설정하면 WebView 대신 이 위젯을 그린다(시험 환경에는 WebView가 없다)
  @visibleForTesting
  static Widget Function(BuildContext context, CarevDocView view)? debugBuilder;

  /// 페이지가 'ready'를 못 보내도 이 시간이 지나면 못 연 것으로 본다
  static const Duration readyTimeout = Duration(seconds: 20);

  @override
  State<CarevDocView> createState() => _CarevDocViewState();
}

class _CarevDocViewState extends State<CarevDocView> {
  WebViewController? _controller;
  bool _ready = false;
  bool _failed = false;
  Timer? _timeout;
  String? _lastScript;
  double _height = 240;

  bool get _useWebView => CarevDocView.debugBuilder == null;
  bool get _edit => widget.payload['mode'] == 'edit';

  @override
  void initState() {
    super.initState();
    if (_useWebView) _start();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    widget.controller?.detach();
    super.dispose();
  }

  void _start() {
    _ready = false;
    _failed = false;
    _lastScript = null;
    _timeout?.cancel();
    final c = _controller ??= WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppSemanticColors.backgroundTertiary)
      ..addJavaScriptChannel('CarevDoc', onMessageReceived: _onMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          // 편집기 페이지 밖으로는 못 간다 — JS 채널이 붙은 채 남의 사이트로 가면 안 된다
          onNavigationRequest: (req) {
            if (isAllowedDocNavigation(req.url, isMainFrame: req.isMainFrame)) {
              return NavigationDecision.navigate;
            }
            // 문서 안 iframe 등 하위 프레임이 시키는 이동으로 브라우저가 저절로 열리면 안 된다
            if (req.isMainFrame) _openExternal(req.url);
            return NavigationDecision.prevent;
          },
          onWebResourceError: (e) {
            debugPrint('[CarevDoc] 로드 실패: ${e.description}');
            if (e.isForMainFrame ?? true) _fail();
          },
        ),
      );
    widget.controller?.attach(
      getHtml: _readHtml,
      setField: _setField,
      find: _find,
    );
    c.loadRequest(Uri.parse(docEditorUrl(edit: _edit)));
    _timeout = Timer(CarevDocView.readyTimeout, () {
      if (!_ready) _fail();
    });
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[CarevDoc] 외부 링크 열기 실패: $e');
    }
  }

  void _fail() {
    if (!mounted || _failed) return;
    _timeout?.cancel();
    setState(() => _failed = true);
  }

  void _onMessage(JavaScriptMessage m) {
    if (!mounted) return;
    final msg = parseCarevDocMessage(m.message);
    switch (msg) {
      case CarevDocReady():
        // 이미 준비됐는데 또 ready가 오면 페이지가 다시 열린 것(웹뷰 프로세스 재시작 등) — 쓰던 최신 글로 다시 채운다
        if (_ready) _pendingRetryPayload = widget.payloadForRetry?.call();
        _ready = true;
        _timeout?.cancel();
        // 못 열었다고 봤어도 늦게라도 준비되면 되살린다
        if (_failed) setState(() => _failed = false);
        widget.onReady?.call();
        _push(force: true);
      case CarevDocChange(:final html, :final dirty):
        // 편집기 화면이 우리가 마지막에 보낸 내용과 달라졌다 — 같은 내용을 다시 보내도 건너뛰지 않게
        _lastScript = null;
        widget.onChange?.call(html, dirty);
      case CarevDocHeight(:final px):
        if (widget.autoHeight) {
          final h = clampDocHeight(px);
          if ((h - _height).abs() >= 1) setState(() => _height = h);
        }
      case CarevDocPickDate(:final key, :final value):
        widget.onPickDate?.call(key, value);
      case CarevDocToast(:final text):
        widget.onToast?.call(text);
      case null:
        break;
    }
  }

  Future<void> _push({bool force = false}) async {
    final c = _controller;
    if (c == null || !_ready || _failed) return;
    // 다시 시도한 뒤 처음 보내는 것은 화면이 쥔 최신 글
    final p = _pendingRetryPayload ?? widget.payload;
    final script = carevDocInitScript(p);
    if (!force && script == _lastScript) return;
    _pendingRetryPayload = null;
    _lastScript = script;
    try {
      await c.runJavaScript(script);
    } catch (e) {
      debugPrint('[CarevDoc] 내용 보내기 실패: $e');
    }
  }

  Future<String?> _readHtml() async {
    final c = _controller;
    if (c == null || !_ready) return null;
    try {
      final r = await c.runJavaScriptReturningResult(carevDocGetHtmlScript);
      return decodeDocHtmlResult(r);
    } catch (e) {
      debugPrint('[CarevDoc] 본문 읽기 실패: $e');
      return null;
    }
  }

  void _setField(String key, String value) {
    _controller
        ?.runJavaScript(carevDocSetFieldScript(key, value))
        .catchError((Object e) => debugPrint('[CarevDoc] 칸 채우기 실패: $e'));
  }

  void _find(String text) {
    _controller
        ?.runJavaScript(carevDocFindScript(text))
        .catchError((Object e) => debugPrint('[CarevDoc] 찾기 실패: $e'));
  }

  @override
  void didUpdateWidget(CarevDocView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.detach();
      if (_useWebView) {
        widget.controller?.attach(
          getHtml: _readHtml,
          setField: _setField,
          find: _find,
        );
      }
    }
    // 같은 내용(JSON)이면 보내지 않는다 — 글을 쓰는 중에 편집기가 처음으로 되돌아가면 안 된다
    if (_useWebView && !identical(old.payload, widget.payload)) _push();
  }

  void _retry() {
    final latest = widget.payloadForRetry?.call();
    // 작성 중이던 최신 글이 있으면 다시 열릴 때 그것을 보낸다
    _pendingRetryPayload = latest;
    setState(_start);
  }

  Map<String, dynamic>? _pendingRetryPayload;

  @override
  Widget build(BuildContext context) {
    final test = CarevDocView.debugBuilder;
    if (test != null) return test(context, widget);
    if (_failed) return _DocFailed(onRetry: _retry, edit: _edit);
    final web = Semantics(
      label: widget.semanticLabel,
      child: WebViewWidget(
        controller: _controller!,
        gestureRecognizers: widget.autoHeight
            // 보기: 가로 끌기만 웹뷰가 — 넓은 표를 옆으로 밀고, 세로는 바깥 화면이 스크롤
            ? {
                Factory<HorizontalDragGestureRecognizer>(
                  () => HorizontalDragGestureRecognizer(),
                ),
              }
            // 편집: 웹뷰가 모든 끌기를 받는다
            : {
                Factory<OneSequenceGestureRecognizer>(
                  () => EagerGestureRecognizer(),
                ),
              },
      ),
    );
    if (widget.autoHeight) return SizedBox(height: _height, child: web);
    return web;
  }
}

class _DocFailed extends StatelessWidget {
  const _DocFailed({required this.onRetry, required this.edit});

  final VoidCallback onRetry;
  final bool edit;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppSemanticColors.backgroundTertiary,
      constraints: const BoxConstraints(minHeight: 160),
      padding: const EdgeInsets.all(AppSpacing.space4),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.description_outlined,
            size: 32,
            color: AppSemanticColors.textTertiary,
          ),
          const SizedBox(height: AppSpacing.space2),
          Text(
            '문서를 열지 못했어요',
            style: AppTypography.bodyLarge.copyWith(
              color: AppSemanticColors.textPrimary,
            ),
          ),
          if (edit) ...[
            const SizedBox(height: AppSpacing.space1),
            Text(
              '쓰던 글은 이 폰에 남아 있어요',
              textAlign: TextAlign.center,
              style: AppTypography.bodySmall.copyWith(
                color: AppSemanticColors.textSecondary,
              ),
            ),
          ],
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
