import 'package:flutter/material.dart';

import '../../models/approval.dart';
import '../../models/approval_flow.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../common/member_avatar.dart';

/// 결재선 단계 — 크로박스 단계 표시(1·2·3·4 동그라미를 선으로 잇는 것)를 결재에 옮긴 것(2026-11-14).
///
/// 기안 → 검토 → 결재를 동그라미로 잇고, 끝난 단계는 틸 동그라미에 체크, 지금 차례는 틸 동그라미에
/// 순번 + 옅은 틸 고리, 남은 단계는 회색 동그라미, 반려는 빨간 동그라미에 X.
/// 예전엔 '결재 차례 김관리 (1/2 승인)' 한 줄 글자로만 보여, 누가 끝냈고 누가 남았는지 한눈에 안 들어왔다.
/// 2026-11-16: 동그라미 자리에 그 사람 사진. 끝남은 사진 오른쪽 아래 틸 체크, 반려는 빨간 X,
/// 지금 차례는 틸 고리, 남은 단계·건너뜀은 사진을 흐리게.
class ApprovalLineStepper extends StatelessWidget {
  final String requesterName;
  final DateTime requestedAt;
  final List<ApprovalStepModel> steps;

  /// 기안자 번호(직원 번호 또는 'admin_3') — 사진을 찾는다
  final String? requesterId;

  const ApprovalLineStepper({
    super.key,
    required this.requesterName,
    required this.requestedAt,
    required this.steps,
    this.requesterId,
  });

  @override
  Widget build(BuildContext context) {
    final ordered = [...steps]
      ..sort((a, b) => a.stepOrder.compareTo(b.stepOrder));
    final firstPending = ordered.indexWhere((s) => s.status == 'PENDING');
    final anyRejected = ordered.any((s) => s.status == 'REJECTED');

    final requester = _Node(
      role: '기안',
      name: requesterName,
      note: _date(requestedAt),
      state: _StepState.done,
      number: 1,
      personId: requesterId,
    );
    _Node nodeOf(ApprovalStepModel step, int index) {
      final current = !anyRejected && _isOpen(ordered, step, firstPending);
      final delegated = step.isDelegated;
      return _Node(
        role: step.roleText,
        // 대결로 처리됐으면 실제 처리한 사람 이름을 보인다
        name: delegated ? step.processedByName! : step.approverName,
        note: _noteFor(step, isCurrent: current),
        state: _stateFor(step, isCurrent: current),
        number: index + 2,
        personId: delegated ? null : step.approverId,
        personType: delegated ? null : step.approverType,
        sub: delegated ? '${step.delegatedFromName}님 대결' : null,
      );
    }

    // 같은 묶음(병렬)은 한 칸에 세로로 쌓고, 나머지는 한 칸에 한 명
    final columns = <List<_Node>>[
      [requester],
    ];
    int? lastGroup;
    for (var i = 0; i < ordered.length; i++) {
      final g = ordered[i].parallelGroup;
      final node = nodeOf(ordered[i], i);
      if (g != null && g == lastGroup) {
        columns.last.add(node);
      } else {
        columns.add([node]);
      }
      lastGroup = g;
    }
    final flat = [for (final c in columns) ...c];

    return Semantics(
      label:
          '결재 단계 ${flat.map((n) => '${n.role} ${n.name}${n.sub != null ? ' ${n.sub}' : ''} ${n.semantic}').join(', ')}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < columns.length; i++)
            Expanded(child: _buildColumn(columns, i)),
        ],
      ),
    );
  }

  /// 한 칸 — 병렬 묶음(2명 이상)이면 연한 바탕과 '함께 결재 · N명 중 M명 완료' 한 줄로 묶는다
  Widget _buildColumn(List<List<_Node>> columns, int i) {
    final group = columns[i];
    final people = Column(
      children: [
        for (var k = 0; k < group.length; k++) ...[
          if (k > 0) const SizedBox(height: AppSpacing.space2),
          // 이어지는 선은 묶음의 첫 사람 줄에만 — 아래 사람 줄은 허공으로 뻗지 않게
          _StepColumn(
            node: group[k],
            lineLeft: (i == 0 || k > 0) ? null : group[k].reached,
            lineRight: (i == columns.length - 1 || k > 0)
                ? null
                : columns[i + 1].any((n) => n.reached),
          ),
        ],
      ],
    );
    if (group.length < 2) return people;
    final done = group.where((n) => n.state == _StepState.done).length;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space1,
        vertical: AppSpacing.space2,
      ),
      decoration: BoxDecoration(
        color: AppSemanticColors.brandWeak.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppBorderRadius.control),
      ),
      child: Column(
        children: [
          Text(
            '함께 결재 · ${group.length}명 중 $done명 완료',
            textAlign: TextAlign.center,
            style: AppTypography.labelSmall.copyWith(
              color: AppSemanticColors.brandWeakForeground,
            ),
          ),
          const SizedBox(height: AppSpacing.space2),
          people,
        ],
      ),
    );
  }

  /// 지금 열려 있는 단계인가 — 순차는 첫 대기 하나, 병렬은 그 묶음의 대기 단계 모두
  static bool _isOpen(
    List<ApprovalStepModel> ordered,
    ApprovalStepModel step,
    int firstPending,
  ) {
    if (firstPending < 0 || step.status != 'PENDING') return false;
    final first = ordered[firstPending];
    if (identical(step, first)) return true;
    final g = first.parallelGroup;
    return g != null && step.parallelGroup == g;
  }

  static String _date(DateTime d) => '${d.month}/${d.day}';

  static _StepState _stateFor(ApprovalStepModel s, {required bool isCurrent}) {
    switch (s.status) {
      case 'APPROVED':
        return _StepState.done;
      case 'REJECTED':
        return _StepState.rejected;
      case 'SKIPPED':
        return _StepState.skipped;
      default:
        return isCurrent ? _StepState.current : _StepState.waiting;
    }
  }

  static String _noteFor(ApprovalStepModel s, {required bool isCurrent}) {
    switch (s.status) {
      case 'APPROVED':
        final d = s.processedAt != null
            ? _date(s.processedAt!)
            : (s.isAgree ? '합의' : '승인');
        return d;
      case 'REJECTED':
        return '반려';
      case 'SKIPPED':
        return skippedByForceText;
      default:
        return isCurrent ? '지금 차례' : '대기';
    }
  }
}

