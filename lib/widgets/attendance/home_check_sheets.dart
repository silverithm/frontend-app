import 'package:flutter/material.dart';

import '../../models/attendance.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../common/app_card.dart';
import '../common/app_search_bar.dart' show matchesKeyword;
import '../common/app_sheet_frame.dart';
import '../seed/seed_button.dart';
import '../seed/seed_text_field.dart';

/// 위치를 읽고 서버에 묻는 동안 보이는 시트 — 닫을 수 없고, 끝나면 흐름이 닫는다.
class HomeCheckingSheet extends StatelessWidget {
  const HomeCheckingSheet({super.key, this.registering = false});

  /// 등록 중이면 문구만 바뀐다
  final bool registering;

  static Future<void> show(
    BuildContext context, {
    bool registering = false,
  }) async {
    await showAppSheet<void>(
      context,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => HomeCheckingSheet(registering: registering),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AppSheetFrame(
        children: [
          Row(
            key: const ValueKey('home-checking'),
            children: [
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: AppSemanticColors.interactivePrimaryDefault,
                ),
              ),
              const SizedBox(width: AppSpacing.space4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      registering ? '위치를 등록하는 중' : '위치 확인 중',
                      style: AppTypography.heading5.copyWith(
                        color: AppSemanticColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space0_5),
                    Text(
                      registering
                          ? '지금 서 있는 곳을 저장하고 있어요.'
                          : '어르신 댁 근처인지 확인하고 있어요.',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppSemanticColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space3),
        ],
      ),
    );
  }
}

/// 위치 없는 어르신 고르기 — 이름 검색. 돌려주는 값: 고른 어르신(닫으면 null).
class HomeElderPickerSheet extends StatefulWidget {
  const HomeElderPickerSheet({super.key, required this.load});

  /// 위치 없는 어르신 목록을 불러온다(실패하면 던진다)
  final Future<List<UnregisteredElder>> Function() load;

  static Future<UnregisteredElder?> show(
    BuildContext context, {
    required Future<List<UnregisteredElder>> Function() load,
  }) {
    return showAppSheet<UnregisteredElder>(
      context,
      builder: (_) => HomeElderPickerSheet(load: load),
    );
  }

  @override
  State<HomeElderPickerSheet> createState() => _HomeElderPickerSheetState();
}

class _HomeElderPickerSheetState extends State<HomeElderPickerSheet> {
  final _controller = TextEditingController();
  List<UnregisteredElder>? _elders;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final list = await widget.load();
      if (!mounted) return;
      setState(() => _elders = list);
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final elders = _elders;
    final keyword = _controller.text;
    final shown = elders == null
        ? const <UnregisteredElder>[]
        : [
            for (final e in elders)
              if (matchesKeyword(keyword, [e.name])) e,
          ];
    return AppSheetFrame(
      title: '어느 어르신 댁인가요?',
      message: '위치가 아직 없는 어르신이에요. 지금 서 있는 곳이 그 댁 앞이어야 해요.',
      children: [
        const SizedBox(height: AppSpacing.space3),
        if (_failed)
          _PickerNote(
            text: '목록을 불러오지 못했어요.',
            action: SeedButton(
              label: '다시 불러오기',
              variant: SeedButtonVariant.neutralWeak,
              onPressed: _load,
            ),
          )
        else if (elders == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.space6),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
            ),
          )
        else if (elders.isEmpty)
          const _PickerNote(text: '위치가 없는 어르신이 없어요. 모두 등록돼 있어요.')
        else ...[
          // 줄을 꽉 채운 검색칸
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              final hasText = value.text.isNotEmpty;
              return SeedTextField(
                label: '어르신 이름 검색',
                showLabel: false,
                controller: _controller,
                placeholder: '어르신 이름 검색',
                prefixIcon: Icons.search,
                suffixIcon: hasText ? Icons.clear : null,
                onSuffixIconTap: hasText ? _controller.clear : null,
                onChanged: (_) => setState(() {}),
              );
            },
          ),
          const SizedBox(height: AppSpacing.space2),
          if (shown.isEmpty)
            const _PickerNote(text: '찾는 이름이 없어요.')
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.42,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: shown.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: AppSpacing.space1_5),
                itemBuilder: (_, i) {
                  final e = shown[i];
                  return AppCard(
                    key: ValueKey('home-elder-${e.elderlyId}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.space4,
                      vertical: AppSpacing.space3,
                    ),
                    onTap: () => Navigator.of(context).pop(e),
                    semanticLabel: '${e.name} 어르신 선택',
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${e.name} 어르신',
                            style: AppTypography.bodyLarge.copyWith(
                              color: AppSemanticColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: AppSemanticColors.textTertiary,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ],
    );
  }
}

