import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../widgets/attendance/carev_map_view.dart';
import '../widgets/common/carev_app_bar.dart';

/// 지도만 크게 — 직원이 '어르신 댁에서 멀어요' 뒤 '지도에서 보기'로 연다.
/// 내 위치(파란 점)·가장 가까운 댁(이름)·반경 원을 한 화면에 보인다.
class AttendanceMapScreen extends StatelessWidget {
  const AttendanceMapScreen({super.key, required this.payload, this.caption});

  final Map<String, dynamic> payload;

  /// 지도 아래 한 줄 — "가장 가까운 김순자 어르신 댁까지 182m예요."
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppSemanticColors.backgroundCanvas,
      appBar: const CareVAppBar(title: '지도에서 보기'),
      body: Column(
        children: [
          Expanded(child: CarevMapView(payload: payload)),
          if (caption != null)
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                color: AppSemanticColors.surfaceCard,
                padding: const EdgeInsets.all(AppSpacing.space4),
                child: Text(
                  caption!,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppSemanticColors.textPrimary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
