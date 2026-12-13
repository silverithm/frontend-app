import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_selector/file_selector.dart';
import 'dart:io';
import '../providers/approval_provider.dart';
import '../providers/auth_provider.dart';
import '../models/approval.dart';
import '../models/approval_flow.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../utils/approval_orphan_fields.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../widgets/approval/document_form_fields.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/common/app_snackbar.dart';
import '../widgets/seed/seed_button.dart';
import '../widgets/seed/seed_list_cell.dart';
import '../widgets/seed/seed_text_field.dart';
import 'approval_doc_compose_screen.dart';
import 'approval_template_list_screen.dart';
import 'hwp_editor_screen.dart';

class ApprovalFormScreen extends StatefulWidget {
  /// 이어쓰는 중인 임시저장 문서. null이면 새로 쓰는 중이다.
  /// 웹(EmployeeApproval)의 editingDraftId와 같은 역할.
  final ApprovalRequest? draft;

  const ApprovalFormScreen({super.key, this.draft});

  @override
  State<ApprovalFormScreen> createState() => _ApprovalFormScreenState();
}

/// 선택된 파일 정보를 담는 클래스
class _SelectedFileInfo {
  final String path;
  final String name;
  final int size;

  _SelectedFileInfo({
    required this.path,
    required this.name,
    required this.size,
  });
}

