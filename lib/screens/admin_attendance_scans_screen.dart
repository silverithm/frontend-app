import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/attendance_scan_map.dart';
import '../widgets/attendance/carev_map_view.dart';
import '../widgets/common/carev_app_bar.dart';
import '../widgets/seed/seed_button.dart';

/// 관리자 — 그날 찍은 위치 지도. 기관 반경·출근/퇴근 핀(같은 자리는 숫자)·시간순 목록.
/// 지도는 웹과 같은 /app-map 페이지(WebView)를 쓴다. 거절된 시도는 '거절된 시도 보기'를 켰을 때만.
class AdminAttendanceScansScreen extends StatefulWidget {
  const AdminAttendanceScansScreen({super.key, required this.date, this.apiService});

  final String date;
  final ApiService? apiService;

  @override
  State<AdminAttendanceScansScreen> createState() =>
      _AdminAttendanceScansScreenState();
}

class _AdminAttendanceScansScreenState
    extends State<AdminAttendanceScansScreen> {
  late final ApiService _api = widget.apiService ?? ApiService();
  Map<String, dynamic>? _site;
  List<AttendanceScan> _scans = const [];
  List<Map<String, dynamic>> _homes = const [];
  bool _loading = true;
  bool _failed = false;
  bool _showAttempts = false;
  String? _clusterId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final r = await _api.getAttendanceScans(widget.date);
      if (!mounted) return;
      setState(() {
        _site = r['site'] is Map ? Map<String, dynamic>.from(r['site'] as Map) : null;
        _scans = [
          for (final s in (r['scans'] as List? ?? const []))
            if (s is Map) AttendanceScan.fromJson(Map<String, dynamic>.from(s)),
        ];
        _homes = [
          for (final h in (r['homes'] as List? ?? const []))
            if (h is Map && h['latitude'] is num && h['longitude'] is num)
              {
                'id': h['elderlyId'],
                'lat': h['latitude'],
                'lng': h['longitude'],
                'name': h['elderName'] ?? '어르신',
              },
        ];
        _loading = false;
      });
    } catch (e) {
      debugPrint('[AttendanceScans] 불러오기 실패: $e');
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  List<AttendanceScan> get _shown => visibleScans(_scans, _showAttempts);

  Map<String, dynamic> get _payload => scanMapPayload(
    site: _site,
    scans: _scans,
    showAttempts: _showAttempts,
    selectedClusterId: _clusterId,
    homes: _homes,
  );

  void _selectScan(AttendanceScan s) {
    if (!s.hasPosition) return;
    setState(() => _clusterId = clusterIdOf(clusterScans(_shown), s.id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: CareVAppBar(title: '찍은 위치 · ${widget.date}'),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '찍은 위치를 불러오지 못했어요',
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
    }
    if (_scans.isEmpty) {
      return Center(
        child: Text(
          '이 날은 찍은 기록이 없어요',
          style: AppTypography.bodyMedium.copyWith(
            color: AppSemanticColors.textSecondary,
          ),
        ),
      );
    }
    final shown = _shown;
    return Column(
      children: [
        Expanded(
          flex: 5,
          child: CarevMapView(
            payload: _payload,
            onScanSelect: (id) =>
                setState(() => _clusterId = _clusterId == id ? null : id),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space4,
            vertical: AppSpacing.space2,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '기록 ${shown.length}건',
                  style: AppTypography.labelMedium.copyWith(
                    color: AppSemanticColors.textSecondary,
                  ),
                ),
              ),
              SeedButton(
                label: _showAttempts ? '거절된 시도 숨기기' : '거절된 시도 보기',
                variant: SeedButtonVariant.neutralWeak,
                onPressed: () => setState(() {
                  _showAttempts = !_showAttempts;
                  _clusterId = null;
                }),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 4,
          child: shown.isEmpty
              ? Center(
                  child: Text(
                    '보일 기록이 없어요',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppSemanticColors.textSecondary,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: AppSpacing.space6),
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) => _row(shown[i]),
                ),
        ),
      ],
    );
  }

  Widget _row(AttendanceScan s) {
    final selected = _clusterId != null &&
        clusterIdOf(clusterScans(_shown), s.id) == _clusterId;
    return InkWell(
      onTap: s.hasPosition ? () => _selectScan(s) : null,
      child: Container(
        color: selected ? AppSemanticColors.backgroundTertiary : null,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4,
          vertical: AppSpacing.space3,
        ),
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            SizedBox(
              width: 48,
              child: Text(
                s.time,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppSemanticColors.textPrimary,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.admin ? '${s.name} (관리자)' : s.name,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppSemanticColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    s.label.split(' · ').skip(1).join(' · ') +
                        (s.hasPosition ? '' : ' · 위치 없음'),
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
    );
  }
}
