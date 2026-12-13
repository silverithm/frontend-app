import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/attendance.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_lines.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/attendance_map.dart';
import '../widgets/attendance/carev_map_view.dart';
import '../widgets/common/app_empty_state.dart';
import '../widgets/common/app_pressable.dart';
import '../widgets/common/app_search_bar.dart';
import '../widgets/common/app_tag.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';

/// 관리자 "어르신 댁 위치" — 위쪽 지도(이름·주소) + 아래 찾기·목록. 보기만 한다(위치 정하기는 웹).
class AdminAttendanceHomesScreen extends StatefulWidget {
  const AdminAttendanceHomesScreen({super.key, this.apiService});

  final ApiService? apiService;

  @override
  State<AdminAttendanceHomesScreen> createState() =>
      _AdminAttendanceHomesScreenState();
}

class _AdminAttendanceHomesScreenState
    extends State<AdminAttendanceHomesScreen> {
  late final ApiService _api = widget.apiService ?? ApiService();
  final _search = TextEditingController();
  final _scroll = ScrollController();

  HomeLocations? _homes;
  AttendanceSite? _site;
  bool _loading = true;
  bool _failed = false;
  String _keyword = '';
  HomeListFilter _filter = HomeListFilter.all;
  int? _selectedId;
  String _fit = 'all';

  static const double _rowHeight = 64;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final res = await _api.getAttendanceHomes();
      // 센터 위치는 못 받아도 지도는 그린다
      AttendanceSite? site;
      try {
        site = AttendanceSite.fromJson(await _api.getAttendanceSite());
      } catch (e) {
        debugPrint('[Attendance] 센터 위치 불러오기 실패: $e');
      }
      if (!mounted) return;
      setState(() {
        _homes = HomeLocations.fromJson(res);
        _site = site;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[Attendance] 어르신 댁 위치 불러오기 실패: $e');
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  List<HomeLocation> get _visible =>
      filterHomes(_homes?.rows ?? const [], keyword: _keyword, filter: _filter);

  /// 목록 줄을 눌렀다 → 지도에서 그 댁을 강조
  void _selectFromList(HomeLocation h) {
    setState(() {
      _selectedId = h.elderlyId;
      _fit = h.hasLocation ? 'selected' : 'none';
    });
  }

  /// 지도 점을 눌렀다 → 목록 줄 선택 + 그 줄로 스크롤 (지도는 그대로 둔다)
  void _selectFromMap(int id) {
    if (!mounted) return;
    setState(() {
      _selectedId = id;
      _fit = 'none';
    });
    final i = _visible.indexWhere((h) => h.elderlyId == id);
    if (i >= 0 && _scroll.hasClients) {
      // 줄 높이는 글자 크기를 따라가므로 글자 배율을 곱해 어림한다
      final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
      final target = (i * _rowHeight * scale).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      _scroll.animateTo(
        target,
        duration: AppTransitions.normal,
        curve: Curves.easeOut,
      );
    }
  }

  /// 지도 센터 핀 이름 — 기관 이름, 없으면 '센터'
  String get _centerLabel {
    try {
      final name = context.read<AuthProvider>().currentUser?.company?.name;
      if (name != null && name.trim().isNotEmpty) return name.trim();
    } catch (_) {}
    return '센터';
  }

  Map<String, dynamic>? get _payload {
    final h = _homes;
    if (h == null) return null;
    return adminMapPayload(
      homes: h.rows,
      site: _site,
      centerLabel: _centerLabel,
      selectedId: _selectedId,
      homeRadiusM: h.radiusM,
      fit: _fit,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: const CareVAppBar(title: '어르신 댁 위치'),
      body: _loading && _homes == null
          ? const Center(child: CircularProgressIndicator())
          : _failed && _homes == null
          ? _failedView()
          : _content(),
    );
  }

  Widget _failedView() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '어르신 댁 위치를 불러오지 못했어요',
          style: AppTypography.bodyLarge.copyWith(
            color: AppSemanticColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.space3),
        SeedButton(
          label: '다시 불러오기',
          variant: SeedButtonVariant.neutralWeak,
          onPressed: _load,
        ),
      ],
    ),
  );

  Widget _content() {
    final homes = _homes!;
    final rows = _visible;
    // 지도와 목록은 반반 — 지도가 더 크면 목록 보기가 불편하다(웹도 같은 높이).
    // 폰 글자를 크게 쓰면 목록 줄이 커지니 목록 쪽을 더 준다(2:3).
    final bigText = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    return Column(
      children: [
        Expanded(
          flex: bigText ? 2 : 1,
          child: CarevMapView(payload: _payload, onSelect: _selectFromMap),
        ),
        Expanded(
          flex: bigText ? 3 : 1,
          child: Column(
            children: [
              AppSearchBar(
                controller: _search,
                label: '어르신 찾기',
                placeholder: '이름이나 주소로 찾기',
                onChanged: (v) => setState(() => _keyword = v),
                onClear: () {
                  _search.clear();
                  setState(() => _keyword = '');
                },
                child: _summaryRow(homes),
              ),
              Expanded(
                child: rows.isEmpty
                    ? const AppEmptyState(
                        icon: Icons.search_off_rounded,
                        title: '찾는 어르신이 없어요',
                      )
                    : ListView.builder(
                        controller: _scroll,
                        itemCount: rows.length,
                        itemBuilder: (_, i) => _HomeRow(
                          home: rows[i],
                          selected: rows[i].elderlyId == _selectedId,
                          onTap: () => _selectFromList(rows[i]),
                        ),
                      ),
              ),
              // 안내는 목록 밖에 따로 — 글자가 커져도 줄 높이를 건드리지 않는다
              _footnote(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(HomeLocations h) {
    final missing = h.missing;
    return Row(
      children: [
        Expanded(
          child: Text(
            '위치 있음 ${h.located} · 없음 $missing',
            style: AppTypography.bodySmall.copyWith(
              color: AppSemanticColors.textSecondary,
            ),
          ),
        ),
        if (missing > 0)
          AppPressable(
            onTap: () => setState(
              () => _filter = _filter == HomeListFilter.missing
                  ? HomeListFilter.all
                  : HomeListFilter.missing,
            ),
            semanticLabel: _filter == HomeListFilter.missing
                ? '위치 없음만 보기 끄기'
                : '위치 없는 어르신만 보기',
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space3,
                vertical: AppSpacing.space1,
              ),
              decoration: BoxDecoration(
                color: _filter == HomeListFilter.missing
                    ? AppSemanticColors.statusWarningText
                    : AppSemanticColors.statusWarningBackground,
                borderRadius: BorderRadius.circular(AppBorderRadius.full),
              ),
              child: Text(
                '위치 없음 $missing',
                style: AppTypography.labelMedium.copyWith(
                  color: _filter == HomeListFilter.missing
                      ? AppSemanticColors.textInverse
                      : AppSemanticColors.statusWarningText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _footnote() => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.space4,
      AppSpacing.space2,
      AppSpacing.space4,
      AppSpacing.space2,
    ),
    child: Text(
      '여기서는 보기만 할 수 있어요. 위치를 정하거나 바꾸는 일은 웹 관리자 화면에서 해 주세요.',
      style: AppTypography.bodySmall.copyWith(
        color: AppSemanticColors.textTertiary,
      ),
    ),
  );
}

class _HomeRow extends StatelessWidget {
  const _HomeRow({
    required this.home,
    required this.selected,
    required this.onTap,
  });

  final HomeLocation home;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final address = homeAddressLine(home);
    return AppPressable(
      onTap: onTap,
      pressedScale: 1,
      semanticLabel:
          '${home.name}, $address, ${home.hasLocation ? '위치 있음' : '위치 없음'}',
      child: Container(
        decoration: BoxDecoration(
          color: selected
              ? AppSemanticColors.surfaceSelected
              : AppSemanticColors.surfaceCard,
          border: const Border(bottom: BorderSide(color: AppLines.rowColor)),
        ),
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4,
          vertical: AppSpacing.space2,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    home.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppSemanticColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySmall.copyWith(
                      color: home.address == null && home.placeAddress == null
                          ? AppSemanticColors.textTertiary
                          : AppSemanticColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.space2),
            AppTag(
              label: home.hasLocation ? '위치 있음' : '위치 없음',
              tone: home.hasLocation ? AppTagTone.success : AppTagTone.warning,
            ),
          ],
        ),
      ),
    );
  }
}
