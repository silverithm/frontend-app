import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/attendance_view.dart';
import '../common/app_input.dart';
import '../common/app_pressable.dart';
import '../common/app_sheet_frame.dart';
import '../seed/seed_button.dart';

/// 고치기 시트가 고칠 사람·날 — 직원은 memberId, 관리자 계정은 personId("admin_3")
class AttendanceEditTarget {
  const AttendanceEditTarget({
    this.memberId,
    this.personId,
    required this.name,
    required this.date,
    this.periods = const [],
    this.checkIn,
    this.checkOut,
    this.note,
  });

  final String? memberId;
  final String? personId;
  final String name;

  /// "YYYY-MM-DD"
  final String date;
  final List<EditPeriod> periods;

  /// 구간을 모르는 옛 서버용 — 첫 출근·마지막 퇴근
  final String? checkIn;
  final String? checkOut;
  final String? note;
}

/// 관리자 "출퇴근 시간 고치기" 시트 — 구간 줄(출근·퇴근 칸을 누르면 시계), 메모, 저장.
/// 저장하면 true로 닫힌다.
class AttendanceEditSheet extends StatefulWidget {
  const AttendanceEditSheet({
    super.key,
    required this.target,
    required this.api,
  });

  final AttendanceEditTarget target;
  final ApiService api;

  static Future<bool> show(
    BuildContext context, {
    required AttendanceEditTarget target,
    required ApiService api,
  }) async {
    final saved = await showAppSheet<bool>(
      context,
      builder: (_) => AttendanceEditSheet(target: target, api: api),
    );
    return saved == true;
  }

  @override
  State<AttendanceEditSheet> createState() => _AttendanceEditSheetState();
}

class _AttendanceEditSheetState extends State<AttendanceEditSheet> {
  late List<EditPeriod> _rows;
  late final TextEditingController _note;
  bool _saving = false;
  String? _error;

  /// 시계를 띄운 칸 — 테두리를 틸로
  ({int row, bool isIn})? _active;

  @override
  void initState() {
    super.initState();
    final t = widget.target;
    _rows = t.periods.isNotEmpty
        ? [...t.periods]
        : [EditPeriod(inTime: t.checkIn ?? '', outTime: t.checkOut ?? '')];
    _note = TextEditingController(text: t.note ?? '');
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(int row, bool isIn) async {
    final current = isIn ? _rows[row].inTime : _rows[row].outTime;
    // "24:00" 같은 값은 시계가 못 받는다(assertion) — 범위 밖이면 9시로
    final m = isValidClock(current)
        ? RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(current)
        : null;
    final initial = m == null
        ? const TimeOfDay(hour: 9, minute: 0)
        : TimeOfDay(
            hour: int.parse(m.group(1)!),
            minute: int.parse(m.group(2)!),
          );
    setState(() => _active = (row: row, isIn: isIn));
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: isIn ? '출근 시간' : '퇴근 시간',
      cancelText: '취소',
      confirmText: '확인',
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted) return;
    setState(() {
      _active = null;
      if (picked == null) return;
      final text =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      _rows[row] = isIn
          ? _rows[row].copyWith(inTime: text)
          : _rows[row].copyWith(outTime: text);
      _error = null;
    });
  }

  void _clearOut(int row) {
    setState(() => _rows[row] = EditPeriod(inTime: _rows[row].inTime));
  }

  void _removeRow(int row) {
    setState(() {
      _rows.removeAt(row);
      if (_rows.isEmpty) _rows.add(const EditPeriod());
    });
  }

  void _addRow() {
    if (_rows.length >= maxEditPeriods) return;
    setState(() => _rows.add(const EditPeriod()));
  }

  bool get _hadAnything =>
      widget.target.periods.any((p) => !p.isBlank) ||
      widget.target.checkIn != null ||
      widget.target.checkOut != null;

