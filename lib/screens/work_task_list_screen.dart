import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:provider/provider.dart';

import '../models/chat_room.dart';
import '../models/work_task.dart';
import '../providers/chat_provider.dart';
import '../services/api_service.dart';
import '../widgets/common/app_snackbar.dart';
import 'chat_room_screen.dart';
import '../providers/auth_provider.dart';
import '../providers/work_task_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_lines.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../widgets/common/app_empty_state.dart';
import '../widgets/common/app_fab.dart';
import '../widgets/common/app_list_entrance.dart';
import '../widgets/common/app_refresh.dart';
import '../widgets/common/app_skeleton.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/work_task/work_task_edit_sheet.dart';
import '../widgets/work_task/work_task_row.dart';

/// 업무진행도 — 기관 전체가 같은 목록을 본다(웹 대시보드 오른쪽 패널과 같다).
/// 진행 중인 업무가 위, 끝낸 업무는 접어서 아래에 둔다.
class WorkTaskListScreen extends StatefulWidget {
  /// 알림을 눌러 들어온 경우 그 업무 창까지 바로 연다
  final int? openTaskId;

  const WorkTaskListScreen({super.key, this.openTaskId});

  @override
  State<WorkTaskListScreen> createState() => _WorkTaskListScreenState();
}

class _WorkTaskListScreenState extends State<WorkTaskListScreen> {
  bool _showDone = false;
  int? _highlightedId;

  /// 목록을 아래로 밀면 등록 단추의 글자를 접는다(B안 FAB)
  bool _fabCollapsed = false;

