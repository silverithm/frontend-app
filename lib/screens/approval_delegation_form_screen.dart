import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/approval_delegation_form.dart';
import '../widgets/common/app_action_sheet.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_snackbar.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';
import '../widgets/seed/seed_list_cell.dart';
import '../widgets/seed/seed_text_field.dart';

/// 대결 지정 입력 — 누구에게, 언제부터 언제까지, 모든 결재인지 특정 양식인지.
class ApprovalDelegationFormScreen extends StatefulWidget {
  const ApprovalDelegationFormScreen({super.key, this.api});

  final ApiService? api;

  @override
  State<ApprovalDelegationFormScreen> createState() =>
      _ApprovalDelegationFormScreenState();
}

class _Person {
  const _Person(this.type, this.id, this.name, this.position);
  final String type;
  final int id;
  final String name;
  final String? position;
  String get label => position == null ? name : '$name ($position)';
}

class _Tpl {
  const _Tpl(this.id, this.name);
  final int id;
  final String name;
}

class _ApprovalDelegationFormScreenState
    extends State<ApprovalDelegationFormScreen> {
  late final ApiService _api = widget.api ?? ApiService();
  final _reason = TextEditingController();
  _Person? _to;
  DateTime? _start;
  DateTime? _end;
  bool _templateScope = false;
  _Tpl? _tpl;
  bool _saving = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String get _companyId =>
      context.read<AuthProvider>().currentUser?.company?.id.toString() ?? '';

  Future<void> _pickPerson() async {
    try {
      final me = context.read<AuthProvider>().currentUser?.chatUserId;
      final res = await _api.getApproverCandidates(companyId: _companyId);
      final people = <_Person>[];
      final raw = res['candidates'];
      for (final e in raw is List ? raw : const []) {
        if (e is! Map) continue;
        final id = int.tryParse('${e['approverId']}');
        if (id == null) continue;
        final type = e['approverType']?.toString() ?? 'MEMBER';
        // 나 자신에게는 맡길 수 없다
        if ((type.toUpperCase() == 'ADMIN' ? 'admin_$id' : '$id') == me) {
          continue;
        }
        final pos = e['position']?.toString().trim();
        people.add(
          _Person(
            type,
            id,
            e['name']?.toString() ?? '',
            pos == null || pos.isEmpty ? null : pos,
          ),
        );
      }
      if (!mounted) return;
      if (people.isEmpty) {
        AppSnackBar.showWarning(context, message: '고를 수 있는 사람이 없어요');
        return;
      }
      await showAppActionSheet(
        context,
        title: '대신 결재할 사람',
        actions: [
          for (final p in people)
            AppSheetAction(
              icon: Icons.person_outline,
              label: p.label,
              onSelected: () => setState(() => _to = p),
            ),
        ],
      );
    } catch (e) {
      debugPrint('[Delegation] 사람 목록 실패: $e');
      if (mounted) {
        AppSnackBar.showError(context, message: '사람 목록을 불러오지 못했어요');
      }
    }
  }

  Future<void> _pickTemplate() async {
    try {
      final res = await _api.getActiveApprovalTemplates(companyId: _companyId);
      final list = <_Tpl>[];
      final raw = res['content'];
      for (final e in raw is List ? raw : const []) {
        if (e is! Map) continue;
        final id = int.tryParse('${e['id']}');
        if (id == null) continue;
        list.add(_Tpl(id, e['name']?.toString() ?? '양식'));
      }
      if (!mounted) return;
      if (list.isEmpty) {
        AppSnackBar.showWarning(context, message: '위임할 수 있는 양식이 없어요');
        return;
      }
      await showAppActionSheet(
        context,
        title: '위임할 양식',
        actions: [
          for (final t in list)
            AppSheetAction(
              icon: Icons.description_outlined,
              label: t.name,
              onSelected: () => setState(() => _tpl = t),
            ),
        ],
      );
    } catch (e) {
      debugPrint('[Delegation] 양식 목록 실패: $e');
      if (mounted) {
        AppSnackBar.showError(context, message: '양식 목록을 불러오지 못했어요');
      }
    }
  }

  Future<void> _pickDate({required bool start}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = (start ? _start : _end) ?? _start ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(today) ? today : initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: start ? '시작하는 날' : '끝나는 날',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _start = DateTime(picked.year, picked.month, picked.day);
      } else {
        // 끝나는 날은 그날 하루가 다 끝날 때까지
        _end = DateTime(picked.year, picked.month, picked.day, 23, 59, 59);
      }
    });
  }

  Future<void> _save() async {
    final error = validateDelegationInput(
      hasTarget: _to != null,
      start: _start,
      end: _end,
      templateScope: _templateScope,
      hasTemplate: _tpl != null,
    );
    if (error != null) {
      AppSnackBar.showError(context, message: error);
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.createApprovalDelegation(
        toType: _to!.type,
        toId: _to!.id,
        startAt: _start!,
        endAt: _end!,
        scope: _templateScope ? 'TEMPLATE' : 'ALL',
        templateId: _templateScope ? _tpl!.id : null,
        reason: _reason.text,
      );
      if (!mounted) return;
      AppSnackBar.showSuccess(context, message: '대결을 지정했어요');
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('[Delegation] 지정 실패: $e');
      if (!mounted) return;
      final msg = e is ApiException && e.message.isNotEmpty
          ? e.message
          : '대결을 지정하지 못했어요. 잠시 뒤 다시 해 주세요';
      AppSnackBar.showError(context, message: msg);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _day(DateTime? d) => d == null ? '정해 주세요' : '${d.month}월 ${d.day}일';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: const CareVAppBar(title: '대결 지정하기'),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.screenGutter),
        children: [
          AppCard(
            child: Column(
              children: [
                SeedListCell(
                  leadingIcon: Icons.person_outline,
                  title: '대신 결재할 사람',
                  description: _to?.label ?? '골라 주세요',
                  onTap: _pickPerson,
                ),
                SeedListCell(
                  leadingIcon: Icons.event_outlined,
                  title: '시작하는 날',
                  description: _day(_start),
                  onTap: () => _pickDate(start: true),
                ),
                SeedListCell(
                  leadingIcon: Icons.event_available_outlined,
                  title: '끝나는 날',
                  description: _day(_end),
                  onTap: () => _pickDate(start: false),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.space4),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '맡길 범위',
                  style: AppTypography.titleSmall.copyWith(
                    color: AppSemanticColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.space2),
                _ScopeOption(
                  label: '모든 결재 (대결)',
                  hint: '내가 자리를 비운 동안 모든 결재를 대신해요',
                  selected: !_templateScope,
                  onTap: () => setState(() => _templateScope = false),
                ),
                const SizedBox(height: AppSpacing.space2),
                _ScopeOption(
                  label: '이 양식만 (위임전결)',
                  hint: '고른 양식의 결재만 대신해요',
                  selected: _templateScope,
                  onTap: () => setState(() => _templateScope = true),
                ),
                if (_templateScope)
                  SeedListCell(
                    leadingIcon: Icons.description_outlined,
                    title: '위임할 양식',
                    description: _tpl?.name ?? '골라 주세요',
                    onTap: _pickTemplate,
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.space4),
          // 회색 입력칸이 회색 바탕에 묻히지 않게 흰 카드 안에 둔다
          AppCard(
            child: SeedTextField(
              label: '사유 (선택)',
              placeholder: '예: 연차 휴가',
              controller: _reason,
              maxLength: 200,
            ),
          ),
          const SizedBox(height: AppSpacing.space5),
          SeedButton(
            label: '대결 지정하기',
            variant: SeedButtonVariant.brandSolid,
            size: SeedButtonSize.large,
            isLoading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}

/// 맡길 범위 고르기 — 고른 쪽은 연한 틸 바탕 + 틸 테두리 + 체크. 제출 단추와 다르게 보이도록 라디오 카드로.
class _ScopeOption extends StatelessWidget {
  const _ScopeOption({
    required this.label,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: '$label. $hint',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppBorderRadius.control),
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.minTouchTarget,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space3,
            vertical: AppSpacing.space3,
          ),
          decoration: BoxDecoration(
            color: selected
                ? AppSemanticColors.brandWeak
                : AppSemanticColors.surfaceDefault,
            border: Border.all(
              color: selected
                  ? AppSemanticColors.brandDefault
                  : AppSemanticColors.borderDefault,
              width: selected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(AppBorderRadius.control),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 22,
                color: selected
                    ? AppSemanticColors.brandDefault
                    : AppSemanticColors.iconSubtle,
              ),
              const SizedBox(width: AppSpacing.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppTypography.labelLarge.copyWith(
                        color: AppSemanticColors.textPrimary,
                      ),
                    ),
                    Text(
                      hint,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppSemanticColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