  Future<void> _save() async {
    final check = checkEditPeriods(_rows);
    if (check.isEmpty && !_hadAnything) return;
    if (!check.canSave) return;
    // 메모: 건드리지 않았으면(원래 비었고 그대로 비어 있으면) 보내지 않아 유지한다
    final text = _note.text.trim();
    final original = widget.target.note ?? '';
    final String? note = text == original ? null : text;
    final body = buildEditBody(
      memberId: widget.target.memberId,
      personId: widget.target.personId,
      date: widget.target.date,
      periods: _rows,
      note: note,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.updateAttendanceRecord(body);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message.isEmpty ? '저장하지 못했어요. 다시 눌러 주세요.' : e.message;
      });
    } catch (e) {
      debugPrint('[Attendance] 시간 고치기 실패: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '저장하지 못했어요. 네트워크를 확인하고 다시 눌러 주세요.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.target;
    final check = checkEditPeriods(_rows);
    final warnings = editWarnings(check);
    final canSave =
        !_saving && check.canSave && (_hadAnything || !check.isEmpty);
    return AppSheetFrame(
      title: '출퇴근 시간 고치기',
      actions: AppSheetActions(
        cancel: SeedButton(
          label: '취소',
          variant: SeedButtonVariant.neutralWeak,
          size: SeedButtonSize.large,
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        ),
        confirm: SeedButton(
          key: const ValueKey('attendance-edit-save'),
          label: '저장',
          size: SeedButtonSize.large,
          isLoading: _saving,
          isDisabled: !canSave,
          onPressed: _save,
        ),
      ),
      children: [
        const SizedBox(height: AppSpacing.space1),
        Text.rich(
          TextSpan(
            style: AppTypography.bodyMedium.copyWith(
              color: AppSemanticColors.textSecondary,
            ),
            children: [
              TextSpan(
                text: t.name,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppSemanticColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(text: '님 · ${dateLabelOf(t.date)}'),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.space3),
        for (var i = 0; i < _rows.length; i++) _periodRow(i),
        if (_rows.length < maxEditPeriods)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.space1),
            child: _AddRowButton(onTap: _addRow),
          ),
        const SizedBox(height: AppSpacing.space3),
        AppInput(
          label: '고친 이유 (메모)',
          controller: _note,
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: AppSpacing.space1),
        Text(
          '시간 칸을 누르면 시계가 떠요. 고친 기록은 ‘직접 입력’으로 표시돼요.',
          style: AppTypography.bodySmall.copyWith(
            color: AppSemanticColors.textTertiary,
          ),
        ),
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.space2),
          for (final w in warnings)
            Text(
              w,
              style: AppTypography.bodySmall.copyWith(
                color: AppSemanticColors.statusWarningText,
              ),
            ),
        ],
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.space2),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: AppTypography.bodySmall.copyWith(
                color: AppSemanticColors.statusErrorText,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _periodRow(int i) {
    final r = _rows[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${i + 1}번째 근무',
                  style: AppTypography.labelLarge.copyWith(
                    color: AppSemanticColors.textSecondary,
                  ),
                ),
              ),
              if (i > 0)
                AppPressable(
                  onTap: () => _removeRow(i),
                  semanticLabel: '${i + 1}번째 근무 빼기',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.space1,
                    ),
                    child: Text(
                      '이 근무 빼기',
                      style: AppTypography.labelLarge.copyWith(
                        color: AppSemanticColors.statusErrorText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.space1),
          Row(
            children: [
              Expanded(
                child: _TimeField(
                  label: '출근',
                  value: r.inTime,
                  active: _active == (row: i, isIn: true),
                  onTap: () => _pick(i, true),
                ),
              ),
              const SizedBox(width: AppSpacing.space2),
              Expanded(
                child: _TimeField(
                  label: '퇴근',
                  value: r.outTime,
                  active: _active == (row: i, isIn: false),
                  onTap: () => _pick(i, false),
                  onClear: r.outTime.isEmpty ? null : () => _clearOut(i),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.value,
    required this.active,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String value;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final empty = value.isEmpty;
    return AppPressable(
      onTap: onTap,
      semanticLabel: '$label ${empty ? '비어 있음' : value}. 눌러서 시간 고르기',
      pressedScale: 0.99,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4,
          vertical: AppSpacing.space2,
        ),
        decoration: BoxDecoration(
          color: AppSemanticColors.surfaceDefault,
          borderRadius: BorderRadius.circular(AppBorderRadius.control),
          border: Border.all(
            color: active
                ? AppSemanticColors.borderFocus
                : AppSemanticColors.borderDefault,
            width: active ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
                  Text(
                    empty ? '--:--' : value,
                    style: AppTypography.heading5.copyWith(
                      color: empty
                          ? AppSemanticColors.textDisabled
                          : AppSemanticColors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            if (onClear != null)
              AppPressable(
                onTap: onClear,
                semanticLabel: '$label 시간 지우기',
                child: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppSemanticColors.textTertiary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AddRowButton extends StatelessWidget {
  const _AddRowButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      semanticLabel: '근무 시간 추가',
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppBorderRadius.control),
          border: Border.all(color: AppSemanticColors.statusSuccessBorder),
        ),
        child: Text(
          '+ 근무 시간 추가 (오전·오후 따로)',
          style: AppTypography.labelLarge.copyWith(
            color: AppSemanticColors.interactivePrimaryDefault,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
