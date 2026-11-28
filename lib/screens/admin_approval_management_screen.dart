import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:dio/dio.dart' as dio;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../providers/approval_provider.dart';
import '../providers/auth_provider.dart';
import '../models/approval.dart';
import '../theme/app_colors.dart';
import '../theme/app_lines.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/admin_utils.dart';
import '../utils/app_haptics.dart';
import '../utils/approval_list_filter.dart';
import '../utils/korean_keep_all.dart';
import '../utils/permissions.dart';
import '../widgets/approval/signature_confirm_sheet.dart';
import '../widgets/approval/approval_status_badge.dart';
import '../widgets/common/app_action_sheet.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_list_entrance.dart';
import '../widgets/common/app_refresh.dart';
import '../widgets/common/app_skeleton.dart';
import '../widgets/common/app_tag.dart';
import '../widgets/common/app_snackbar.dart';
import '../widgets/seed/seed_button.dart';
import '../utils/document_open.dart';
import 'approval_detail_screen.dart';
import '../widgets/seed/seed_chip.dart';
import '../widgets/seed/seed_text_field.dart';
import '../widgets/common/member_avatar.dart';

class AdminApprovalManagementScreen extends StatefulWidget {
  const AdminApprovalManagementScreen({super.key});

  @override
  State<AdminApprovalManagementScreen> createState() =>
      _AdminApprovalManagementScreenState();
}