class _PickerNote extends StatelessWidget {
  const _PickerNote({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.space3),
          child: Text(
            text,
            style: AppTypography.bodyMedium.copyWith(
              color: AppSemanticColors.textSecondary,
            ),
          ),
        ),
        if (action != null) action!,
      ],
    );
  }
}

/// "여기를 박말순 어르신 댁으로 등록할까요?" — 돌려주는 값: true = 등록.
class HomeRegisterConfirmSheet extends StatelessWidget {
  const HomeRegisterConfirmSheet({super.key, required this.elder});

  final UnregisteredElder elder;

  static Future<bool?> show(
    BuildContext context, {
    required UnregisteredElder elder,
  }) {
    return showAppSheet<bool>(
      context,
      builder: (_) => HomeRegisterConfirmSheet(elder: elder),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppSheetFrame(
      title: '여기를 ${elder.name} 어르신 댁으로 등록할까요?',
      message:
          '지금 서 있는 위치가 ${elder.name} 어르신 댁 위치로 저장돼요. '
          '댁 바로 앞에서만 등록해 주세요.',
      actions: AppSheetActions(
        cancel: SeedButton(
          label: '취소',
          variant: SeedButtonVariant.neutralWeak,
          size: SeedButtonSize.large,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        confirm: SeedButton(
          key: const ValueKey('home-register-confirm'),
          label: '등록하고 출퇴근 찍기',
          size: SeedButtonSize.large,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ),
    );
  }
}

/// A3 — "출근하기" 뒤에 뜨는 방식 고르기. 돌려주는 값: 'qr' | 'home'.
class AttendanceWayPickerSheet extends StatelessWidget {
  const AttendanceWayPickerSheet({super.key, required this.actionLabel});

  /// "출근하기" · "퇴근하기"
  final String actionLabel;

  static Future<String?> show(
    BuildContext context, {
    required String actionLabel,
  }) {
    return showAppSheet<String>(
      context,
      builder: (_) => AttendanceWayPickerSheet(actionLabel: actionLabel),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget tile(String key, IconData icon, String title, String sub) {
      return AppCard(
        key: ValueKey(key),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4,
          vertical: AppSpacing.space3_5,
        ),
        onTap: () => Navigator.of(context).pop(key == 'way-qr' ? 'qr' : 'home'),
        semanticLabel: title,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppSemanticColors.surfaceSelected,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 22,
                color: AppSemanticColors.interactivePrimaryDefault,
              ),
            ),
            const SizedBox(width: AppSpacing.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppSemanticColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    sub,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppSemanticColors.textTertiary,
            ),
          ],
        ),
      );
    }

    return AppSheetFrame(
      title: '어디서 $actionLabel?',
      children: [
        const SizedBox(height: AppSpacing.space4),
        tile(
          'way-qr',
          Icons.qr_code_scanner_rounded,
          '센터에서 (QR 찍기)',
          '센터에 붙은 QR을 찍어요',
        ),
        const SizedBox(height: AppSpacing.space2),
        tile(
          'way-home',
          Icons.location_on_outlined,
          '어르신 댁 근처에서',
          '지금 위치로 확인해요',
        ),
      ],
    );
  }
}
