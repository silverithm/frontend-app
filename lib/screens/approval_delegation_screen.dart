import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/approval_flow.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/approval_delegation_form.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_snackbar.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';
import 'approval_delegation_form_screen.dart';

/// 내 정보 > 대결 지정 — 내가 맡긴 대결과 내가 맡은 대결을 보고, 새로 맡기거나 철회한다.
/// ‘대결’은 부재 기간 동안 모든 결재, ‘위임전결’은 특정 양식만 넘기는 것이다.
class ApprovalDelegationScreen extends StatefulWidget {
  const ApprovalDelegationScreen({super.key, this.api});

  /// 시험에서 가짜 서버를 끼우는 자리
  final ApiService? api;

  @override
  State<ApprovalDelegationScreen> createState() =>
      _ApprovalDelegationScreenState();
}

class _ApprovalDelegationScreenState extends State<ApprovalDelegationScreen> {
  late final ApiService _api = widget.api ?? ApiService();
  List<ApprovalDelegation> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _api.getApprovalDelegations();
      final raw = res['delegations'];
      final list = raw is List
          ? [
              for (final e in raw.whereType<Map>())
                ApprovalDelegation.fromJson(Map<String, dynamic>.from(e)),
            ]
          : <ApprovalDelegation>[];
      // 서버가 양식 이름을 주지 않는다 — 위임전결이 있으면 양식 목록에서 이름을 찾아 붙인다(실패해도 이름만 빠진다)
      final named = await _withTemplateNames(list);
      if (!mounted) return;
      setState(() {
        _items = named;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[Delegation] 불러오기 실패: $e');
      if (!mounted) return;
      setState(() {
        _error = '대결 목록을 불러오지 못했어요';
        _loading = false;
      });
    }
  }

  Future<List<ApprovalDelegation>> _withTemplateNames(
    List<ApprovalDelegation> list,
  ) async {
    if (!list.any((d) => d.isTemplateScope && d.templateName == null)) {
      return list;
    }
    try {
      final companyId =
          context.read<AuthProvider>().currentUser?.company?.id.toString() ??
          '';
      final res = await _api.getActiveApprovalTemplates(companyId: companyId);
      final names = <int, String>{};
      final raw = res['content'];
      for (final e in raw is List ? raw : const []) {
        if (e is! Map) continue;
        final id = flowInt(e['id']);
        final name = e['name']?.toString();
        if (id != null && name != null) names[id] = name;
      }
      return [
        for (final d in list)
          d.isTemplateScope && names[d.templateId] != null
              ? d.withTemplateName(names[d.templateId]!)
              : d,
      ];
    } catch (e) {
      debugPrint('[Delegation] 양식 이름 찾기 실패: $e');
      return list;
    }
  }

