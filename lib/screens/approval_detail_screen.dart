import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import '../providers/approval_provider.dart';
import '../providers/auth_provider.dart';
import '../models/approval.dart';
import '../services/storage_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../services/api_service.dart';
import '../theme/app_lines.dart';
import '../widgets/approval/approval_line_stepper.dart';
import '../widgets/approval/doc_body_view.dart';
import '../widgets/approval/approval_skeletons.dart';
import '../widgets/approval/approval_status_badge.dart';
import '../widgets/approval/official_document_view.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_tag.dart';
import '../widgets/common/carev_app_bar.dart';
import '../utils/korean_keep_all.dart';
import '../widgets/common/app_snackbar.dart';
import '../utils/document_open.dart';
import '../widgets/seed/seed_button.dart';
import 'approval_form_screen.dart';
import 'approval_detail_loader_screen.dart';
import '../widgets/approval/approval_flow_cards.dart';
import 'hwp_editor_screen.dart';
import '../widgets/common/member_avatar.dart';

class ApprovalDetailScreen extends StatefulWidget {
  final ApprovalRequest approval;

  const ApprovalDetailScreen({super.key, required this.approval});

  @override
  State<ApprovalDetailScreen> createState() => _ApprovalDetailScreenState();
}

class _ApprovalDetailScreenState extends State<ApprovalDetailScreen> {
  late ApprovalRequest _approval;
  ApprovalTemplate? _template; // 공문 본문 라벨 해석용
  // 양식 조회가 끝났는지(성공·실패 모두). 끝나기 전에 공문을 그리면 라벨 대신
  // 'quantity'·'item-name' 같은 필드 키가 잠깐 비쳤다.
  bool _templateSettled = false;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    _approval = widget.approval;
    // 빌드 완료 후 로드하여 setState during build 에러 방지
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDetail();
      // 목록에서 받은 양식 번호로 곧바로 양식도 불러온다 — 상세 조회를 기다렸다가 부르면 그만큼 늦다
      _loadTemplate();
    });
  }

  Future<void> _loadDetail() async {
    final approvalProvider = context.read<ApprovalProvider>();
    final detail = await approvalProvider.loadApprovalDetail(
      approvalId: _approval.id,
    );
    if (!mounted) return;

    if (detail == null) {
      // 목록에서 눌러 들어온 뒤 그새 웹에서 삭제·처리됐을 수 있다 — 죽은 문서를
      // 계속 띄워두고 승인/반려 버튼을 살려두면 눌렀을 때 서버 오류만 만난다
      // (2026-09-22 운영 사고: 삭제된 결재 777에서 반려 시도가 500으로 실패).
      if (approvalProvider.errorMessage ==
          ApprovalProvider.goneDocumentMessage) {
        AppSnackBar.showWarning(
          context,
          message: ApprovalProvider.goneDocumentMessage,
        );
        Navigator.of(context).pop(true); // true: 호출한 목록 화면도 새로고침하라는 신호
      }
      return;
    }

    final templateChanged = detail.templateId != _approval.templateId;
    setState(() {
      _approval = detail;
      // 알림에서 들어오면 목록 정보 없이 번호만 있어 양식 번호가 비어 있다 — 새로 받을 때까지 다시 가린다
      if (templateChanged) _templateSettled = false;
    });
    if (templateChanged) _loadTemplate();
  }

  Future<void> _loadTemplate() async {
    if (_approval.templateId <= 0) {
      if (mounted) setState(() => _templateSettled = true);
      return;
    }
    try {
      final response = await ApiService().getApprovalTemplateDetail(
        templateId: _approval.templateId,
      );
      final raw = response['template'] ?? response;
      if (raw is Map && mounted) {
        setState(() {
          _template = ApprovalTemplate.fromJson(Map<String, dynamic>.from(raw));
        });
      }
    } catch (e) {
      debugPrint('양식 정보 로드 실패(공문 라벨 없이 표시): $e');
    } finally {
      if (mounted) setState(() => _templateSettled = true);
    }
  }

  /// 이 임시저장이 내가 쓰던 문서인지. 서버도 기안자 본인만 이어쓰게 막지만
  /// (ApprovalRequestService.requireOwnDraft) 버튼을 헛되이 보여주지 않는다.
  bool get _isMyDraft {
    if (_approval.status != ApprovalStatus.draft) return false;
    final currentUser = context.read<AuthProvider>().currentUser;
    if (currentUser == null) return false;
    final myId = currentUser.id;
    final requesterId = _approval.requesterId;
    return requesterId == myId || requesterId == 'admin_$myId';
  }

  /// 임시저장 이어쓰기 — 작성 화면을 그대로 다시 열고, 거기서 저장/상신한다
  Future<void> _continueDraft() async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ApprovalFormScreen(draft: _approval)),
    );

    if (updated == true && mounted) {
      // 상신됐다면 이 화면의 상태도 바뀌므로 목록까지 갱신되게 돌려보낸다
      Navigator.pop(context, true);
    }
  }

  Future<void> _deleteApproval() async {
    // ID가 유효하지 않으면 삭제 불가
    if (_approval.id <= 0) {
      AppSnackBar.showError(
        context,
        message: '결재 요청 정보가 올바르지 않습니다. 다시 시도해주세요.',
      );
      return;
    }

    // 파괴적 액션(삭제) 확인 다이얼로그
    final confirmed = await AppDialog.showConfirm(
      context,
      title: '결재 요청 삭제',
      message: '이 결재 요청을 삭제하시겠습니까?\n삭제된 요청은 복구할 수 없습니다.',
      confirmText: '삭제',
      cancelText: '취소',
      confirmVariant: SeedButtonVariant.critical,
    );

    if (confirmed == true && mounted) {
      setState(() => _isDeleting = true);

      final approvalProvider = context.read<ApprovalProvider>();
      final authProvider = context.read<AuthProvider>();
      final companyId = authProvider.currentUser?.company?.id?.toString() ?? '';
      final success = await approvalProvider.deleteApprovalRequest(
        approvalId: _approval.id,
        companyId: companyId,
      );

      setState(() => _isDeleting = false);

      if (success && mounted) {
        // 삭제는 되돌릴 수 없는 행위지만, 이 알림은 정상 완료 통보이지 오류가 아니다 — 빨강 금지
        AppSnackBar.showInfo(context, message: '결재 요청이 삭제되었습니다');
        Navigator.pop(context, true);
      }
    }
  }

  bool _isDownloading = false;
  double _downloadProgress = 0;

  /// 첨부파일이 웹 에디터로 열 수 있는 HWP/HWPX 문서인지
  bool get _isHwpAttachment {
    final name = _approval.attachmentFileName?.toLowerCase();
    if (name == null || _approval.attachmentUrl == null) return false;
    return name.endsWith('.hwp') || name.endsWith('.hwpx');
  }

  void _openHwpPreview() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HwpEditorScreen(
          filePath: _approval.attachmentUrl!,
          fileName: _approval.attachmentFileName!,
        ),
      ),
    );
  }

  /// 첨부를 누르면 앱 안에서 바로 보여준다.
  /// 한글·워드·엑셀·슬라이드·글자 파일은 뷰어로 열고, 그 밖(pdf 등)만 기기 앱에 넘긴다.
  /// 예전에는 무조건 내려받아 기기 앱에 넘겨서, 한글 업무일지 같은 건 아무것도 열리지 않았다.
  Future<void> _openAttachment() async {
    if (_approval.attachmentUrl == null || _isDownloading) return;

    await openServerDocument(
      context,
      filePath: _approval.attachmentUrl,
      fileName: _approval.attachmentFileName ?? 'attachment',
      onDownloadFallback: _downloadAndOpenWithSystemApp,
    );
  }

  Future<void> _downloadAndOpenWithSystemApp() async {
    if (_approval.attachmentUrl == null || _isDownloading) return;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
    });

    try {
      // 인증 토큰 가져오기
      final token = StorageService().getToken();

      if (token == null) {
        _showErrorSnackBar('인증 정보가 없습니다. 다시 로그인해주세요.');
        setState(() => _isDownloading = false);
        return;
      }

      // 다운로드 URL 구성 (Uri 클래스 사용)
      final queryParams = <String, String>{'path': _approval.attachmentUrl!};
      if (_approval.attachmentFileName != null) {
        queryParams['fileName'] = _approval.attachmentFileName!;
      }

      final downloadUri = Uri.https(
        'silverithm.site',
        '/api/v1/files/download',
        queryParams,
      );

      print('[Approval] 첨부파일 다운로드 시작: $downloadUri');
      print('[Approval] path 파라미터: ${_approval.attachmentUrl}');

      // 임시 디렉토리에 저장
      final dir = await getTemporaryDirectory();
      final fileName = _approval.attachmentFileName ?? 'attachment';
      final filePath = '${dir.path}/$fileName';

      // Dio로 파일 다운로드 (Authorization 헤더 포함)
      final dio = Dio();
      await dio.download(
        downloadUri.toString(),
        filePath,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
        onReceiveProgress: (received, total) {
          if (total != -1 && mounted) {
            setState(() {
              _downloadProgress = received / total;
            });
          }
        },
      );

      print('[Approval] 다운로드 완료: $filePath');

      if (mounted) {
        setState(() {
          _isDownloading = false;
        });

        // 파일 열기
        final result = await OpenFilex.open(filePath);
        if (result.type != ResultType.done) {
          _showErrorSnackBar('파일을 열 수 없습니다: ${result.message}');
        }
      }
    } catch (e) {
      print('[Approval] 다운로드 에러: $e');
      if (mounted) {
        setState(() {
          _isDownloading = false;
        });

        String errorMessage = '파일 다운로드 중 오류가 발생했습니다';
        if (e is DioException) {
          final statusCode = e.response?.statusCode;
          if (statusCode == 404) {
            errorMessage = '파일을 찾을 수 없습니다. 서버에 파일이 존재하지 않습니다.';
          } else if (statusCode == 403) {
            errorMessage = '파일 접근 권한이 없습니다. 다시 로그인해주세요.';
          } else if (statusCode == 401) {
            errorMessage = '인증이 만료되었습니다. 다시 로그인해주세요.';
          }
        }
        _showErrorSnackBar(errorMessage);
      }
    }
  }

  void _showErrorSnackBar(String message) {
    AppSnackBar.showError(context, message: message);
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('yyyy년 MM월 dd일 HH:mm');
    final isApproved = _approval.status == ApprovalStatus.approved;

    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: CareVAppBar(
        title: '결재 상세',
        actions: [
          if (_approval.status == ApprovalStatus.pending)
            Container(
              margin: const EdgeInsets.only(right: AppSpacing.space2),
              child: IconButton(
                tooltip: '결재 삭제',
                icon: _isDeleting
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            AppSemanticColors.headerForeground,
                          ),
                        ),
                      )
                    : Icon(
                        Icons.delete_outline,
                        color: AppSemanticColors.headerForeground,
                      ),
                onPressed: _isDeleting ? null : _deleteApproval,
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screenGutter,
          AppSpacing.space3,
          AppSpacing.screenGutter,
          AppSpacing.space6 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 상태 카드 — B안: 테두리 없는 흰 카드, 제목 18 + 상태 알약, 아래는 이름표·값 두 줄 칸
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          _approval.title,
                          style: AppTypography.heading5.copyWith(
                            color: AppSemanticColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.space2),
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacing.space0_5,
                        ),
                        child: ApprovalStatusBadge(status: _approval.status),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.space4),
                  _buildPersonRow(
                    '요청자',
                    _approval.requesterName,
                    id: _approval.requesterId,
                  ),
                  const SizedBox(height: AppSpacing.space2_5),
                  _buildInfoRow(
                    Icons.access_time,
                    '요청일시',
                    dateFormat.format(_approval.createdAt),
                  ),
                  // 열람 대상 — 직책·개인 단위로 문서를 볼 수 있게 지정된 사람들 (웹과 동일)
                  if (_approval.viewers.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.space2_5),
                    _buildInfoRow(
                      Icons.visibility_outlined,
                      '열람 대상',
                      _approval.viewers.map((v) => v.viewerName).join(', '),
                    ),
                  ],
                  // 결재 단계 — 예전 '결재 차례 김관리 (1/2 승인)' 한 줄을 단계 동그라미로(크로박스 단계 표시)
                  if (_approval.approvalLine.isNotEmpty &&
                      _approval.status != ApprovalStatus.draft) ...[
                    const SizedBox(height: AppSpacing.space4),
                    const AppRowDivider(),
                    const SizedBox(height: AppSpacing.space4),
                    ApprovalLineStepper(
                      requesterId: _approval.requesterId,
                      requesterName: _approval.requesterName,
                      requestedAt: _approval.createdAt,
                      steps: _approval.approvalLine,
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.cardGap),

            // 임시저장 안내 — 기안자 본인이면 이어쓰기·상신까지 여기서 한다 (웹과 동일)
            if (_approval.status == ApprovalStatus.draft) ...[
              AppCard(
                backgroundColor: AppSemanticColors.statusInfoBackground,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.space0_5),
                      child: Icon(
                        Icons.info_outline,
                        size: 22,
                        color: AppSemanticColors.statusInfoIcon,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.space2_5),
                    Expanded(
                      child: Text(
                        _isMyDraft
                            ? '이 문서는 아직 상신되지 않은 임시저장 상태입니다. 이어서 작성한 뒤 상신할 수 있습니다.'
                            : '이 문서는 아직 상신되지 않은 임시저장 상태입니다.',
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppSemanticColors.statusInfoText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_isMyDraft) ...[
                const SizedBox(height: AppSpacing.space3),
                SizedBox(
                  width: double.infinity,
                  child: SeedButton(
                    label: '이어서 작성하기',
                    variant: SeedButtonVariant.brandSolid,
                    size: SeedButtonSize.large,
                    prefixIcon: Icons.edit_outlined,
                    onPressed: _continueDraft,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.cardGap),
            ],

            // 공람으로 받은 문서
            if (_approval.circulatedFromName != null) ...[
              CirculationNotice(fromName: _approval.circulatedFromName!),
              const SizedBox(height: AppSpacing.cardGap),
            ],

            // 문서형 — 구버전 앱이면 서버가 본문을 가렸다: 안내 카드만(승인·반려 단추도 없다)
            if (_approval.isDocBlocked) ...[
              DocBlockedCard(message: _approval.docBlockedMessage!),
              const SizedBox(height: AppSpacing.cardGap),
            ]
            // 문서형 — 읽기 전용 웹뷰(웹과 같은 엔진이라 표·칸·사진이 같은 모양)
            else if (_approval.docHtml != null) ...[
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.space2),
                child: DocBodyView(
                  html: _approval.docHtml!,
                  orientation:
                      _approval.docOrientationOverride ??
                      _template?.docOrientation ??
                      'portrait',
                ),
              ),
              const SizedBox(height: AppSpacing.cardGap),
            ]
            // 문서형 양식인데 본문이 오지 않았다 — 뼈대만 계속 보이지 않게 안내하고 다시 불러오게
            else if (_template?.isDoc == true) ...[
              AppCard(child: DocLoadFailedCard(onRetry: _loadDetail)),
              const SizedBox(height: AppSpacing.cardGap),
            ]
            // 공문(표준 기안문) 뷰 — 흰 카드 위에 종이 한 장(종이 테두리·표 선은 문서의 일부라 그대로).
            // 양식을 받기 전에는 자리만 잡아 둔다
            else ...[
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.space3),
                child: _templateSettled
                    ? OfficialDocumentView(
                        approval: _approval,
                        template: _template,
                        companyName:
                            context
                                .read<AuthProvider>()
                                .currentUser
                                ?.company
                                ?.name ??
                            '',
                      )
                    // 양식을 받는 동안 — 공문 한 장 모양 뼈대(제목·기안 정보 표·본문 줄)
                    : const ApprovalDocumentSkeleton(),
              ),

              const SizedBox(height: AppSpacing.cardGap),
            ],

            // 관련 문서 — 읽기 전용(연결은 웹에서)
            if (_approval.links.isNotEmpty) ...[
              RelatedLinksCard(
                links: _approval.links,
                onOpen: (l) => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ApprovalDetailLoaderScreen(approvalId: l.id),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.cardGap),
            ],

            // 첨부파일 카드
            if (_approval.attachmentFileName != null) ...[
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '첨부파일',
                        style: AppTypography.heading6.copyWith(
                          color: AppSemanticColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space3),
                    Material(
                      color: AppSemanticColors.fillDefault,
                      borderRadius: BorderRadius.circular(
                        AppBorderRadius.control,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _isDownloading ? null : _openAttachment,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: AppSpacing.listRowMinHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.space3,
                              vertical: AppSpacing.space3,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: AppSpacing.iconCircle,
                                  height: AppSpacing.iconCircle,
                                  decoration: const BoxDecoration(
                                    color: AppSemanticColors.brandWeak,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _getFileIcon(_approval.attachmentFileName!),
                                    size: 22,
                                    color:
                                        AppSemanticColors.brandWeakForeground,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.space3),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _approval.attachmentFileName!,
                                        style: AppTypography.bodyMedium
                                            .copyWith(
                                              color: AppSemanticColors.textLink,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (_isDownloading)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 4,
                                          ),
                                          child: LinearProgressIndicator(
                                            value: _downloadProgress,
                                            backgroundColor:
                                                AppSemanticColors.borderDefault,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  AppSemanticColors
                                                      .interactivePrimaryDefault,
                                                ),
                                          ),
                                        )
                                      else if (_approval.attachmentFileSize !=
                                          null)
                                        Text(
                                          _formatFileSize(
                                            _approval.attachmentFileSize!,
                                          ),
                                          style: AppTypography.bodySmall
                                              .copyWith(
                                                color: AppSemanticColors
                                                    .textTertiary,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.space2),
                                if (_isDownloading)
                                  SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        AppSemanticColors
                                            .interactivePrimaryDefault,
                                      ),
                                    ),
                                  )
                                else
                                  Icon(
                                    Icons.download_outlined,
                                    color: AppSemanticColors
                                        .interactivePrimaryDefault,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_isHwpAttachment) ...[
                      const SizedBox(height: AppSpacing.space3),
                      SizedBox(
                        width: double.infinity,
                        child: SeedButton(
                          label: '문서 미리보기',
                          variant: SeedButtonVariant.neutralWeak,
                          prefixIcon: Icons.visibility_outlined,
                          onPressed: _openHwpPreview,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.cardGap),
            ],

            // 결재 의견 — 단계별 승인 의견(시안 390-11-B-ap-detail). 단계·이름은 작은 회색, 의견은 진한 본문.
            if (_approval.approvalLine.any(
              (s) => (s.comment ?? '').trim().isNotEmpty,
            )) ...[
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '결재 의견',
                        style: AppTypography.heading6.copyWith(
                          color: AppSemanticColors.textPrimary,
                        ),
                      ),
                    ),
                    for (final step in _approval.approvalLine)
                      if ((step.comment ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.space3),
                        // 의견 쓴 사람 사진 + '검토 · 김관리'
                        Row(
                          children: [
                            MemberAvatar.ref(
                              name: step.approverName,
                              id: step.approverId,
                              type: step.approverType,
                              size: 22,
                            ),
                            const SizedBox(width: AppSpacing.space2),
                            Expanded(
                              child: Text(
                                '${step.roleText} · ${step.approverName}',
                                style: AppTypography.bodySmall.copyWith(
                                  color: AppSemanticColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.space1),
                        Text(
                          keepAll(step.comment!.trim()),
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppSemanticColors.textPrimary,
                          ),
                        ),
                      ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.cardGap),
            ],

            // 처리 정보 카드 — 제목 16 + 상태 알약(색 뜻 그대로)
            if (_approval.processedAt != null) ...[
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.space2,
                      runSpacing: AppSpacing.space1,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            '처리 정보',
                            style: AppTypography.heading6.copyWith(
                              color: AppSemanticColors.textPrimary,
                            ),
                          ),
                        ),
                        AppTag(
                          label: isApproved ? '승인' : '반려',
                          tone: isApproved
                              ? AppTagTone.success
                              : AppTagTone.error,
                          icon: isApproved
                              ? Icons.check_circle_outline
                              : Icons.cancel_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.space3),
                    if (_approval.processedByName == null)
                      _buildInfoRow(Icons.person_outline, '처리자', '-')
                    else
                      _buildPersonRow(
                        '처리자',
                        _approval.processedByName!,
                        id: _approval.processedBy,
                      ),
                    const SizedBox(height: AppSpacing.space2_5),
                    _buildInfoRow(
                      Icons.access_time,
                      '처리일시',
                      dateFormat.format(_approval.processedAt!),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.cardGap),
            ],

            // 반려 사유
            if (_approval.rejectReason != null &&
                _approval.status == ApprovalStatus.rejected) ...[
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '반려 사유',
                        style: AppTypography.heading6.copyWith(
                          color: AppSemanticColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space3),
                    Text(
                      keepAll(_approval.rejectReason!),
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppSemanticColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 이름표·값 두 칸 줄(시안 상세 카드). 이름표 칸은 글자 크기를 따라 넓어져
  /// 글자를 크게 해도 '요청일시'가 두 줄로 꺾이지 않는다. [icon]은 예전 호출 호환용.
  Widget _buildInfoRow(IconData icon, String label, String value) {
    final labelWidth = MediaQuery.textScalerOf(context).scale(84);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(
            label,
            style: AppTypography.bodyMedium.copyWith(
              color: AppSemanticColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.space2),
        Expanded(
          child: Text(
            value,
            style: AppTypography.bodyMedium.copyWith(
              color: AppSemanticColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  /// 사람 한 명을 보이는 이름표·값 줄 — 값 앞에 그 사람 사진(2026-11-16).
  Widget _buildPersonRow(String label, String name, {String? id}) {
    final labelWidth = MediaQuery.textScalerOf(context).scale(84);
    return Row(
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(
            label,
            style: AppTypography.bodyMedium.copyWith(
              color: AppSemanticColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.space2),
        MemberAvatar.ref(name: name, id: id, size: 24),
        const SizedBox(width: AppSpacing.space2),
        Expanded(
          child: Text(
            name,
            style: AppTypography.bodyMedium.copyWith(
              color: AppSemanticColors.textPrimary,
            ),
          ),
        ),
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