enum _StepState { done, current, waiting, rejected, skipped }

class _Node {
  final String role;
  final String name;
  final String note;
  final _StepState state;
  final int number;
  final String? personId;
  final String? personType;

  /// 이름 아래 작은 줄 — 대결이면 '○○○님 대결'
  final String? sub;

  const _Node({
    required this.role,
    required this.name,
    required this.note,
    required this.state,
    required this.number,
    this.personId,
    this.personType,
    this.sub,
  });

  /// 이 단계까지 결재가 닿았는지 — 앞 선을 틸로 칠한다.
  bool get reached =>
      state != _StepState.waiting && state != _StepState.skipped;

  String get semantic {
    switch (state) {
      case _StepState.done:
        return '끝남';
      case _StepState.current:
        return '지금 차례';
      case _StepState.waiting:
        return '대기';
      case _StepState.rejected:
        return '반려';
      case _StepState.skipped:
        return skippedByForceText;
    }
  }
}

class _StepColumn extends StatelessWidget {
  final _Node node;
  final bool? lineLeft;
  final bool? lineRight;

  const _StepColumn({required this.node, this.lineLeft, this.lineRight});

  static const double _dot = 36;
  static const double _ring = 3;

  Color _line(bool on) =>
      on ? AppSemanticColors.brandDefault : AppSemanticColors.borderDefault;

  @override
  Widget build(BuildContext context) {
    final isCurrent = node.state == _StepState.current;
    // 사진 오른쪽 아래 작은 상태 표시 — 지금 차례·대기는 표시 없이 고리·흐림으로
    final (Color, IconData)? badge = switch (node.state) {
      _StepState.done => (AppSemanticColors.brandDefault, Icons.check_rounded),
      _StepState.rejected => (
        AppSemanticColors.statusErrorIcon,
        Icons.close_rounded,
      ),
      _StepState.skipped => (
        AppSemanticColors.textTertiary,
        Icons.remove_rounded,
      ),
      _ => null,
    };
    final dim =
        node.state == _StepState.waiting || node.state == _StepState.skipped;

    final noteColor = switch (node.state) {
      _StepState.current => AppSemanticColors.brandWeakForeground,
      _StepState.rejected => AppSemanticColors.statusErrorText,
      _ => AppSemanticColors.textTertiary,
    };

    final face = MemberAvatar.ref(
      name: node.name,
      id: node.personId,
      type: node.personType,
      size: _dot,
    );

    return Column(
      children: [
        SizedBox(
          height: _dot + _ring * 2,
          child: Row(
            children: [
              Expanded(
                child: lineLeft == null
                    ? const SizedBox.shrink()
                    : Container(height: 2, color: _line(lineLeft!)),
              ),
              Container(
                width: _dot + _ring * 2,
                height: _dot + _ring * 2,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: isCurrent
                      ? Border.all(
                          color: AppSemanticColors.brandDefault,
                          width: 2,
                        )
                      : null,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    dim ? Opacity(opacity: 0.4, child: face) : face,
                    if (badge != null)
                      Positioned(
                        right: -3,
                        bottom: -3,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: badge.$1,
                            border: Border.all(
                              color: AppSemanticColors.surfaceCard,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            badge.$2,
                            size: 11,
                            color: AppSemanticColors.textInverse,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: lineRight == null
                    ? const SizedBox.shrink()
                    : Container(height: 2, color: _line(lineRight!)),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.space1_5),
        Text(
          node.role,
          textAlign: TextAlign.center,
          style: AppTypography.titleSmall.copyWith(
            color: isCurrent
                ? AppSemanticColors.brandWeakForeground
                : AppSemanticColors.textPrimary,
          ),
        ),
        Text(
          node.name,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.bodySmall.copyWith(
            color: AppSemanticColors.textSecondary,
          ),
        ),
        if (node.sub != null)
          Text(
            node.sub!,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall.copyWith(
              color: AppSemanticColors.textTertiary,
            ),
          ),
        Text(
          node.note,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.labelStrong.copyWith(color: noteColor),
        ),
      ],
    );
  }
}
