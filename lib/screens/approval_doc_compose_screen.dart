import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/approval.dart';
import '../providers/approval_provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/doc_draft_backup.dart';
import '../utils/doc_editor.dart';
import '../widgets/approval/carev_doc_view.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_snackbar.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';
import '../widgets/seed/seed_text_field.dart';

/// 문서형(A4 문서) 양식으로 기안하는 화면 — 웹뷰 편집기에 양식 사본을 채운다.
///
/// - 쓰는 동안 로컬 백업(문서별 키)을 남기고, 30초 디바운스로 임시저장한다(`expectedDocRev`로 충돌 감지).
/// - 409(다른 곳에서 먼저 고침)이면 자동 저장을 멈추고 안내 창을 띄운다.
/// - 제출 직전 본문이 양식과 같으면 "아직 아무것도 쓰지 않으셨어요" 확인을 한다.
/// - 날짜 칸은 웹뷰가 `pickDate`를 보내면 앱 달력을 띄워 값을 돌려준다.
class ApprovalDocComposeScreen extends StatefulWidget {
  const ApprovalDocComposeScreen({
    super.key,
    required this.template,
    this.draft,
    this.api,
    this.backups,
    this.companyId,
    this.userId,
    this.requesterName,
    this.autosaveDelay = const Duration(seconds: 30),
    this.backupDelay = const Duration(seconds: 3),
  });

  final ApprovalTemplate template;

  /// 이어쓰는 임시저장 — 목록에서 온 것은 본문이 없어(목록 응답은 formData가 null) 상세를 다시 받는다
  final ApprovalRequest? draft;

  /// 시험용 주입 — 없으면 실제 서비스
  final ApiService? api;
  final DocBackupStore? backups;
  final String? companyId;
  final String? userId;
  final String? requesterName;
  final Duration autosaveDelay;
  final Duration backupDelay;

  @override
  State<ApprovalDocComposeScreen> createState() =>
      _ApprovalDocComposeScreenState();
}

enum _SaveState { none, saving, saved, failed }