class _ApprovalFormScreenState extends State<ApprovalFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();

  _SelectedFileInfo? _selectedFile;
  bool _isSubmitting = false;
  bool _isSavingDraft = false;
  bool _isLoadingTemplates = true;

  /// 임시저장에 이미 붙어 있던 첨부. 새로 고르지 않으면 이 값을 그대로 다시 보낸다
  /// (서버가 받은 내용으로 통째로 덮어쓰므로 안 보내면 첨부가 사라진다).
  String? _keptAttachmentUrl;
  String? _keptAttachmentFileName;
  int? _keptAttachmentFileSize;
  ApprovalTemplate? _selectedTemplate;
  // 결재선 (순서=결재 순서, 마지막=최종 결재자)
  final List<ApproverCandidate> _approvalLine = [];
  // 온라인 양식 입력값
  final Map<String, dynamic> _formValues = {};

  bool get _isEditingDraft => widget.draft != null;

  @override
  void initState() {
    super.initState();

    final draft = widget.draft;
    if (draft != null) {
      _titleController.text = draft.title;
      _keptAttachmentUrl = draft.attachmentUrl;
      _keptAttachmentFileName = draft.attachmentFileName;
      _keptAttachmentFileSize = draft.attachmentFileSize;
      if (draft.formData != null) {
        _formValues.addAll(draft.formData!);
      }
      _approvalLine.addAll(_candidatesFromSteps(draft.approvalLine));
    }

    // build 도중 notifyListeners가 불리지 않게 첫 프레임 뒤로 미룬다
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadTemplates();
    });
  }

  /// 저장된 결재선(단계)을 다시 후보 모양으로 되돌린다.
  /// approverId는 legacy 문자열('admin_3' 또는 '12')이라 숫자만 떼어낸다.
  List<ApproverCandidate> _candidatesFromSteps(List<ApprovalStepModel> steps) {
    final sorted = steps.toList()
      ..sort((a, b) => a.stepOrder.compareTo(b.stepOrder));

    final candidates = <ApproverCandidate>[];
    for (final step in sorted) {
      final rawId = step.approverId.replaceFirst(RegExp(r'^admin_'), '');
      final approverId = int.tryParse(rawId);
      if (approverId == null) continue;
      candidates.add(
        ApproverCandidate(
          approverType: step.approverType,
          approverId: approverId,
          name: step.approverName,
          role: step.isAgree ? stepRoleAgree : null,
          parallelGroup: step.parallelGroup,
        ),
      );
    }
    return candidates;
  }

  Future<void> _loadTemplates() async {
    final authProvider = context.read<AuthProvider>();
    final approvalProvider = context.read<ApprovalProvider>();
    final companyId = authProvider.currentUser?.company?.id?.toString() ?? '';

    if (companyId.isNotEmpty) {
      await approvalProvider.loadActiveTemplates(companyId: companyId);
    }

    final draft = widget.draft;
    ApprovalTemplate? draftTemplate;
    if (draft != null) {
      // 임시저장에 박혀 있는 양식을 되찾는다. 목록에 없으면(비활성으로 내려간 양식)
      // 상세로 한 번 더 물어본다 — 못 찾으면 이어쓰기 자체가 막힌다.
      for (final template in approvalProvider.activeTemplates) {
        if (template.id == draft.templateId) {
          draftTemplate = template;
          break;
        }
      }
      draftTemplate ??= await _fetchTemplateDetail(draft.templateId);
    }

    if (!mounted) return;
    // 문서형 임시저장은 웹뷰 편집기 화면에서 이어 쓴다
    if (draft != null && draftTemplate != null && draftTemplate.isDoc) {
      _openDocCompose(draftTemplate, draft: draft);
      return;
    }
    setState(() {
      if (draftTemplate != null) {
        _selectedTemplate = draftTemplate;
      }
      _isLoadingTemplates = false;
    });
  }

  /// 문서형(A4 문서) 양식은 이 화면 대신 웹뷰 편집기 화면으로 간다.
  /// 이 화면을 갈아끼우므로 그 화면이 pop(true)하면 이 화면을 연 쪽이 그 결과를 받는다.
  void _openDocCompose(ApprovalTemplate template, {ApprovalRequest? draft}) {
    Navigator.of(context).pushReplacement<bool, bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            ApprovalDocComposeScreen(template: template, draft: draft),
      ),
    );
  }

  Future<ApprovalTemplate?> _fetchTemplateDetail(int templateId) async {
    try {
      final response = await ApiService().getApprovalTemplateDetail(
        templateId: templateId,
      );
      final raw = response['template'] ?? response['data'];
      if (raw is Map) {
        return ApprovalTemplate.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (e) {
      print('[ApprovalForm] 양식 상세 조회 실패: $e');
    }
    return null;
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _showFilePickOptions() {
    AppBottomSheet.show<void>(
      context,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SeedListCell(
                leadingIcon: Icons.photo_library_outlined,
                title: '이미지 첨부',
                description: 'JPG, PNG 이미지 선택',
                showChevron: false,
                onTap: () {
                  Navigator.pop(context);
                  _pickImage();
                },
              ),
              SeedListCell(
                leadingIcon: Icons.insert_drive_file_outlined,
                title: '문서 첨부',
                description: 'PDF, DOC, XLS 문서 선택',
                showChevron: false,
                onTap: () {
                  Navigator.pop(context);
                  _pickDocument();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickImage() async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);

      if (image != null) {
        final file = File(image.path);
        final size = await file.length();

        if (mounted) {
          setState(() {
            _selectedFile = _SelectedFileInfo(
              path: image.path,
              name: image.name,
              size: size,
            );
          });
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, message: '이미지 선택에 실패했습니다: $e');
      }
    }
  }

  Future<void> _pickDocument() async {
    try {
      const XTypeGroup typeGroup = XTypeGroup(
        label: 'documents',
        extensions: ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'hwp', 'hwpx'],
      );
      final XFile? result = await openFile(acceptedTypeGroups: [typeGroup]);

      if (result != null) {
        final file = File(result.path);
        final size = await file.length();

        if (mounted) {
          setState(() {
            _selectedFile = _SelectedFileInfo(
              path: result.path,
              name: result.name,
              size: size,
            );
          });
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, message: '문서 선택에 실패했습니다: $e');
      }
    }
  }

  /// 선택된 템플릿이 웹 에디터로 작성 가능한 HWP/HWPX 양식인지
  bool get _canWriteTemplateOnWeb {
    final t = _selectedTemplate;
    if (t == null || t.fileUrl == null) return false;
    final name = (t.fileName ?? t.fileUrl!).toLowerCase();
    return name.endsWith('.hwp') || name.endsWith('.hwpx');
  }

  /// 템플릿 HWP 양식을 웹 에디터로 열어 작성하고, 완료 시 첨부파일로 설정한다.
  Future<void> _writeTemplateOnWeb() async {
    final template = _selectedTemplate;
    if (template?.fileUrl == null) return;

    final result = await Navigator.of(context).push<HwpEditResult>(
      MaterialPageRoute(
        builder: (_) => HwpEditorScreen(
          filePath: template!.fileUrl!,
          fileName: template.fileName ?? '${template.name}.hwp',
          allowSave: true,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _selectedFile = _SelectedFileInfo(
          path: result.path,
          name: result.name,
          size: result.size,
        );
      });
      AppSnackBar.showSuccess(context, message: '작성한 문서가 첨부되었습니다');
    }
  }

  void _removeFile() {
    setState(() {
      _selectedFile = null;
      _keptAttachmentUrl = null;
      _keptAttachmentFileName = null;
      _keptAttachmentFileSize = null;
    });
  }

  /// 이전에 올린 기안 가운데 지금도 쓸 수 있는 양식의 것(임시저장 제외, 최근 30건).
  List<ApprovalRequest> _reusableApprovals() {
    // 문서형 양식의 기안은 목록 응답에 본문이 없어 복사할 수 없다 — 제외
    final live = context
        .read<ApprovalProvider>()
        .activeTemplates
        .where((t) => !t.isDoc)
        .map((t) => t.id)
        .toSet();
    final list =
        context
            .read<ApprovalProvider>()
            .myApprovalRequests
            .where(
              (a) =>
                  a.status != ApprovalStatus.draft &&
                  live.contains(a.templateId),
            )
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list.take(30).toList();
  }

  /// 이전 기안의 양식·제목·내용을 복사해 새 기안으로 시작한다.
  /// 첨부파일은 복사하지 않고, 결재선은 그 양식의 지금 기본 결재선을 따른다.
  void _copyFromPrevious(ApprovalRequest source) {
    final templates = context.read<ApprovalProvider>().activeTemplates;
    ApprovalTemplate? picked;
    for (final t in templates) {
      if (t.id == source.templateId) {
        picked = t;
        break;
      }
    }
    if (picked == null) return;
    final template = picked;
    setState(() {
      _selectedTemplate = template;
      _titleController.text = source.title;
      _formValues
        ..clear()
        // 그 뒤에 양식에서 지운 항목의 값은 가져오지 않는다(웹 이전 기안 불러오기와 같다)
        ..addAll(
          pickLiveFormData(template.formFields, source.formData ?? const {}),
        );
      _approvalLine
        ..clear()
        ..addAll(template.defaultApprovalLineCandidates);
    });
  }

  Future<void> _openPreviousPicker() async {
    final items = _reusableApprovals();
    if (items.isEmpty) return;
    final nameById = {
      for (final t in context.read<ApprovalProvider>().activeTemplates)
        t.id: t.name,
    };
    final picked = await AppBottomSheet.show<ApprovalRequest>(
      context,
      title: '이전 기안에서 불러오기',
      height: MediaQuery.of(context).size.height * 0.6,
      child: ListView.builder(
        itemCount: items.length,
        itemBuilder: (sheetContext, index) {
          final a = items[index];
          final d = a.createdAt.toLocal();
          final date =
              '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
          return SeedListCell(
            title: a.title.isEmpty ? '(제목 없음)' : a.title,
            description: '${nameById[a.templateId] ?? ''} · $date',
            onTap: () => Navigator.of(sheetContext).pop(a),
          );
        },
      ),
    );
    if (picked != null && mounted) _copyFromPrevious(picked);
  }

  /// 양식 목록(카드) 화면을 연다. 카드를 탭하면 미리보기로 이동하고,
  /// 미리보기에서 "이 양식으로 작성"을 누르면 그 양식이 선택된 채 돌아온다.
  Future<void> _openTemplatePicker(List<ApprovalTemplate> templates) async {
    final picked = await Navigator.of(context).push<ApprovalTemplate>(
      MaterialPageRoute(
        builder: (_) => ApprovalTemplateListScreen(
          templates: templates,
          selected: _selectedTemplate,
        ),
      ),
    );
    if (picked != null && mounted && picked.isDoc) {
      _openDocCompose(picked);
      return;
    }
    if (picked != null && mounted) {
      setState(() {
        _selectedTemplate = picked;
        _formValues.clear(); // 양식 변경 시 입력값 초기화
        // 결재선은 양식에 정의된 기본 결재선을 그대로 따른다 (기안자가 고르지 않음).
        _approvalLine
          ..clear()
          ..addAll(picked.defaultApprovalLineCandidates);
      });
    }
  }

  Future<void> _submit() => _save(asDraft: false);

  Future<void> _saveDraft() => _save(asDraft: true);

  /// 상신과 임시저장은 같은 내용을 보낸다 — 임시저장일 때만 첨부·필수항목 검사를 건너뛴다
  /// (웹 EmployeeApproval도 임시저장은 제목만 있으면 저장된다).
  Future<void> _save({required bool asDraft}) async {
    if (!_formKey.currentState!.validate()) return;

    // 양식 선택 확인
    if (_selectedTemplate == null) {
      AppSnackBar.showError(context, message: '결재 양식을 선택해주세요');
      return;
    }

    final templateType = _selectedTemplate!.templateType;
    final hasAttachment = _selectedFile != null || _keptAttachmentUrl != null;

    if (!asDraft) {
      // 파일 첨부 확인 (온라인 폼 전용 양식은 첨부 선택사항)
      if (templateType != 'form' && !hasAttachment) {
        AppSnackBar.showError(context, message: '첨부파일을 선택해주세요');
        return;
      }

      // 온라인 양식 필수 필드 확인
      if (templateType != 'file' && _selectedTemplate!.formFields.isNotEmpty) {
        final missingLabel = DocumentFormFields.validateRequired(
          _selectedTemplate!.formFields,
          _formValues,
        );
        if (missingLabel != null) {
          AppSnackBar.showError(
            context,
            message: '\'$missingLabel\' 항목을 입력해주세요',
          );
          return;
        }
      }
    }

    // 결재선은 양식의 기본 결재선을 그대로 따른다. 비어 있으면 관리자 단일 승인(legacy).
    setState(() {
      if (asDraft) {
        _isSavingDraft = true;
      } else {
        _isSubmitting = true;
      }
    });

    void stopBusy() {
      if (!mounted) return;
      setState(() {
        _isSavingDraft = false;
        _isSubmitting = false;
      });
    }

    final authProvider = context.read<AuthProvider>();
    final approvalProvider = context.read<ApprovalProvider>();
    final currentUser = authProvider.currentUser!;
    final companyId = currentUser.company?.id ?? '1';
    final requesterId = currentUser.id;
    final requesterName = currentUser.name;

    // 새로 고른 파일이 없으면 임시저장에 붙어 있던 첨부를 그대로 다시 보낸다
    String? attachmentUrl = _keptAttachmentUrl;
    String? attachmentFileName = _keptAttachmentFileName;
    int? attachmentFileSize = _keptAttachmentFileSize;

    // 파일 업로드
    if (_selectedFile != null) {
      try {
        final uploadResponse = await ApiService().uploadApprovalFile(
          file: File(_selectedFile!.path),
        );

        if (uploadResponse['success'] == true) {
          attachmentUrl = uploadResponse['fileUrl'];
          attachmentFileName = _selectedFile!.name;
          attachmentFileSize = _selectedFile!.size;
          print('[ApprovalForm] 파일 업로드 성공: $attachmentUrl');
        } else {
          throw Exception(uploadResponse['error'] ?? '파일 업로드 실패');
        }
      } catch (e) {
        print('[ApprovalForm] 파일 업로드 에러: $e');
        if (mounted) {
          stopBusy();
          AppSnackBar.showError(context, message: '파일 업로드에 실패했습니다: $e');
        }
        return;
      }
    }

    final formData = templateType != 'file' && _formValues.isNotEmpty
        ? Map<String, dynamic>.from(_formValues)
        : null;
    final approvalLine = _approvalLine
        .map(
          (c) => c.toLineEntry(),
        )
        .toList();

    final draft = widget.draft;
    bool success;

    if (draft != null) {
      // 이미 임시저장된 문서 — 이어쓰기(PUT /draft) 또는 상신(POST /submit)
      try {
        if (asDraft) {
          await ApiService().updateApprovalDraft(
            approvalId: draft.id,
            templateId: _selectedTemplate!.id,
            title: _titleController.text.trim(),
            attachmentUrl: attachmentUrl,
            attachmentFileName: attachmentFileName,
            attachmentFileSize: attachmentFileSize,
            formData: formData,
            approvalLine: approvalLine,
          );
        } else {
          await ApiService().submitApprovalDraft(
            approvalId: draft.id,
            templateId: _selectedTemplate!.id,
            title: _titleController.text.trim(),
            attachmentUrl: attachmentUrl,
            attachmentFileName: attachmentFileName,
            attachmentFileSize: attachmentFileSize,
            formData: formData,
            approvalLine: approvalLine,
          );
        }
        await approvalProvider.loadMyApprovalRequests(
          requesterId: requesterId,
          refresh: true,
        );
        success = true;
      } catch (e) {
        print('[ApprovalForm] 임시저장 처리 실패: $e');
        approvalProvider.setError(e.toString());
        success = false;
      }
    } else {
      success = await approvalProvider.createApprovalRequest(
        companyId: companyId,
        requesterId: requesterId,
        requesterName: requesterName,
        templateId: _selectedTemplate!.id,
        title: _titleController.text.trim(),
        attachmentUrl: attachmentUrl,
        attachmentFileName: attachmentFileName,
        attachmentFileSize: attachmentFileSize,
        formData: formData,
        approvalLine: approvalLine,
        draft: asDraft,
      );
    }

    stopBusy();

    if (success && mounted) {
      AppSnackBar.showSuccess(
        context,
        message: asDraft ? '임시저장했습니다' : '결재 요청이 제출되었습니다',
      );
      Navigator.pop(context, true);
    } else if (mounted) {
      AppSnackBar.showError(
        context,
        message: approvalProvider.errorMessage.isNotEmpty
            ? approvalProvider.errorMessage
            : (asDraft ? '임시저장에 실패했습니다' : '결재 요청에 실패했습니다'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: AppSemanticColors.backgroundCanvas,
        appBar: CareVAppBar(title: _isEditingDraft ? '임시저장 이어쓰기' : '결재 요청'),
        body: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screenGutter,
              AppSpacing.space3,
              AppSpacing.screenGutter,
              AppSpacing.space6 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 새 기안을 처음 열었을 때만: 이전에 올린 기안으로 시작하는 길
                if (!_isEditingDraft &&
                    _selectedTemplate == null &&
                    _titleController.text.isEmpty &&
                    _reusableApprovals().isNotEmpty) ...[
                  // 제목 아래 한 줄 링크 — 큰 카드로 두면 폼의 첫 항목처럼 보인다
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: InkWell(
                      onTap: _openPreviousPicker,
                      borderRadius: BorderRadius.circular(
                        AppBorderRadius.control,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: AppSpacing.minTouchTarget,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.space1,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.history,
                                size: 18,
                                color:
                                    AppSemanticColors.interactivePrimaryDefault,
                              ),
                              const SizedBox(width: AppSpacing.space1_5),
                              Flexible(
                                child: Text(
                                  '이전 기안에서 불러오기',
                                  style: AppTypography.titleSmall.copyWith(
                                    color: AppSemanticColors
                                        .interactivePrimaryDefault,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space2),
                ],

                // 결재 양식 — B안: 항목마다 흰 카드 하나(제목 + 회색 채움 칸)
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSectionHeader(
                        '결재 양식',
                        Icons.description_outlined,
                        isRequired: true,
                      ),
                      const SizedBox(height: AppSpacing.space3),
                      Consumer<ApprovalProvider>(
                        builder: (context, approvalProvider, child) {
                          if (_isLoadingTemplates) {
                            return Padding(
                              padding: const EdgeInsets.all(AppSpacing.space4),
                              child: Center(
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      AppSemanticColors.textTertiary,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }

                          final templates = approvalProvider.activeTemplates;

                          if (templates.isEmpty) {
                            return Container(
                              padding: const EdgeInsets.all(AppSpacing.space4),
                              decoration: BoxDecoration(
                                color: AppSemanticColors.fillDefault,
                                borderRadius: BorderRadius.circular(
                                  AppBorderRadius.control,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '사용 가능한 결재 양식이 없습니다',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodyMedium.copyWith(
                                    color: AppSemanticColors.textTertiary,
                                  ),
                                ),
                              ),
                            );
                          }

                          // 탭하면 양식 카드 목록 → 미리보기(문서 모양/첨부 원본) 순으로 이동한다.
                          // 미리보기에서 내용을 직접 확인한 뒤에야 양식을 선택하게 되므로,
                          // "눌러도 어떤 문서인지 알 수 없다"는 문제를 해소한다.
                          return Material(
                            color: AppSemanticColors.fillDefault,
                            borderRadius: BorderRadius.circular(
                              AppBorderRadius.control,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _openTemplatePicker(templates),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 56,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    AppSpacing.space4,
                                    AppSpacing.space3,
                                    AppSpacing.space2,
                                    AppSpacing.space3,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: _selectedTemplate == null
                                            ? Text(
                                                '결재 양식을 선택하세요',
                                                style: AppTypography.bodyMedium
                                                    .copyWith(
                                                      color: AppSemanticColors
                                                          .textTertiary,
                                                    ),
                                              )
                                            : Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    _selectedTemplate!.name,
                                                    style: AppTypography
                                                        .titleMedium
                                                        .copyWith(
                                                          color:
                                                              AppSemanticColors
                                                                  .textPrimary,
                                                        ),
                                                  ),
                                                  if (_selectedTemplate!
                                                              .description !=
                                                          null &&
                                                      _selectedTemplate!
                                                          .description!
                                                          .isNotEmpty)
                                                    Text(
                                                      _selectedTemplate!
                                                          .description!,
                                                      style: AppTypography
                                                          .bodySmall
                                                          .copyWith(
                                                            color: AppSemanticColors
                                                                .textSecondary,
                                                          ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                ],
                                              ),
                                      ),
                                      const SizedBox(width: AppSpacing.space2),
                                      Text(
                                        _selectedTemplate == null
                                            ? '양식 둘러보기'
                                            : '변경',
                                        style: AppTypography.titleSmall
                                            .copyWith(
                                              color: AppSemanticColors
                                                  .interactivePrimaryDefault,
                                            ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        color: AppSemanticColors.textTertiary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      if (_canWriteTemplateOnWeb) ...[
                        const SizedBox(height: AppSpacing.space3),
                        SizedBox(
                          width: double.infinity,
                          child: SeedButton(
                            label: '양식 문서 바로 작성하기',
                            variant: SeedButtonVariant.brandWeak,
                            prefixIcon: Icons.edit_document,
                            onPressed: _writeTemplateOnWeb,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.cardGap),

                // 제목 입력
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSectionHeader(
                        '결재 제목',
                        Icons.title,
                        isRequired: true,
                      ),
                      const SizedBox(height: AppSpacing.space3),
                      SeedTextField(
                        label: '결재 제목',
                        showLabel: false,
                        controller: _titleController,
                        placeholder: '결재 제목을 입력하세요',
                        size: SeedTextFieldSize.large,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return '결재 제목을 입력해주세요';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),

                // 결재선 — 양식에 정의된 기본 결재선을 따른다 (기안자가 임의 지정하지 않음)
                if (_approvalLine.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.cardGap),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '결재선 (양식에 지정됨)',
                          style: AppTypography.titleSmall.copyWith(
                            color: AppSemanticColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.space2),
                        Text(
                          _approvalLine
                              .asMap()
                              .entries
                              .map(
                                (e) =>
                                    '${e.key + 1}. ${e.value.name}${e.value.position != null ? ' (${e.value.position})' : ''}',
                              )
                              .join(' → '),
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppSemanticColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // 온라인 양식 (form/hybrid 타입)
                if (_selectedTemplate != null &&
                    _selectedTemplate!.templateType != 'file' &&
                    _selectedTemplate!.formFields.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.cardGap),
                  // 공문형 입력 — formSchema의 행/열·섹션 구조를 문서 표 레이아웃 위에서
                  // 그대로 입력한다(웹 FormRenderer documentFrame과 동일 규칙, 모바일 반응형).
                  // 칸 묶음이 스스로 흰 카드를 그리므로 제목도 그 카드 안에 넣는다.
                  DocumentFormFields(
                    fields: _selectedTemplate!.formFields,
                    values: _formValues,
                    header: _buildSectionHeader(
                      '온라인 양식 작성',
                      Icons.edit_note,
                      isRequired: true,
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.cardGap),

                // 첨부파일 (온라인 폼 전용 양식은 선택사항)
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSectionHeader(
                        '첨부파일',
                        Icons.attach_file,
                        isRequired: _selectedTemplate?.templateType != 'form',
                      ),
                      const SizedBox(height: AppSpacing.space3),
                      if (_selectedFile != null)
                        _buildFileRow(
                          icon: _getFileIcon(_selectedFile!.name),
                          name: _selectedFile!.name,
                          meta: _formatFileSize(_selectedFile!.size),
                          trailing: [
                            IconButton(
                              tooltip: '선택한 파일 제거',
                              onPressed: _removeFile,
                              icon: Icon(
                                Icons.close,
                                color: AppSemanticColors.statusErrorIcon,
                              ),
                            ),
                          ],
                        )
                      // 임시저장에 이미 붙어 있던 첨부 — 새로 고르면 이 자리를 대체한다
                      else if (_keptAttachmentFileName != null)
                        _buildFileRow(
                          icon: _getFileIcon(_keptAttachmentFileName!),
                          name: _keptAttachmentFileName!,
                          meta: _keptAttachmentFileSize != null
                              ? '${_formatFileSize(_keptAttachmentFileSize!)} · 저장된 첨부'
                              : '저장된 첨부',
                          muted: true,
                          trailing: [
                            TextButton(
                              onPressed: _showFilePickOptions,
                              child: const Text('변경'),
                            ),
                            IconButton(
                              tooltip: '첨부 제거',
                              onPressed: _removeFile,
                              icon: Icon(
                                Icons.close,
                                color: AppSemanticColors.statusErrorIcon,
                              ),
                            ),
                          ],
                        )
                      else
                        Material(
                          color: AppSemanticColors.fillDefault,
                          borderRadius: BorderRadius.circular(
                            AppBorderRadius.control,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _showFilePickOptions,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.space5),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: AppSpacing.space14,
                                    height: AppSpacing.space14,
                                    decoration: const BoxDecoration(
                                      color: AppSemanticColors.brandWeak,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.cloud_upload_outlined,
                                      size: 26,
                                      color: AppSemanticColors.brandDefault,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.space3),
                                  Text(
                                    '파일을 선택하세요',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.titleMedium.copyWith(
                                      color: AppSemanticColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.space1),
                                  Text(
                                    'PDF, DOC, XLS, JPG, PNG (최대 10MB)',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.bodySmall.copyWith(
                                      color: AppSemanticColors.textTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.space6),

                // 임시저장 / 제출 버튼 — 웹과 같이 상신 전에 저장해 둘 수 있다
                SizedBox(
                  width: double.infinity,
                  child: SeedButton(
                    label: '임시저장',
                    // 회색 바탕 위라 회색 단추는 묻힌다 — 옅은 틸 보조 단추
                    variant: SeedButtonVariant.brandWeak,
                    size: SeedButtonSize.large,
                    isLoading: _isSavingDraft,
                    isDisabled: _isSubmitting || _isSavingDraft,
                    onPressed: _saveDraft,
                  ),
                ),

                const SizedBox(height: AppSpacing.space3),

                SizedBox(
                  width: double.infinity,
                  child: SeedButton(
                    label: _isEditingDraft ? '상신하기' : '결재 요청',
                    variant: SeedButtonVariant.brandSolid,
                    size: SeedButtonSize.large,
                    isLoading: _isSubmitting,
                    isDisabled: _isSubmitting || _isSavingDraft,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 첨부 한 줄 — 회색 채움 칸 안에 옅은 틸 둥근 아이콘 40 + 파일 이름 14 + 크기 12 + 뒤 단추.
  /// [muted]는 임시저장에 붙어 있던 첨부(회색 아이콘).
  Widget _buildFileRow({
    required IconData icon,
    required String name,
    required String meta,
    required List<Widget> trailing,
    bool muted = false,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space3,
        AppSpacing.space2,
        AppSpacing.space1,
        AppSpacing.space2,
      ),
      constraints: const BoxConstraints(minHeight: AppSpacing.listRowMinHeight),
      decoration: BoxDecoration(
        color: AppSemanticColors.fillDefault,
        borderRadius: BorderRadius.circular(AppBorderRadius.control),
      ),
      child: Row(
        children: [
          Container(
            width: AppSpacing.iconCircle,
            height: AppSpacing.iconCircle,
            decoration: BoxDecoration(
              color: muted
                  ? AppSemanticColors.surfaceCard
                  : AppSemanticColors.brandWeak,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 22,
              color: muted
                  ? AppSemanticColors.textSecondary
                  : AppSemanticColors.brandWeakForeground,
            ),
          ),
          const SizedBox(width: AppSpacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppSemanticColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  meta,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppSemanticColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          ...trailing,
        ],
      ),
    );
  }

  /// 항목 제목 — 아이콘 타일 없이 글자만(titleSmall). 필수 표시는 같은 크기의 빨간 별.
  Widget _buildSectionHeader(
    String title,
    IconData icon, {
    required bool isRequired,
  }) {
    return Row(
      children: [
        Flexible(
          child: Text(
            title,
            style: AppTypography.titleSmall.copyWith(
              color: AppSemanticColors.textPrimary,
            ),
          ),
        ),
        if (isRequired) ...[
          const SizedBox(width: AppSpacing.space1),
          Text(
            '*',
            style: AppTypography.titleSmall.copyWith(
              color: AppSemanticColors.statusErrorIcon,
            ),
          ),
        ],
      ],
    );
  }

  IconData _getFileIcon(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();
    switch (extension) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'doc':
      case 'docx':
        return Icons.description;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
        return Icons.image;
      default:
        return Icons.insert_drive_file;
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    } else {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
  }
}