  Future<void> _create() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ApprovalDelegationFormScreen(api: widget.api),
      ),
    );
    if (created == true && mounted) _load();
  }

  bool _revoking = false;

  Future<void> _revoke(ApprovalDelegation d) async {
    if (_revoking) return; // 철회가 끝나기 전에 또 눌러도 한 번만
    final ok = await AppDialog.showConfirm(
      context,
      title: '대결을 철회할까요?',
      message: '${d.toName}님에게 맡긴 ${d.scopeText}을 거두어요. 이미 처리된 결재는 그대로예요.',
      confirmText: '철회하기',
      cancelText: '그대로 두기',
      confirmVariant: SeedButtonVariant.critical,
    );
    if (ok != true || !mounted) return;
    _revoking = true;
    try {
      await _api.revokeApprovalDelegation(id: d.id);
      if (!mounted) return;
      AppSnackBar.showSuccess(context, message: '대결을 철회했어요');
      _load();
    } catch (e) {
      debugPrint('[Delegation] 철회 실패: $e');
      if (mounted) {
        AppSnackBar.showError(context, message: '철회하지 못했어요. 잠시 뒤 다시 해 주세요');
      }
    } finally {
      _revoking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.read<AuthProvider>().currentUser;
    final myKey = me?.chatUserId ?? '';
    final given = <ApprovalDelegation>[];
    final received = <ApprovalDelegation>[];
    for (final d in _items) {
      (delegationIsMine(d, myKey: myKey, myName: me?.name ?? '')
              ? given
              : received)
          .add(d);
    }
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: const CareVAppBar(title: '대결 지정'),
      body: _body(given, received),
    );
  }

  Widget _body(List<ApprovalDelegation> given, List<ApprovalDelegation> got) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                style: AppTypography.bodyLarge.copyWith(
                  color: AppSemanticColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.space3),
              SeedButton(
                label: '다시 불러오기',
                variant: SeedButtonVariant.brandWeak,
                onPressed: _load,
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenGutter),
      children: [
        Text(
          '자리를 비우는 동안 결재를 대신 처리할 사람을 정해요. 대결로 처리한 결재에는 원래 결재자와 처리한 사람이 함께 남아요.',
          style: AppTypography.bodyMedium.copyWith(
            color: AppSemanticColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.space4),
        SeedButton(
          label: '대결 지정하기',
          variant: SeedButtonVariant.brandSolid,
          size: SeedButtonSize.large,
          onPressed: _create,
        ),
        const SizedBox(height: AppSpacing.space6),
        _section('내가 맡긴 대결', given, canRevoke: true, empty: '맡긴 대결이 없어요'),
        const SizedBox(height: AppSpacing.space6),
        _section('내가 맡은 대결', got, canRevoke: false, empty: '맡은 대결이 없어요'),
      ],
    );
  }

  Widget _section(
    String title,
    List<ApprovalDelegation> items, {
    required bool canRevoke,
    required String empty,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: AppTypography.titleSmall.copyWith(
            color: AppSemanticColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.space2),
        if (items.isEmpty)
          AppCard(
            child: Text(
              empty,
              style: AppTypography.bodyMedium.copyWith(
                color: AppSemanticColors.textTertiary,
              ),
            ),
          )
        else
          for (final d in items) ...[
            _DelegationCard(
              delegation: d,
              onRevoke: canRevoke && d.canRevoke ? () => _revoke(d) : null,
            ),
            const SizedBox(height: AppSpacing.space2),
          ],
      ],
    );
  }
}

class _DelegationCard extends StatelessWidget {
  const _DelegationCard({required this.delegation, this.onRevoke});

  final ApprovalDelegation delegation;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    final d = delegation;
    final active = d.isActive;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${d.fromName} → ${d.toName}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleSmall.copyWith(
                    color: AppSemanticColors.textPrimary,
                  ),
                ),
              ),
              if (onRevoke != null)
                // 글자 단추 — 터치 영역만 48px로 넓히고 겉모습은 가볍게
                TextButton(
                  onPressed: onRevoke,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(
                      AppSpacing.minTouchTarget,
                      AppSpacing.minTouchTarget,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.space2,
                    ),
                    foregroundColor: AppSemanticColors.statusErrorText,
                  ),
                  child: Text('철회', style: AppTypography.labelLarge),
                ),
            ],
          ),
          Text(
            d.status,
            style: AppTypography.labelStrong.copyWith(
              color: active
                  ? AppSemanticColors.brandWeakForeground
                  : d.isRevoked
                  ? AppSemanticColors.statusErrorText
                  : AppSemanticColors.textTertiary,
            ),
          ),
          const SizedBox(height: AppSpacing.space1),
          Text(
            d.scopeText,
            style: AppTypography.bodyMedium.copyWith(
              color: AppSemanticColors.textSecondary,
            ),
          ),
          Text(
            delegationPeriodText(d.startAt, d.endAt),
            style: AppTypography.bodySmall.copyWith(
              color: AppSemanticColors.textTertiary,
            ),
          ),
          if (d.reason != null && d.reason!.trim().isNotEmpty)
            Text(
              d.reason!.trim(),
              style: AppTypography.bodySmall.copyWith(
                color: AppSemanticColors.textTertiary,
              ),
            ),
        ],
      ),
    );
  }
}