class _ApprovalDocComposeScreenState extends State<ApprovalDocComposeScreen>
    with WidgetsBindingObserver {
  final _title = TextEditingController();
  final _docController = CarevDocController();
  final _formKey = GlobalKey<FormState>();

  late final ApiService _api = widget.api ?? ApiService();
  late final DocBackupStore _backups =
      widget.backups ?? StorageService().docBackups;

  bool _loading = true;
  String? _loadError;

  int? _requestId;
  int? _docRev;
  final List<ApproverCandidate> _approvalLine = [];

  /// 서버(또는 양식)에 있는 본문 — "양식 그대로인가" 비교의 기준은 [_templateHtml]
  String _baseHtml = '';
  String get _templateHtml => widget.template.docHtml ?? '';

  /// 편집기가 마지막으로 알려 준 본문
  String _html = '';
  bool _everChanged = false;

  /// 마지막으로 서버에 저장된 본문 — 안 저장된 글이 있는지 가린다
  String? _savedHtml;

  Map<String, dynamic> _payload = const {};
  bool _conflict = false;
  bool _busy = false; // 임시저장·상신 중
  _SaveState _saveState = _SaveState.none;
  DateTime? _savedAt;
  Timer? _autosaveTimer;
  Timer? _backupTimer;
  bool _autosaving = false;

  // 회사·사람은 처음에 한 번만 읽어 둔다 — 비동기 뒤에 닫힌 화면에서 context를 읽지 않게
  late final String _companyId;
  late final String _userId;
  late final String _requesterName;
  bool _popping = false;

  /// 용지 방향 — 기안에 __o가 있으면 그 값, 없으면 양식 값
  String _draftOrientation = '';
  String get _orientation => _draftOrientation.isNotEmpty
      ? _draftOrientation
      : widget.template.docOrientation;

  String get _backupKey => docBackupKey(
    companyId: _companyId,
    userId: _userId,
    requestId: _requestId,
    templateId: widget.template.id,
  );

  bool get _isContinuing => widget.draft != null;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    _companyId =
        widget.companyId ?? auth.currentUser?.company?.id.toString() ?? '';
    _userId = widget.userId ?? auth.currentUser?.id ?? '';
    _requesterName = widget.requesterName ?? auth.currentUser?.name ?? '';
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autosaveTimer?.cancel();
    _backupTimer?.cancel();
    _title.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 백그라운드로 가면 바로 폰에 적어 둔다 — 앱이 꺼져도 글이 남게
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _flushBackup();
    }
  }

  // ───────── 시작: 본문 불러오기 + 백업 복구 ─────────

  Future<void> _start() async {
    final draft = widget.draft;
    try {
      unawaited(_backups.purgeExpired());
      if (draft != null) {
        _requestId = draft.id;
        _docRev = draft.docRev;
        _title.text = draft.title;
        _approvalLine.addAll(ApproverCandidate.fromSteps(draft.approvalLine));
        var d = draft;
        if (d.docHtml == null) {
          // 목록에서 온 임시저장은 본문이 없다 — 상세로 다시 받는다
          final res = await _api.getApprovalRequestDetail(approvalId: draft.id);
          d = ApprovalRequest.fromJson(
            Map<String, dynamic>.from((res['approval'] ?? res) as Map),
          );
          _docRev = d.docRev ?? _docRev;
        }
        // 본문이 가려져 온 임시저장을 빈 양식으로 열면 덮어쓸 수 있다
        if (d.isDocBlocked) throw Exception('문서를 불러오지 못했어요');
        _draftOrientation = d.docOrientationOverride ?? '';
        _baseHtml = d.docHtml ?? _templateHtml;
        _savedHtml = _baseHtml;
      } else {
        _approvalLine.addAll(widget.template.defaultApprovalLineCandidates);
        _baseHtml = _templateHtml;
      }
      _html = _baseHtml;

      // 저장 안 된 글이 있으면 이어쓸지 묻는다
      final backup = await _backups.load(_backupKey);
      var startHtml = _baseHtml;
      if (backup != null &&
          !isDocUnchanged(
            current: backup.html,
            template: _baseHtml,
            everChanged: true,
          )) {
        if (!mounted) return;
        final restore = await AppDialog.showConfirm(
          context,
          title: '저장 안 된 글이 있어요',
          message: '${_ago(backup.savedAt)}에 쓰던 글이 이 폰에 남아 있어요. 이어서 쓸까요?',
          confirmText: '이어쓰기',
          cancelText: '버리기',
        );
        if (restore == true) {
          startHtml = backup.html;
          // 백업을 쓸 때의 번호로 되돌려, 그 사이 다른 곳에서 고쳤다면 첫 저장이 충돌로 드러나게 한다
          final br = backup.docRev;
          if (br != null && (_docRev == null || br < _docRev!)) _docRev = br;
          if (backup.title.isNotEmpty && _title.text.isEmpty) {
            _title.text = backup.title;
          }
          _everChanged = true;
        } else if (restore == false) {
          // 창을 그냥 닫은 경우(null)는 보류 — 백업을 지우지 않는다
          await _backups.remove(_backupKey);
        }
      }
      _html = startHtml;
      _payload = docInitPayload(
        edit: true,
        html: startHtml,
        orientation: _orientation,
        protectHeaders: widget.template.docProtectHeaders,
      );
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      debugPrint('[DocCompose] 시작 실패: $e');
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = '문서를 불러오지 못했어요. 잠시 뒤 다시 열어 주세요.';
        });
      }
    }
  }

  String _ago(DateTime at) {
    final d = DateTime.now().difference(at);
    if (d.inMinutes < 1) return '방금';
    if (d.inHours < 1) return '${d.inMinutes}분 전';
    if (d.inDays < 1) return '${d.inHours}시간 전';
    return '${d.inDays}일 전';
  }

  // ───────── 편집기에서 오는 소식 ─────────

  void _onChange(String html, bool dirty) {
    _html = html;
    if (dirty) _everChanged = true;
    if (!_everChanged) return;
    _backupTimer?.cancel();
    _backupTimer = Timer(widget.backupDelay, _flushBackup);
    _autosaveTimer?.cancel();
    if (!_conflict) _autosaveTimer = Timer(widget.autosaveDelay, _autosave);
    if (_saveState == _SaveState.saved && mounted) {
      setState(() => _saveState = _SaveState.none);
    }
  }

  bool _titleChanged = false;
  bool _picking = false;

  Future<void> _onPickDate(String key, String? value) async {
    if (_picking || !mounted) return; // 달력이 겹겹이 뜨지 않게
    _picking = true;
    try {
      await _pickDate(key, value);
    } finally {
      _picking = false;
    }
  }

  Future<void> _pickDate(String key, String? value) async {
    final now = DateTime.now();
    final first = DateTime(now.year - 5);
    final last = DateTime(now.year + 5, 12, 31);
    var initial = parseDocDate(value) ?? now;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: '날짜 고르기',
      cancelText: '취소',
      confirmText: '확인',
    );
    if (!mounted || picked == null) return;
    _docController.setField(key, docDateText(picked));
  }

  void _onToast(String text) {
    if (!mounted) return;
    AppSnackBar.showInfo(context, message: text);
  }

  // ───────── 백업 ─────────

  Future<void> _flushBackup() async {
    _backupTimer?.cancel();
    if (!_everChanged || _html.isEmpty) return;
    try {
      await _backups.save(
        _backupKey,
        html: _html,
        title: _title.text,
        docRev: _docRev,
      );
    } catch (e) {
      debugPrint('[DocCompose] 백업 실패: $e');
    }
  }

  // ───────── 저장 ─────────

  List<Map<String, dynamic>> get _lineBody => [
    for (final c in _approvalLine)
      {'approverType': c.approverType, 'approverId': c.approverId},
  ];

  /// 편집기에 있는 최신 본문 — 못 받으면 마지막으로 알려 준 것
  Future<String> _currentHtml() async {
    final live = await _docController.getHtml();
    if (live != null && live.isNotEmpty) {
      _html = live;
      return live;
    }
    return _html;
  }

  int? _revOf(Map<String, dynamic> res) {
    final a = res['approval'];
    final src = a is Map ? Map<String, dynamic>.from(a) : res;
    final r = src['docRev'];
    if (r is num) return r.toInt();
    final parsed = int.tryParse('$r');
    return parsed ?? _docRev;
  }

  int? _idOf(Map<String, dynamic> res) {
    final a = res['approval'];
    final src = a is Map ? Map<String, dynamic>.from(a) : res;
    final r = src['id'] ?? src['approvalId'] ?? src['requestId'];
    return r is num ? r.toInt() : int.tryParse('$r');
  }

  /// 서버에 임시저장 — 처음이면 문서를 만들고, 있으면 이어 쓴다. 성공하면 true.
  Future<bool> _saveDraftToServer(String html, {required String title}) async {
    final formData = docFormData(
      html,
      orientation: _orientation == 'landscape' || _draftOrientation.isNotEmpty
          ? _orientation
          : null,
    );
    if (_requestId == null) {
      final res = await _api.createApprovalRequest(
        companyId: _companyId,
        requesterId: _userId,
        requesterName: _requesterName,
        templateId: widget.template.id,
        title: title,
        formData: formData,
        approvalLine: _lineBody,
        draft: true,
      );
      final id = _idOf(res);
      if (id == null || id <= 0) throw Exception('임시저장 번호를 받지 못했어요');
      final oldKey = _backupKey;
      _requestId = id;
      _docRev = _revOf(res);
      // 백업 키를 문서 번호 쪽으로 옮긴다
      if (oldKey != _backupKey) {
        await _backups.remove(oldKey);
      }
    } else {
      final res = await _api.updateApprovalDraft(
        approvalId: _requestId!,
        templateId: widget.template.id,
        title: title,
        formData: formData,
        approvalLine: _lineBody,
        expectedDocRev: _docRev,
      );
      _docRev = _revOf(res) ?? _docRev;
    }
    _savedHtml = html;
    _titleChanged = false;
    return true;
  }

  Future<void> _autosave() async {
    if (!mounted || _conflict || _busy || _autosaving || !_everChanged) return;
    _autosaving = true;
    setState(() => _saveState = _SaveState.saving);
    try {
      final html = await _currentHtml();
      if (_savedHtml != null && html == _savedHtml && !_titleChanged) {
        if (mounted) setState(() => _saveState = _SaveState.saved);
        return;
      }
      final t = _title.text.trim();
      await _saveDraftToServer(
        html,
        title: t.isEmpty ? widget.template.name : t,
      );
      await _flushBackup();
      if (mounted) {
        setState(() {
          _saveState = _SaveState.saved;
          _savedAt = DateTime.now();
        });
      }
    } catch (e) {
      debugPrint('[DocCompose] 자동 임시저장 실패: $e');
      final err = docErrorFromException(e);
      if (!mounted) return;
      if (err?.kind == DocErrorKind.conflict) {
        setState(() => _saveState = _SaveState.failed);
        // 창을 기다리느라 '저장 중' 표시가 계속 켜져 있지 않게 떼어서 부른다
        unawaited(_handleConflict());
      } else {
        // 폰 백업은 남아 있다 — 조용히 '저장 안 됨'만 보인다
        setState(() => _saveState = _SaveState.failed);
        await _flushBackup();
      }
    } finally {
      _autosaving = false;
    }
  }

  /// 409 — 다른 곳에서 먼저 고쳤다. 자동 저장을 멈추고 두 갈래를 보여 준다.
  Future<void> _handleConflict() async {
    _conflict = true;
    _autosaveTimer?.cancel();
    await _flushBackup(); // 내 글은 먼저 폰에 지켜 둔다
    if (!mounted) return;
    setState(() {});
    final loadTheirs = await AppDialog.showConfirm(
      context,
      title: docConflictMessage,
      message: '내 글은 이 폰에 지켜 두었어요. 다른 곳의 글을 불러오면 지금 화면의 글은 바뀌어요.',
      confirmText: '다른 곳 글 불러오기',
      cancelText: '내 글 복사해 두기',
    );
    if (!mounted) return;
    if (loadTheirs == true) {
      await _loadServerVersion();
    } else {
      // 내 글을 클립보드에 복사 — 불러오기는 위쪽 안내줄 단추로 언제든 할 수 있다
      final mine = await _currentHtml();
      await Clipboard.setData(ClipboardData(text: docPlainText(mine)));
      if (mounted) {
        AppSnackBar.showSuccess(context, message: '내 글을 복사해 두었어요');
      }
    }
  }

  /// 다른 곳에서 저장된 글을 받아 편집기에 다시 채운다
  Future<void> _loadServerVersion() async {
    final id = _requestId;
    if (id == null) return;
    try {
      final res = await _api.getApprovalRequestDetail(approvalId: id);
      final d = ApprovalRequest.fromJson(
        Map<String, dynamic>.from((res['approval'] ?? res) as Map),
      );
      final html = d.docHtml;
      _draftOrientation = d.docOrientationOverride ?? _draftOrientation;
      if (html == null) throw Exception('본문이 없어요');
      await _backups.remove(_backupKey); // 포기한 글이 다시 되살아나지 않게
      if (!mounted) return;
      if (d.title.trim().isNotEmpty) _title.text = d.title;
      setState(() {
        _docRev = d.docRev ?? _docRev;
        _html = html;
        _savedHtml = html;
        _baseHtml = html;
        _everChanged = false;
        _conflict = false;
        _saveState = _SaveState.saved;
        _payload = docInitPayload(
          edit: true,
          html: html,
          orientation: _orientation,
          protectHeaders: widget.template.docProtectHeaders,
        );
      });
    } catch (e) {
      debugPrint('[DocCompose] 서버 글 불러오기 실패: $e');
      if (mounted) {
        AppSnackBar.showError(context, message: '다른 곳의 글을 불러오지 못했어요');
      }
    }
  }

  void _showDocError(DocApiError err) {
    switch (err.kind) {
      case DocErrorKind.conflict:
        unawaited(_handleConflict());
      case DocErrorKind.required:
      case DocErrorKind.clientTooOld:
      case DocErrorKind.tooLarge:
      case DocErrorKind.other:
        AppDialog.showAlert(
          context,
          title: err.kind == DocErrorKind.required ? '빈 칸이 있어요' : '올리지 못했어요',
          message: err.message,
        );
    }
  }

  // ───────── 버튼 ─────────

  /// 돌고 있는 자동저장이 끝나길 기다린다 — 같은 번호로 동시에 저장해 서로 충돌하거나 문서가 둘 생기지 않게
  Future<void> _settleAutosave() async {
    _autosaveTimer?.cancel();
    _backupTimer?.cancel();
    while (_autosaving && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  Future<void> _saveDraftButton() async {
    if (_busy) return;
    if (!(_formKey.currentState?.validate() ?? true)) return;
    setState(() => _busy = true);
    try {
      await _settleAutosave();
      if (!mounted || _conflict) return; // 자동저장이 충돌로 끝났으면 충돌 창이 먼저
      final html = await _currentHtml();
      await _saveDraftToServer(html, title: _title.text.trim());
      await _backups.remove(_backupKey);
      await _refreshMyList();
      if (!mounted) return;
      AppSnackBar.showSuccess(context, message: '임시저장했습니다');
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('[DocCompose] 임시저장 실패: $e');
      final err = docErrorFromException(e);
      await _flushBackup();
      if (!mounted) return;
      if (err != null) {
        _showDocError(err);
      } else {
        AppSnackBar.showError(context, message: '임시저장에 실패했습니다');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!(_formKey.currentState?.validate() ?? true)) return;
    setState(() => _busy = true);
    try {
      await _settleAutosave();
      if (!mounted || _conflict) return;
      final html = await _currentHtml();
      // 이어쓰는 임시저장·불러온 글은 편집을 안 했어도 양식과 다르면 '쓴 글'이다
      final started =
          _everChanged ||
          !isDocUnchanged(
            current: _baseHtml,
            template: _templateHtml,
            everChanged: true,
          );
      if (isDocUnchanged(
        current: html,
        template: _templateHtml,
        everChanged: started,
      )) {
        if (!mounted) return;
        final go = await AppDialog.showConfirm(
          context,
          title: '아직 아무것도 쓰지 않으셨어요',
          message: '그대로 올릴까요?',
          confirmText: '그대로 올리기',
          cancelText: '더 쓰기',
        );
        if (go != true) return;
      }
      final title = _title.text.trim();
      final formData = docFormData(
        html,
        orientation: _orientation == 'landscape' || _draftOrientation.isNotEmpty
            ? _orientation
            : null,
      );
      if (_requestId == null) {
        await _api.createApprovalRequest(
          companyId: _companyId,
          requesterId: _userId,
          requesterName: _requesterName,
          templateId: widget.template.id,
          title: title,
          formData: formData,
          approvalLine: _lineBody,
        );
      } else {
        await _api.submitApprovalDraft(
          approvalId: _requestId!,
          templateId: widget.template.id,
          title: title,
          formData: formData,
          approvalLine: _lineBody,
          expectedDocRev: _docRev,
        );
      }
      await _backups.remove(_backupKey);
      await _refreshMyList();
      if (!mounted) return;
      AppSnackBar.showSuccess(context, message: '결재 요청이 제출되었습니다');
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('[DocCompose] 상신 실패: $e');
      await _flushBackup();
      if (!mounted) return;
      final err = docErrorFromException(e);
      if (err != null) {
        _showDocError(err);
      } else {
        AppSnackBar.showError(
          context,
          message: e is ApiException && e.message.isNotEmpty
              ? e.message
              : '결재 요청에 실패했습니다',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshMyList() async {
    try {
      await context.read<ApprovalProvider>().loadMyApprovalRequests(
        requesterId: _userId,
        refresh: true,
      );
    } catch (_) {}
  }

  /// 뒤로 가기 — 저장 안 된 글이 있으면 물어본다(어느 쪽이든 폰 백업은 남는다)
  Future<void> _onPopInvoked(bool didPop, Object? result) async {
    if (didPop || _popping || _busy) return; // 연타해도 창은 하나만
    _popping = true;
    try {
      await _confirmLeave();
    } finally {
      _popping = false;
    }
  }

  Future<void> _confirmLeave() async {
    await _settleAutosave();
    // 입력 직후 눌러도 최신 글로 판단한다(디바운스된 _html이 아니라 편집기에서 직접 받는다)
    final html = await _currentHtml();
    if (!mounted) return;
    final unsaved =
        _everChanged && (html != (_savedHtml ?? _baseHtml) || _titleChanged);
    if (!unsaved) {
      Navigator.of(context).pop();
      return;
    }
    await _flushBackup();
    if (!mounted) return;
    final save = await AppDialog.showConfirm(
      context,
      title: '저장하지 않은 글이 있어요',
      message: '임시저장하고 나갈까요? 그냥 나가도 이 폰에는 남아 있어요.',
      confirmText: '임시저장하고 나가기',
      cancelText: '그냥 나가기',
    );
    if (!mounted) return;
    if (save == true) {
      if (_title.text.trim().isEmpty) {
        _title.text = widget.template.name;
      }
      await _saveDraftButton();
    } else if (save == false) {
      Navigator.of(context).pop();
    }
    // null(바깥을 눌러 닫음) → 계속 쓴다 — 멈춰 둔 자동저장을 다시 건다
    if (_everChanged && !_conflict) {
      _autosaveTimer = Timer(widget.autosaveDelay, _autosave);
    }
  }

  // ───────── 화면 ─────────

  String get _saveText {
    switch (_saveState) {
      case _SaveState.saving:
        return '저장 중…';
      case _SaveState.saved:
        final t = _savedAt;
        return t == null
            ? '임시저장됨'
            : '임시저장됨 ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      case _SaveState.failed:
        return '저장 안 됨 · 폰에 남겨 두었어요';
      case _SaveState.none:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onPopInvoked,
      child: Scaffold(
        backgroundColor: AppSemanticColors.backgroundCanvas,
        appBar: CareVAppBar(title: _isContinuing ? '임시저장 이어쓰기' : '결재 요청'),
        body: _body(keyboardOpen),
      ),
    );
  }

  Widget _body(bool keyboardOpen) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space6),
          child: Text(
            _loadError!,
            textAlign: TextAlign.center,
            style: AppTypography.bodyLarge.copyWith(
              color: AppSemanticColors.textPrimary,
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        // 제목 + 저장 상태 + 결재선 — 키보드가 올라오면 편집기가 넓게 보이도록 접는다
        // 제목 칸은 항상 둔다(탭하면 키보드가 올라오는데 그때 칸이 사라지면 안 된다)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenGutter,
            AppSpacing.space3,
            AppSpacing.screenGutter,
            AppSpacing.space2,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SeedTextField(
                  label: '결재 제목',
                  showLabel: false,
                  controller: _title,
                  placeholder: '결재 제목을 입력하세요',
                  onChanged: (_) {
                    // 제목만 고쳐도 저장·백업 대상이다
                    _titleChanged = true;
                    _everChanged = true;
                    _onChange(_html, true);
                  },
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? '결재 제목을 입력해주세요' : null,
                ),
                if (!keyboardOpen &&
                    (_saveText.isNotEmpty || _approvalLine.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.space1_5),
                    child: Text(
                      [
                        if (_approvalLine.isNotEmpty)
                          '결재선 ${_approvalLine.map((c) => c.name).join(' → ')}',
                        if (_saveText.isNotEmpty) _saveText,
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySmall.copyWith(
                        color: _saveState == _SaveState.failed
                            ? AppSemanticColors.statusWarningText
                            : AppSemanticColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_conflict) _conflictBanner(),
        Expanded(
          child: ClipRect(
            child: CarevDocView(
              payload: _payload,
              controller: _docController,
              semanticLabel: '결재 문서 편집',
              onChange: _onChange,
              onPickDate: _onPickDate,
              onToast: _onToast,
              payloadForRetry: () => docInitPayload(
                edit: true,
                html: _html,
                orientation: _orientation,
                protectHeaders: widget.template.docProtectHeaders,
              ),
            ),
          ),
        ),
        if (!keyboardOpen) _bottomBar(),
      ],
    );
  }

  Widget _conflictBanner() => Container(
    width: double.infinity,
    color: AppSemanticColors.statusWarningBackground,
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.screenGutter,
      vertical: AppSpacing.space2,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '$docConflictMessage · 자동 저장을 멈췄어요',
            style: AppTypography.bodySmall.copyWith(
              color: AppSemanticColors.statusWarningText,
            ),
          ),
        ),
        TextButton(
          onPressed: _loadServerVersion,
          child: const Text('다른 곳 글 불러오기'),
        ),
      ],
    ),
  );

  Widget _bottomBar() => SafeArea(
    top: false,
    child: Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenGutter,
        AppSpacing.space2,
        AppSpacing.screenGutter,
        AppSpacing.space2,
      ),
      decoration: const BoxDecoration(
        color: AppSemanticColors.surfaceDefault,
        border: Border(top: BorderSide(color: AppSemanticColors.borderDefault)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SeedButton(
              label: '임시저장',
              variant: SeedButtonVariant.brandWeak,
              size: SeedButtonSize.large,
              isDisabled: _busy,
              onPressed: _saveDraftButton,
            ),
          ),
          const SizedBox(width: AppSpacing.space3),
          Expanded(
            child: SeedButton(
              label: _isContinuing ? '상신하기' : '결재 요청',
              variant: SeedButtonVariant.brandSolid,
              size: SeedButtonSize.large,
              isLoading: _busy,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    ),
  );
}