class _AdminApprovalManagementScreenState
    extends State<AdminApprovalManagementScreen> {
  bool _isLoading = false;
  String _statusFilter = 'pending';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  /// 양식 거르기(null = 전체). 받은 결재함 안에서만 거른다 — 서버로 보내 목록 자체를 좁히면
  /// 같은 목록으로 세는 '내 차례' 배지(홈·하단 탭)까지 그 양식만 세게 된다.
  int? _templateFilter;

  // 선택 관리
  Set<int> _selectedRequests = {};
  bool _isSelectMode = false;
  bool _isBulkProcessing = false;

  @override
  void initState() {
    super.initState();
    // 빌드 완료 후 데이터 로드 (setState during build 방지)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 첨부를 누르면 앱 안에서 바로 보여준다.
  /// 한글·워드·엑셀·슬라이드·글자 파일은 뷰어로, 그 밖(pdf 등)만 기기 앱에 넘긴다.
  Future<void> _openAttachment(String? url, String fileName) async {
    await openServerDocument(
      context,
      filePath: url,
      fileName: fileName,
      onDownloadFallback: () => _downloadAndOpenFile(url, fileName),
    );
  }

  // 파일 다운로드 및 열기
  Future<void> _downloadAndOpenFile(String? url, String fileName) async {
    print('[Download] 원본 URL: $url');
    print('[Download] 파일명: $fileName');

    if (url == null || url.isEmpty) {
      AppSnackBar.showError(context, message: '파일 URL이 없습니다');
      return;
    }

    // 상대 경로인 경우 baseUrl 추가
    String fullUrl = url;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      // /로 시작하지 않으면 / 추가
      if (!url.startsWith('/')) {
        fullUrl = 'https://silverithm.site/$url';
      } else {
        fullUrl = 'https://silverithm.site$url';
      }
    }

    print('[Download] 최종 URL: $fullUrl');

    // 다운로드 진행 표시
    AppDialog.showCustom(
      context,
      barrierDismissible: false,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: AppSpacing.space4),
            Expanded(
              child: Text(
                '다운로드 중...\n$fileName',
                style: AppTypography.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );

    try {
      // 저장 경로 설정
      final directory = await getApplicationDocumentsDirectory();
      final filePath = '${directory.path}/$fileName';

      // 파일 다운로드
      final dioClient = dio.Dio();
      await dioClient.download(fullUrl, filePath);

      // 다이얼로그 닫기
      if (mounted) Navigator.pop(context);

      // 파일 열기
      final result = await OpenFilex.open(filePath);

      if (result.type != ResultType.done && mounted) {
        AppSnackBar.showError(
          context,
          message: '파일을 열 수 없습니다: ${result.message}',
        );
      }
    } catch (e) {
      // 다이얼로그 닫기
      if (mounted) Navigator.pop(context);

      if (mounted) {
        AppSnackBar.showError(context, message: '다운로드 실패: $e');
      }
    }
  }

  /// [viaPull] — 당겨서 새로고침이면 당김 표시가 이미 돌고 있으니 화면을 스피너로 바꾸지 않는다
  Future<void> _loadData({bool viaPull = false}) async {
    if (!viaPull) setState(() => _isLoading = true);

    try {
      final authProvider = context.read<AuthProvider>();
      final approvalProvider = context.read<ApprovalProvider>();

      final companyId = authProvider.currentUser?.company?.id?.toString() ?? '';
      // refresh: 한 번 받은 뒤엔 '더 없음'으로 남아, 당겨서 새로고침해도 아무것도 다시 받지 않았다
      await approvalProvider.loadApprovalRequests(
        companyId: companyId,
        refresh: true,
      );
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, message: '데이터 로드 실패: $e');
      }
    } finally {
      // 로드 중 화면을 벗어나면(탭 전환 등) dispose 뒤 setState로 크래시한다
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<ApprovalRequest> _getFilteredRequests(List<ApprovalRequest> requests) {
    var filtered = requests.toList();

    // 상태 필터링
    if (_statusFilter != 'all') {
      filtered = filtered.where((r) {
        switch (_statusFilter) {
          case 'pending':
            return r.status == ApprovalStatus.pending;
          case 'approved':
            return r.status == ApprovalStatus.approved;
          case 'rejected':
            return r.status == ApprovalStatus.rejected;
          // 내 차례 — 대기중이면서 지금 내가 처리해야 하는 문서만
          case 'my_turn':
            return r.status == ApprovalStatus.pending && _isMyTurn(r);
          default:
            return true;
        }
      }).toList();
    }

    // 양식 필터링
    if (_templateFilter != null) {
      filtered = filtered
          .where((r) => r.templateId == _templateFilter)
          .toList();
    }

    // 검색 필터링
    if (_searchQuery.isNotEmpty) {
      final searchLower = _searchQuery.toLowerCase();
      filtered = filtered.where((r) {
        return r.title.toLowerCase().contains(searchLower) ||
            r.requesterName.toLowerCase().contains(searchLower);
      }).toList();
    }

    // 최신순 정렬
    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return filtered;
  }

  /// 필터 결과가 비었을 때의 안내문.
  ///
  /// 열람 범위 문서함 자체(unfiltered)가 비어 있으면 정말 아무것도 없는 것이지만,
  /// "내 차례"·"승인 대기" 필터만 비어 있고 전체 문서함(unfiltered)엔 처리된 문서가
  /// 있는 경우 — "여긴 없지만 어딘가엔 있다"를 알려줘야 한다. 그렇지 않으면 직원이
  /// 자기가 볼 수 있는 문서가 애초에 없다고 오해한다.
  String _emptyStateMessage(List<ApprovalRequest> unfiltered) {
    if (unfiltered.isEmpty) {
      return '결재 요청이 없습니다';
    }
    if (_statusFilter == 'my_turn' || _statusFilter == 'pending') {
      return '지금 결재할 문서가 없습니다.\n완료된 문서는 위 상태 필터에서 볼 수 있어요';
    }
    if (_searchQuery.isNotEmpty) {
      return '검색 결과가 없습니다';
    }
    if (_templateFilter != null) {
      return '이 기간에 고른 양식의 문서가 없습니다';
    }
    return '결재 요청이 없습니다';
  }

  Future<void> _approveRequest(
    int requestId, {
    bool force = false,
    bool hasApprovalLine = true,
  }) async {
    // 서명 확인 (등록 서명 또는 즉석 그리기) + 선택 의견.
    // 결재선 없는 옛 문서는 서버가 의견을 저장하지 않아 입력칸을 숨긴다.
    final signature = await showSignatureConfirmSheet(
      context,
      showComment: hasApprovalLine,
    );
    if (signature == null || !mounted) return;

    final approvalProvider = context.read<ApprovalProvider>();
    final authProvider = context.read<AuthProvider>();
    final currentUser = authProvider.currentUser;
    final companyId = currentUser?.company?.id?.toString() ?? '';
    final processedBy = currentUser?.id ?? '';
    final processedByName = currentUser?.name ?? '';
    final success = await approvalProvider.approveApprovalRequest(
      approvalId: requestId,
      companyId: companyId,
      processedBy: processedBy,
      processedByName: processedByName,
      signatureBase64: signature.signatureBase64,
      comment: signature.comment,
      force: force,
    );

    if (success && mounted) {
      AppSnackBar.showSuccess(
        context,
        message: force ? '직권 승인(전결) 처리되었습니다' : '결재가 승인되었습니다',
      );
    } else if (mounted) {
      // 결재선 차례가 아니고 직권 권한도 없으면 서버가 403으로 거부한다
      AppSnackBar.showError(
        context,
        message: approvalProvider.errorMessage.isNotEmpty
            ? approvalProvider.errorMessage
            : '결재 승인에 실패했습니다',
      );
    }
  }

  /// 기관 관리자 여부 — 일괄 처리·legacy 문서 직접 승인은 관리자 전용.
  /// 이 화면은 직원 문서함(결재선·열람 대상 문서)으로도 쓰이므로
  /// 관리자 전용 UI는 전부 이 값으로 가드한다.
  bool get _canManage => PermissionUtils.has(
    context.read<AuthProvider>().currentUser,
    AppPermission.approvalManage,
  );

  /// 결재선이 있으면 내 차례일 때만 처리 가능
  bool _isMyTurn(ApprovalRequest request) {
    // legacy 단일 승인 문서는 관리자(또는 결재 권한자)만 처리한다 —
    // 직원 문서함에서 노출되면 서버 403만 만나게 된다
    if (request.approvalLine.isEmpty) return _canManage;
    final currentStep = request.currentStep;
    if (currentStep == null) return false;
    final user = context.read<AuthProvider>().currentUser;
    final myId = user?.id ?? '';
    // 결재선의 approverId는 직원이면 memberId, 관리자면 'admin_<id>' 형식이다.
    // 원시 id로만 비교하면 관리자형 단계가 내 차례로 인식되지 못해
    // 정상 승인 대신 직권 승인(전결)으로 빠져 뒤 단계가 스킵된다.
    final ids = <String>{
      myId,
      if (AdminUtils.hasAdminPermission(user)) 'admin_$myId',
    }; // 결재선 id 규약은 계정 종류(관리자 계정) 문제라 권한과 무관하다
    return ids.contains(currentStep.approverId);
  }

  /// 직권 승인/반려로 건너뛰게 될 남은 결재 단계 (내 차례 제외)
  String _remainingStepsText(ApprovalRequest request) {
    final myId = context.read<AuthProvider>().currentUser?.id ?? '';
    return request.approvalLine
        .where((step) => step.isPending && step.approverId != myId)
        .map((step) => '${step.roleText} ${step.approverName}')
        .join(' → ');
  }

  /// 직권 승인/반려 전 경고 — 건너뛰게 될 남은 결재 단계를 보여주고 확인받는다
  Future<bool> _confirmForceAction(
    ApprovalRequest request, {
    required String actionLabel,
  }) async {
    final remaining = _remainingStepsText(request);
    final message = remaining.isEmpty
        ? '아직 처리되지 않은 결재 단계가 있습니다.\n남은 단계를 건너뛰고 즉시 $actionLabel합니다. 계속하시겠습니까?'
        : '아직 처리되지 않은 결재 단계가 남아 있습니다.\n남은 단계: $remaining\n\n남은 단계를 건너뛰고 즉시 $actionLabel합니다. 계속하시겠습니까?';
    final confirmed = await AppDialog.showConfirm(
      context,
      title: '$actionLabel (전결)',
      message: message,
      confirmText: actionLabel,
      cancelText: '취소',
    );
    return confirmed == true;
  }

  Future<void> _rejectRequest(int requestId, {bool force = false}) async {
    final reasonInput = await AppDialog.showInput(
      context,
      title: '반려 사유',
      message: '반려 사유를 입력해주세요.',
      hintText: '반려 사유를 입력하세요',
      maxLines: 3,
      confirmText: '반려',
      cancelText: '취소',
      haptic: AppHapticKind.warning,
    );

    if (reasonInput == null || !mounted) return;

    final reason = reasonInput.trim();
    if (reason.isEmpty) {
      AppSnackBar.showWarning(context, message: '반려 사유를 입력해주세요');
      return;
    }

    final approvalProvider = context.read<ApprovalProvider>();
    final authProvider = context.read<AuthProvider>();
    final currentUser = authProvider.currentUser;
    final companyId = currentUser?.company?.id?.toString() ?? '';
    final processedBy = currentUser?.id ?? '';
    final processedByName = currentUser?.name ?? '';
    final success = await approvalProvider.rejectApprovalRequest(
      approvalId: requestId,
      reason: reason,
      companyId: companyId,
      processedBy: processedBy,
      processedByName: processedByName,
      force: force,
    );

    if (success && mounted) {
      // 반려는 비파괴적 부정 결과 — 경고 톤이지 오류가 아니다
      AppSnackBar.showWarning(
        context,
        message: force ? '직권 반려(전결) 처리되었습니다' : '결재가 반려되었습니다',
      );
    } else if (mounted) {
      // 실패를 그냥 삼키면 사용자는 반려가 됐는지 안 됐는지 알 길이 없다
      // (이미 삭제·처리된 문서면 provider가 목록에서도 지워둔다).
      AppSnackBar.showError(
        context,
        message: approvalProvider.errorMessage.isNotEmpty
            ? approvalProvider.errorMessage
            : '결재 반려에 실패했습니다',
      );
    }
  }

  Future<void> _bulkApprove() async {
    if (_selectedRequests.isEmpty) return;

    final confirmed = await AppDialog.showConfirm(
      context,
      title: '일괄 승인',
      message: '선택한 ${_selectedRequests.length}개의 결재 요청을 모두 승인하시겠습니까?',
      confirmText: '승인',
      cancelText: '취소',
    );

    if (confirmed != true) return;

    setState(() => _isBulkProcessing = true);

    try {
      final approvalProvider = context.read<ApprovalProvider>();
      final authProvider = context.read<AuthProvider>();
      final currentUser = authProvider.currentUser;
      final companyId = currentUser?.company?.id?.toString() ?? '';
      final processedBy = currentUser?.id ?? '';
      final processedByName = currentUser?.name ?? '';
      final success = await approvalProvider.bulkApproveApprovalRequests(
        approvalIds: _selectedRequests.toList(),
        companyId: companyId,
        processedBy: processedBy,
        processedByName: processedByName,
      );

      if (success && mounted) {
        AppSnackBar.showSuccess(
          context,
          message: '${_selectedRequests.length}개의 결재가 승인되었습니다',
        );
        setState(() {
          _selectedRequests.clear();
          _isSelectMode = false;
        });
      }
    } finally {
      setState(() => _isBulkProcessing = false);
    }
  }

  Future<void> _bulkReject() async {
    if (_selectedRequests.isEmpty) return;

    final reasonInput = await AppDialog.showInput(
      context,
      title: '일괄 반려',
      message: '선택한 ${_selectedRequests.length}개의 결재 요청을 모두 반려하시겠습니까?',
      hintText: '반려 사유를 입력하세요',
      maxLines: 3,
      confirmText: '반려',
      cancelText: '취소',
      haptic: AppHapticKind.warning,
    );

    if (reasonInput == null) return;

    final reason = reasonInput.trim();
    if (reason.isEmpty) {
      AppSnackBar.showWarning(context, message: '반려 사유를 입력해주세요');
      return;
    }

    setState(() => _isBulkProcessing = true);

    try {
      final approvalProvider = context.read<ApprovalProvider>();
      final authProvider = context.read<AuthProvider>();
      final currentUser = authProvider.currentUser;
      final companyId = currentUser?.company?.id?.toString() ?? '';
      final processedBy = currentUser?.id ?? '';
      final processedByName = currentUser?.name ?? '';
      final success = await approvalProvider.bulkRejectApprovalRequests(
        approvalIds: _selectedRequests.toList(),
        reason: reason,
        companyId: companyId,
        processedBy: processedBy,
        processedByName: processedByName,
      );

      if (success && mounted) {
        AppSnackBar.showWarning(
          context,
          message: '${_selectedRequests.length}개의 결재가 반려되었습니다',
        );
        setState(() {
          _selectedRequests.clear();
          _isSelectMode = false;
        });
      }
    } finally {
      setState(() => _isBulkProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 처음 불러올 때(아직 보일 문서가 없을 때)만 뼈대 — 문서가 있는 채로 다시 불러올 때는 예전 스피너
    final hasNoRequests = context.select<ApprovalProvider, bool>(
      (provider) => provider.approvalRequests.isEmpty,
    );
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      // 카드 등장 연출은 처음 한 번만 — 다시 불러와도 다시 떠오르지 않게 바깥에 둔다
      body: AppListEntrance(
        child: _isLoading && hasNoRequests
            ? const _ApprovalManagementSkeleton()
            : _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _buildContent(),
      ),
    );
  }

  Widget _buildContent() {
    return Consumer<ApprovalProvider>(
      builder: (context, approvalProvider, child) {
        final filteredRequests = _getFilteredRequests(
          approvalProvider.approvalRequests,
        );
        final currentUser = context.watch<AuthProvider>().currentUser;
        final myTurnCount = approvalProvider.myTurnCount(
          myId: currentUser?.id,
          isAdmin: _canManage,
        );

        return AppRefreshIndicator(
          onRefresh: () => _loadData(viaPull: true),
          child: CustomScrollView(
            slivers: [
              // "내 차례" 배너 — 지금 처리해야 할 문서가 있으면 눈에 띄게
              if (myTurnCount > 0 && _statusFilter != 'my_turn')
                SliverToBoxAdapter(child: _buildMyTurnBanner(myTurnCount)),

              // 필터 섹션
              SliverToBoxAdapter(child: _buildFilterSection(myTurnCount)),

              // 일괄 처리 버튼 — 기관 관리자 전용
              if (_canManage &&
                  _statusFilter == 'pending' &&
                  filteredRequests.isNotEmpty)
                SliverToBoxAdapter(
                  child: _buildBulkActionSection(filteredRequests),
                ),

              // 결재 목록
              if (filteredRequests.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // B안 빈 화면(AppEmptyState와 같은 모양) — 이 칸은 스크롤이 없어야
                        // 당겨서 새로고침이 걸리므로 위젯 대신 모양만 맞춘다.
                        Container(
                          width: AppSpacing.space14,
                          height: AppSpacing.space14,
                          decoration: const BoxDecoration(
                            color: AppSemanticColors.brandWeak,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.assignment_outlined,
                            size: 26,
                            color: AppSemanticColors.brandDefault,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.space3_5),
                        Text(
                          _emptyStateMessage(approvalProvider.approvalRequests),
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppSemanticColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenGutter,
                    AppSpacing.space1,
                    AppSpacing.screenGutter,
                    AppSpacing.space6,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final request = filteredRequests[index];
                      return AppListEntranceItem(
                        index: index,
                        child: _buildRequestCard(request),
                      );
                    }, childCount: filteredRequests.length),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// 지금 처리해야 할 문서가 있음을 알리는 배너 — 누르면 "내 차례" 필터로 바로 간다.
  Widget _buildMyTurnBanner(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenGutter,
        AppSpacing.space1,
        AppSpacing.screenGutter,
        AppSpacing.space1,
      ),
      // B안(시안): 옅은 틸 띠 — 테두리 없이 둥근 칸, 종 아이콘 + 틸 글자 + 꺾쇠
      child: Material(
        color: AppSemanticColors.brandWeak,
        borderRadius: BorderRadius.circular(AppBorderRadius.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _statusFilter = 'my_turn'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space4,
                vertical: AppSpacing.space3,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    size: 22,
                    color: AppSemanticColors.brandWeakForeground,
                  ),
                  const SizedBox(width: AppSpacing.space3),
                  Expanded(
                    child: Text(
                      // 글자를 키워도 "있습니/다"처럼 낱말 가운데서 끊기지 않게
                      keepAll('지금 내가 처리할 결재 $count건이 있습니다'),
                      style: AppTypography.titleSmall.copyWith(
                        color: AppSemanticColors.brandWeakForeground,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.space2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: AppSemanticColors.brandWeakForeground,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterSection(int myTurnCount) {
    // 필터 — B안: 머리띠·아래 선 대신 흰 카드 하나(칩·검색칸은 카드 안 회색 채움)
    return AppCard(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.screenGutter,
        AppSpacing.space2,
        AppSpacing.screenGutter,
        AppSpacing.space1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 상태 필터
          Text(
            '상태',
            style: AppTypography.bodySmall.copyWith(
              color: AppSemanticColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.space2),
          // 칩이 카드 안쪽 끝에서 칼로 자른 듯 끊기면('반려됨'→'반려') 잘못 그려진 것처럼 보인다.
          // 오른쪽 끝을 옅게 사라지게 해 '옆으로 더 있다'로 읽히게 하고, 끝까지 밀면 마지막 칩이
          // 옅어지는 자리를 벗어나도록 끝에 여백을 둔다.
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              // 가림막(마스크)의 알파 값만 쓰인다 — 색 자체는 화면에 그려지지 않는다
              colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
              stops: [0, 0.86, 1],
            ).createShader(rect),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (myTurnCount > 0) ...[
                    _buildStatusFilterChip('내 차례 ($myTurnCount)', 'my_turn'),
                    const SizedBox(width: AppSpacing.space2),
                  ],
                  _buildStatusFilterChip('전체', 'all'),
                  const SizedBox(width: AppSpacing.space2),
                  _buildStatusFilterChip('진행중', 'pending'),
                  const SizedBox(width: AppSpacing.space2),
                  _buildStatusFilterChip('승인됨', 'approved'),
                  const SizedBox(width: AppSpacing.space2),
                  _buildStatusFilterChip('반려됨', 'rejected'),
                  const SizedBox(width: AppSpacing.space8),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.space2),

          // 기간·양식 — 예전엔 최근 1개월(서버 기본값)만 받아 그 앞 문서는 앱에서 찾을 수 없었다
          _buildScopeRow(),
          const SizedBox(height: AppSpacing.space2_5),

          // 검색 필드
          SeedTextField(
            label: '검색',
            showLabel: false,
            controller: _searchController,
            placeholder: '제목, 요청자로 검색...',
            prefixIcon: Icons.search,
            suffixIcon: _searchQuery.isNotEmpty ? Icons.clear : null,
            onSuffixIconTap: _searchQuery.isNotEmpty
                ? () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                    });
                  }
                : null,
            onChanged: (value) {
              setState(() {
                _searchQuery = value;
              });
            },
          ),
        ],
      ),
    );
  }

  /// 기간 칩 · 양식 칩 한 줄. 기본값이 아니면 칩이 틸로 차서 '좁혀/넓혀 보는 중'이 보인다.
  Widget _buildScopeRow() {
    final approvalProvider = context.watch<ApprovalProvider>();
    final period = approvalProvider.inboxPeriod;
    final options = approvalTemplateOptions(approvalProvider.approvalRequests);
    String? templateName;
    for (final o in options) {
      if (o.templateId == _templateFilter) templateName = o.name;
    }
    // 두 칩이 줄을 반반 꽉 채운다 — 왼쪽 반에 몰려 오른쪽이 비지 않게
    final periodChip = SeedChip(
      label: period.label,
      size: SeedChipSize.small,
      prefixIcon: Icons.date_range_outlined,
      expand: true,
      selected: period != ApprovalPeriod.month1,
      onTap: () => _pickPeriod(period),
    );
    if (options.isEmpty && _templateFilter == null) return periodChip;
    return Row(
      children: [
        Expanded(child: periodChip),
        const SizedBox(width: AppSpacing.space2),
        Expanded(
          child: SeedChip(
            label: templateName == null
                ? '양식 전체'
                : shortTemplateLabel(templateName),
            size: SeedChipSize.small,
            prefixIcon: Icons.description_outlined,
            expand: true,
            selected: _templateFilter != null,
            onTap: () => _pickTemplate(options),
          ),
        ),
      ],
    );
  }

  void _pickPeriod(ApprovalPeriod current) {
    showAppActionSheet(
      context,
      title: '기간',
      actions: [
        for (final p in ApprovalPeriod.values)
          AppSheetAction(
            icon: p == current
                ? Icons.check_rounded
                : Icons.date_range_outlined,
            label: p.label,
            onSelected: () => _changePeriod(p),
          ),
      ],
    );
  }

  Future<void> _changePeriod(ApprovalPeriod period) async {
    final approvalProvider = context.read<ApprovalProvider>();
    if (approvalProvider.inboxPeriod == period) return;
    final companyId =
        context.read<AuthProvider>().currentUser?.company?.id ?? '';
    setState(() => _isLoading = true);
    try {
      await approvalProvider.setInboxPeriod(period, companyId: companyId);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _pickTemplate(List<ApprovalTemplateOption> options) {
    showAppActionSheet(
      context,
      title: '양식',
      actions: [
        AppSheetAction(
          icon: _templateFilter == null
              ? Icons.check_rounded
              : Icons.description_outlined,
          label: '양식 전체',
          onSelected: () => setState(() => _templateFilter = null),
        ),
        for (final o in options)
          AppSheetAction(
            icon: o.templateId == _templateFilter
                ? Icons.check_rounded
                : Icons.description_outlined,
            label: o.name,
            description: '${o.count}건',
            onSelected: () => setState(() => _templateFilter = o.templateId),
          ),
      ],
    );
  }

  Widget _buildStatusFilterChip(String label, String value) {
    final isSelected = _statusFilter == value;
    return SeedChip(
      label: label,
      selected: isSelected,
      onTap: () {
        setState(() {
          _statusFilter = value;
        });
      },
    );
  }

  Widget _buildBulkActionSection(List<ApprovalRequest> filteredRequests) {
    final pendingRequests = filteredRequests.where(
      (r) => r.status == ApprovalStatus.pending,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenGutter,
        0,
        AppSpacing.screenGutter,
        AppSpacing.space1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 전체 선택 체크박스
          Row(
            children: [
              Checkbox(
                value:
                    _selectedRequests.length == pendingRequests.length &&
                    pendingRequests.isNotEmpty,
                onChanged: (value) {
                  setState(() {
                    if (value == true) {
                      _selectedRequests = pendingRequests
                          .map((r) => r.id)
                          .toSet();
                    } else {
                      _selectedRequests.clear();
                    }
                    _isSelectMode = _selectedRequests.isNotEmpty;
                  });
                },
                activeColor: AppSemanticColors.interactivePrimaryDefault,
              ),
              Flexible(
                child: Text(
                  '전체 선택',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleSmall.copyWith(
                    color: AppSemanticColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.space2),
              // 고른 건수 — B안 옅은 알약(고르면 틸)
              AppTag(
                label: '${_selectedRequests.length}/${pendingRequests.length}',
                tone: _selectedRequests.isNotEmpty
                    ? AppTagTone.accent
                    : AppTagTone.neutral,
              ),
            ],
          ),
          // 일괄 처리 버튼들
          if (_selectedRequests.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.space3),
            Row(
              children: [
                Expanded(
                  child: SeedButton(
                    label: _isBulkProcessing ? '처리중...' : '선택 항목 반려',
                    onPressed: _isBulkProcessing ? null : _bulkReject,
                    variant: SeedButtonVariant.neutralWeak,
                    isLoading: _isBulkProcessing,
                    prefixIcon: Icons.close,
                  ),
                ),
                const SizedBox(width: AppSpacing.space3),
                Expanded(
                  child: SeedButton(
                    label: _isBulkProcessing ? '처리중...' : '선택 항목 승인',
                    onPressed: _isBulkProcessing ? null : _bulkApprove,
                    variant: SeedButtonVariant.brandSolid,
                    isLoading: _isBulkProcessing,
                    prefixIcon: Icons.check,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRequestCard(ApprovalRequest request) {
    final isPending = request.status == ApprovalStatus.pending;
    final isSelected = _selectedRequests.contains(request.id);

    // B안 카드 — 회색 바탕 위 테두리 없는 흰 카드(모서리 16·여백 16).
    // 고른 카드만 옅은 틸 바탕 + 틸 테두리로 표시한다. 길게 누르기가 필요해 InkWell을 그대로 쓴다.
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.cardGap),
      child: Material(
        color: isSelected
            ? AppSemanticColors.brandWeak
            : AppSemanticColors.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppBorderRadius.card),
          side: isSelected
              ? const BorderSide(
                  color: AppSemanticColors.brandDefault,
                  width: 1.5,
                )
              : AppLines.cardSide,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // 기본 탭은 문서 상세(공문 미리보기)로 간다. 일괄 선택은 길게 눌러 시작하고,
          // 선택 모드에서는 탭이 선택 토글이 된다 (대기 문서만 선택 대상).
          onTap: () {
            if (_isSelectMode && isPending) {
              setState(() {
                if (isSelected) {
                  _selectedRequests.remove(request.id);
                } else {
                  _selectedRequests.add(request.id);
                }
                _isSelectMode = _selectedRequests.isNotEmpty;
              });
              return;
            }
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ApprovalDetailScreen(approval: request),
              ),
            );
          },
          // 길게 눌러 일괄 선택이 시작되는 순간 impact 진동 한 번 — InkWell 자체 길게 누르기 진동(Android)은
          // 꺼서 두 번 울리지 않게 하고, '진동 반응' 스위치를 따르는 AppHaptics로만 울린다
          enableFeedback: false,
          onLongPress: isPending
              ? () {
                  AppHaptics.impact();
                  setState(() {
                    _selectedRequests.add(request.id);
                    _isSelectMode = true;
                  });
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (_canManage && isPending)
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: isSelected,
                          onChanged: (value) {
                            setState(() {
                              if (value == true) {
                                _selectedRequests.add(request.id);
                              } else {
                                _selectedRequests.remove(request.id);
                              }
                              _isSelectMode = _selectedRequests.isNotEmpty;
                            });
                          },
                          activeColor:
                              AppSemanticColors.interactivePrimaryDefault,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    if (_canManage && isPending)
                      const SizedBox(width: AppSpacing.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  request.title,
                                  style: AppTypography.titleMedium.copyWith(
                                    color: AppSemanticColors.textPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.space2),
                              // 카드를 누르면 공문 상세를 볼 수 있다는 신호
                              Icon(
                                Icons.visibility_outlined,
                                size: 18,
                                color: AppSemanticColors.textTertiary,
                              ),
                              const SizedBox(width: AppSpacing.space2),
                              ApprovalStatusBadge(
                                status: request.status,
                                compact: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.space1_5),
                          // 요청자 사진 + 이름(2026-11-16, 예전 '요청자: 이름' 글자)
                          MemberNameChip(
                            name: request.requesterName,
                            memberId: PersonRef.parse(
                              request.requesterId,
                            ).memberId,
                            adminId: PersonRef.parse(
                              request.requesterId,
                            ).adminId,
                            suffix: '요청',
                            avatarSize: 22,
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppSemanticColors.textPrimary,
                            ),
                            suffixStyle: AppTypography.bodyMedium.copyWith(
                              color: AppSemanticColors.textTertiary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.space0_5),
                          Text(
                            '요청일: ${_formatDate(request.createdAt)}',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppSemanticColors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (request.attachmentFileName != null) ...[
                  const SizedBox(height: AppSpacing.space2),
                  GestureDetector(
                    onTap: () => _openAttachment(
                      request.attachmentUrl,
                      request.attachmentFileName!,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.attach_file,
                          size: 16,
                          color: AppSemanticColors.textLink,
                        ),
                        const SizedBox(width: AppSpacing.space1),
                        Icon(
                          Icons.download,
                          size: 16,
                          color: AppSemanticColors.textLink,
                        ),
                        const SizedBox(width: AppSpacing.space1),
                        Expanded(
                          child: Text(
                            request.attachmentFileName!,
                            style: AppTypography.bodySmall.copyWith(
                              color: AppSemanticColors.textLink,
                              decoration: TextDecoration.underline,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (request.rejectReason != null &&
                    request.status == ApprovalStatus.rejected) ...[
                  const SizedBox(height: AppSpacing.space2),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.space3),
                    decoration: BoxDecoration(
                      color: AppSemanticColors.statusErrorBackground,
                      borderRadius: BorderRadius.circular(
                        AppBorderRadius.control,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: AppSemanticColors.statusErrorIcon,
                        ),
                        const SizedBox(width: AppSpacing.space1_5),
                        Expanded(
                          child: Text(
                            request.rejectReason!,
                            style: AppTypography.bodySmall.copyWith(
                              color: AppSemanticColors.statusErrorText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                // 결재선 진행 상태
                if (request.approvalLine.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.space2),
                  Row(
                    children: [
                      Icon(
                        Icons.route,
                        size: 16,
                        color: AppSemanticColors.textTertiary,
                      ),
                      const SizedBox(width: AppSpacing.space1),
                      Expanded(
                        child: Text(
                          '결재선 ${request.approvalLine.where((s) => s.isApproved).length}/${request.approvalLine.length}'
                          '${request.status == ApprovalStatus.pending && request.currentStep != null ? ' · 현재 차례: ${request.currentStep!.approverName}' : ''}',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppSemanticColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (isPending && !_isSelectMode) ...[
                  const SizedBox(height: AppSpacing.space3),
                  if (_isMyTurn(request))
                    Row(
                      children: [
                        Expanded(
                          child: SeedButton(
                            label: '반려',
                            onPressed: () => _rejectRequest(request.id),
                            variant: SeedButtonVariant.neutralWeak,
                            prefixIcon: Icons.close,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.space2),
                        Expanded(
                          child: SeedButton(
                            label: '승인',
                            onPressed: () => _approveRequest(
                              request.id,
                              hasApprovalLine: request.approvalLine.isNotEmpty,
                            ),
                            variant: SeedButtonVariant.brandSolid,
                            prefixIcon: Icons.check,
                          ),
                        ),
                      ],
                    )
                  else if (PermissionUtils.has(
                    context.read<AuthProvider>().currentUser,
                    AppPermission.approvalManage,
                  ))
                    // 내 차례가 아니어도 기관 관리자는 직권 승인(전결)·직권 반려 가능
                    // (실제 권한 재검증은 서버가 하므로 여기서는 노출 조건만 담당)
                    Row(
                      children: [
                        Expanded(
                          child: SeedButton(
                            label: '직권 반려',
                            onPressed: () async {
                              if (await _confirmForceAction(
                                request,
                                actionLabel: '직권 반려',
                              )) {
                                _rejectRequest(request.id, force: true);
                              }
                            },
                            variant: SeedButtonVariant.neutralWeak,
                            prefixIcon: Icons.close,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.space2),
                        Expanded(
                          child: SeedButton(
                            label: '직권 승인',
                            onPressed: () async {
                              if (await _confirmForceAction(
                                request,
                                actionLabel: '직권 승인',
                              )) {
                                _approveRequest(
                                  request.id,
                                  force: true,
                                  hasApprovalLine:
                                      request.approvalLine.isNotEmpty,
                                );
                              }
                            },
                            variant: SeedButtonVariant.brandSolid,
                            prefixIcon: Icons.check,
                          ),
                        ),
                      ],
                    )
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.space3,
                        vertical: AppSpacing.space3,
                      ),
                      decoration: BoxDecoration(
                        color: AppSemanticColors.fillDefault,
                        borderRadius: BorderRadius.circular(
                          AppBorderRadius.control,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // 지금 차례인 사람 사진
                          if (request.currentStep != null) ...[
                            MemberAvatar.ref(
                              name: request.currentStep!.approverName,
                              id: request.currentStep!.approverId,
                              type: request.currentStep!.approverType,
                              size: 22,
                            ),
                            const SizedBox(width: AppSpacing.space2),
                          ],
                          Flexible(
                            child: Text(
                              '${request.currentStep?.approverName ?? '다른 결재자'}님의 차례입니다',
                              textAlign: TextAlign.center,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppSemanticColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}

/// 결재 관리 첫 불러오기 뼈대 — 회색 바탕 위 흰 카드(거르기 카드 + 문서 카드, 같은 좌우 여백·간격)
class _ApprovalManagementSkeleton extends StatelessWidget {
  const _ApprovalManagementSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppSkeleton(
      baseColor: AppSemanticColors.skeletonBaseOnCard,
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenGutter,
          AppSpacing.space3,
          AppSpacing.screenGutter,
          AppSpacing.space6,
        ),
        children: List.generate(
          4,
          (_) => const AppSkeletonCard(
            standalone: false,
            margin: EdgeInsets.only(bottom: AppSpacing.cardGap),
          ),
        ),
      ),
    );
  }
}
