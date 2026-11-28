import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/approval.dart';
import 'package:frontend_app/utils/approval_list_filter.dart';

ApprovalRequest _doc(int id, int templateId, String? templateName) =>
    ApprovalRequest.fromJson({
      'id': id,
      'companyId': 1,
      'templateId': templateId,
      if (templateName != null) 'templateName': templateName,
      'title': '문서$id',
      'requesterId': '7',
      'requesterName': '기안자',
      'status': 'APPROVED',
      'createdAt': '2026-10-20T09:00:00',
      'updatedAt': '2026-10-20T09:00:00',
    });

void main() {
  group('결재 관리 기간', () {
    test('1개월은 서버 기본값이라 날짜를 보내지 않는다', () {
      final now = DateTime(2026, 11, 28);
      expect(ApprovalPeriod.month1.startDateParam(now), isNull);
      expect(ApprovalPeriod.month1.endDateParam(now), isNull);
    });

    test('3·6개월·1년은 오늘까지, 시작은 N달 앞 같은 날', () {
      final now = DateTime(2026, 11, 28);
      expect(ApprovalPeriod.month3.startDateParam(now), '2026-08-28');
      expect(ApprovalPeriod.month6.startDateParam(now), '2026-05-28');
      expect(ApprovalPeriod.year1.startDateParam(now), '2025-11-28');
      expect(ApprovalPeriod.year1.endDateParam(now), '2026-11-28');
    });

    test('그 달에 같은 날이 없으면 말일 — 서버 minusMonths와 같다', () {
      expect(ApprovalPeriod.month3.startDateParam(DateTime(2026, 5, 31)), '2026-02-28');
      expect(ApprovalPeriod.month6.startDateParam(DateTime(2026, 8, 31)), '2026-02-28');
      expect(ApprovalPeriod.month3.startDateParam(DateTime(2028, 5, 31)), '2028-02-29');
      expect(ApprovalPeriod.month3.startDateParam(DateTime(2026, 2, 15)), '2025-11-15');
    });

    test('넓히기만 한다 — 기간이 길수록 시작일이 앞선다', () {
      final now = DateTime(2026, 3, 31);
      final starts = [ApprovalPeriod.month3, ApprovalPeriod.month6, ApprovalPeriod.year1]
          .map((p) => p.startDateParam(now)!)
          .toList();
      expect(starts, ['2025-12-31', '2025-09-30', '2025-03-31']);
    });
  });

  group('양식 거르기', () {
    test('받은 문서에 있는 양식만, 많은 순(같으면 이름순), 이름 없는 옛 응답은 뺀다', () {
      final options = approvalTemplateOptions([
        _doc(1, 10, '휴가신청서'),
        _doc(2, 20, '업무일지'),
        _doc(3, 20, '업무일지'),
        _doc(4, 30, '기안서'),
        _doc(5, 40, null),
      ]);
      expect(options.map((o) => '${o.name}:${o.count}'), ['업무일지:2', '기안서:1', '휴가신청서:1']);
      expect(options.first.templateId, 20);
    });

    test('칩 이름은 10글자에서 줄인다', () {
      expect(shortTemplateLabel('업무일지'), '업무일지');
      expect(shortTemplateLabel('노인요양시설 급여제공기록지 양식'), '노인요양시설 급여제…');
    });

    test('templateName이 모델에 실리고 toJson·copyWith에서도 유지된다', () {
      final doc = _doc(1, 10, '휴가신청서');
      expect(doc.templateName, '휴가신청서');
      expect(ApprovalRequest.fromJson(doc.toJson()).templateName, '휴가신청서');
      expect(doc.copyWith(title: '새 제목').templateName, '휴가신청서');
    });
  });
}