  @override
  void initState() {
    super.initState();
    _highlightedId = widget.openTaskId;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<WorkTaskProvider>().load();
      if (!mounted) return;
      _openNotifiedTask();
    });
  }

  /// 알림이 가리킨 업무를 연다 — 그새 지워졌으면 목록만 보여 준다
  void _openNotifiedTask() {
    final id = widget.openTaskId;
    if (id == null) return;
    final task = context.read<WorkTaskProvider>().byId(id);
    if (task == null) return;
    if (task.isDone) setState(() => _showDone = true);
    _open(task);
  }

  ({String meId, String companyId})? get _session {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) return null;
    return (meId: user.chatUserId, companyId: user.company?.id ?? '1');
  }

  Future<void> _open(WorkTask? task) async {
    final session = _session;
    if (session == null) return;
    await WorkTaskEditSheet.show(
      context,
      task: task,
      meId: session.meId,
      companyId: session.companyId,
    );
  }

  /// '채팅에서 보기' — 그 방을 열고 그 글로 데려간다
  Future<void> _openSourceChat(WorkTask task) async {
    final roomId = task.sourceChatRoomId;
    final messageId = task.sourceChatMessageId;
    if (roomId == null || messageId == null) return;
    final chat = context.read<ChatProvider>();
    final navigator = Navigator.of(context);
    ChatRoom? room;
    for (final r in chat.chatRooms) {
      if (r.id == roomId) room = r;
    }
    if (room == null) {
      try {
        final res = await ApiService().getChatRoomDetail(roomId: roomId);
        final raw = res['room'] is Map<String, dynamic>
            ? res['room'] as Map<String, dynamic>
            : res;
        room = ChatRoom.fromJson(raw);
      } catch (_) {
        if (mounted) {
          AppSnackBar.showError(context, message: '채팅방을 열지 못했어요');
        }
        return;
      }
    }
    if (!mounted) return;
    final found = room;
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ChatRoomScreen(room: found, initialMessageId: messageId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WorkTaskProvider>();
    final meId = context.watch<AuthProvider>().currentUser?.chatUserId;
    final today = DateTime.now();

    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: const CareVAppBar(title: '업무진행도'),
      // 다른 목록 화면(공지 관리 등)과 같이 등록은 오른쪽 아래 단추로 — B안 알약 FAB
      floatingActionButton: AppFab(
        icon: Icons.add,
        label: '업무 등록',
        collapsed: _fabCollapsed,
        onPressed: () => _open(null),
      ),
      body: switch (provider.status) {
        WorkTaskLoadStatus.idle ||
        WorkTaskLoadStatus.loading => const _WorkTaskListSkeleton(),
        WorkTaskLoadStatus.error => AppEmptyState(
          icon: Icons.cloud_off_outlined,
          title: '업무를 불러오지 못했습니다',
          description: '잠시 후 다시 시도해 주세요.',
          actionLabel: '다시 시도',
          onAction: provider.load,
        ),
        WorkTaskLoadStatus.loaded => AppRefreshIndicator(
          onRefresh: provider.load,
          // 줄 등장 연출은 처음 한 번만 — 업무가 비었다 다시 생겨도 다시 떠오르지 않게 바깥에 둔다
          child: AppListEntrance(
            child: provider.tasks.isEmpty
                ? AppEmptyState(
                    icon: Icons.checklist_rounded,
                    title: '진행 중인 업무가 없습니다',
                    description: '등록을 눌러 담당자·기한·중요도를 정해 올려 주세요.',
                    actionLabel: '업무 등록',
                    onAction: () => _open(null),
                  )
                : _buildList(provider, meId, today),
          ),
        ),
      },
    );
  }

  Widget _buildList(WorkTaskProvider provider, String? meId, DateTime today) {
    final inProgress = provider.inProgress;
    final done = provider.done;
    final mine = provider.myInProgressCount(meId);

    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // 아래 여백 — 마지막 줄이 등록 단추에 가리지 않게
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenGutter,
        AppSpacing.space4,
        AppSpacing.screenGutter,
        AppSpacing.space16 + AppSpacing.space8,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space1),
          child: Text(
            mine > 0
                ? '진행 중 ${inProgress.length}건 · 내가 맡은 업무 $mine건'
                : '진행 중 ${inProgress.length}건',
            style: AppTypography.bodyMedium.copyWith(
              color: AppSemanticColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.space2_5),
        if (inProgress.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.space1,
              vertical: AppSpacing.space4,
            ),
            child: Text(
              '진행 중인 업무를 모두 끝냈습니다',
              style: AppTypography.bodyMedium.copyWith(
                color: AppSemanticColors.textTertiary,
              ),
            ),
          ),
        ..._rows(inProgress, today, entrance: true),
        if (done.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.space3),
          InkWell(
            onTap: () => setState(() => _showDone = !_showDone),
            borderRadius: BorderRadius.circular(AppBorderRadius.control),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTouchTarget,
              ),
              child: Row(
                children: [
                  Icon(
                    _showDone ? Icons.expand_more : Icons.chevron_right,
                    size: 20,
                    color: AppSemanticColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.space1),
                  Text(
                    '끝낸 업무 ${done.length}건',
                    style: AppTypography.titleSmall.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_showDone) ...[
            const SizedBox(height: AppSpacing.space1),
            ..._rows(done, today),
          ],
        ],
      ],
    );

    // 아래로 밀면 FAB 글자를 접고, 위로 올리면 다시 편다
    return NotificationListener<UserScrollNotification>(
      onNotification: (notification) {
        final collapse = switch (notification.direction) {
          ScrollDirection.reverse => true,
          ScrollDirection.forward => false,
          ScrollDirection.idle => _fabCollapsed,
        };
        if (collapse != _fabCollapsed) {
          setState(() => _fabCollapsed = collapse);
        }
        return false;
      },
      child: list,
    );
  }

  // 다른 목록(홈·공지·결재)처럼 흰 카드 안에 행을 모은다 — B안: 테두리·구분선 없이 줄 여백으로 나눈다.
  // 카드 여백 8 + 줄 안쪽 12 = 글자는 카드 끝에서 20(SeedListSection 문법), 눌림 바탕은 둥글게 뜬다.
  // [entrance]면 줄마다 첫 등장 연출(진행 중 목록만 — 끝낸 업무는 펼칠 때 바로 보인다)
  List<Widget> _rows(
    List<WorkTask> tasks,
    DateTime today, {
    bool entrance = false,
  }) => tasks.isEmpty
      ? const []
      : [
          Container(
            padding: const EdgeInsets.all(AppSpacing.space2),
            decoration: BoxDecoration(
              color: AppSemanticColors.surfaceCard,
              borderRadius: BorderRadius.circular(AppBorderRadius.card),
              border: AppLines.cardBorder,
            ),
            child: Column(
              children: [
                for (final (index, task) in tasks.indexed) ...[
                  if (index > 0)
                    const AppRowDivider(indent: AppSpacing.space3),
                  _maybeEntrance(
                    entrance ? index : null,
                    WorkTaskRow(
                      task: task,
                      today: today,
                      horizontalPadding: AppSpacing.space3,
                      isHighlighted: task.id == _highlightedId,
                      onOpenChat: task.canOpenSourceChat
                          ? () => _openSourceChat(task)
                          : null,
                      onTap: () {
                        setState(() => _highlightedId = null);
                        _open(task);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ];

  Widget _maybeEntrance(int? index, Widget row) =>
      index == null ? row : AppListEntranceItem(index: index, child: row);
}

/// 업무진행도 첫 불러오기 뼈대 — 요약 한 줄 자리 + 흰 카드 안 업무 줄(목록과 같은 여백)
class _WorkTaskListSkeleton extends StatelessWidget {
  const _WorkTaskListSkeleton();

  static const List<double> _widths = [0.7, 0.55, 0.64, 0.48];

  @override
  Widget build(BuildContext context) {
    return AppSkeleton(
      baseColor: AppSemanticColors.skeletonBaseOnCard,
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenGutter,
          AppSpacing.space4,
          AppSpacing.screenGutter,
          AppSpacing.space8,
        ),
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.space1,
              vertical: AppSpacing.space1,
            ),
            child: AppSkeletonLine(width: 160, height: AppSpacing.space4),
          ),
          const SizedBox(height: AppSpacing.space2_5),
          Container(
            padding: const EdgeInsets.all(AppSpacing.space2),
            decoration: BoxDecoration(
              color: AppSemanticColors.surfaceCard,
              borderRadius: BorderRadius.circular(AppBorderRadius.card),
              border: AppLines.cardBorder,
            ),
            child: Column(
              children: [
                for (final width in _widths)
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppSpacing.listRowMinHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.space3,
                        vertical: AppSpacing.space3,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppSkeletonLine(widthFactor: width, height: 16),
                          const SizedBox(height: AppSpacing.space2_5),
                          const AppSkeletonLine(height: AppSpacing.space2),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
