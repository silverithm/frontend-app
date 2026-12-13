import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/approval.dart';
import 'package:frontend_app/utils/api_response_parser.dart';
import 'package:frontend_app/utils/doc_editor.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:frontend_app/services/api_service.dart';

Map<String, dynamic> _requestJson({Map<String, dynamic>? extra}) => {
  'id': 7,
  'companyId': 1,
  'templateId': 3,
  'title': '업무 보고',
  'requesterId': '12',
  'requesterName': '김민수',
  'status': 'DRAFT',
  'createdAt': '2026-12-14T09:00:00',
  'updatedAt': '2026-12-14T09:00:00',
  ...?extra,
};

http.Response _json(Object body, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  group('모델 — 옛 응답과 새 응답', () {
    test('옛 칸 조립식 응답은 문서형 값이 모두 비어 있다', () {
      final r = ApprovalRequest.fromJson(
        _requestJson(
          extra: {
            'formData': {'name': '홍길동'},
          },
        ),
      );
      expect(r.docRev, isNull);
      expect(r.docBlockedMessage, isNull);
      expect(r.docHtml, isNull);
      expect(r.isDoc, isFalse);
      expect(r.isDocBlocked, isFalse);
    });

    test('문서형 상세 — docRev와 본문(__doc)', () {
      final r = ApprovalRequest.fromJson(
        _requestJson(
          extra: {
            'docRev': 4,
            'formData': jsonEncode({'__v': 1, '__doc': '<p>안녕</p>'}),
          },
        ),
      );
      expect(r.docRev, 4);
      expect(r.docHtml, '<p>안녕</p>');
      expect(r.isDoc, isTrue);
      expect(r.isDocBlocked, isFalse);
    });

    test('구버전 앱이라 서버가 가린 문서 — 안내 문구가 있고 본문은 없다', () {
      final r = ApprovalRequest.fromJson(
        _requestJson(
          extra: {
            'formData': {'__blocked': true},
            'docBlockedMessage': '이 문서는 새 버전 앱이나 웹에서 볼 수 있어요',
          },
        ),
      );
      expect(r.isDocBlocked, isTrue);
      expect(r.docHtml, isNull);
      expect(r.docBlockedMessage, '이 문서는 새 버전 앱이나 웹에서 볼 수 있어요');
    });

    test('copyWith가 문서형 값을 지우지 않는다', () {
      final r = ApprovalRequest.fromJson(
        _requestJson(extra: {'docRev': 2, 'docBlockedMessage': '막힘'}),
      ).copyWith(title: '바꿈');
      expect(r.docRev, 2);
      expect(r.docBlockedMessage, '막힘');
    });

    test('양식 — templateType doc, 본문·가로/세로·보호', () {
      final t = ApprovalTemplate.fromJson({
        'id': 3,
        'companyId': 1,
        'name': '업무 보고서',
        'templateType': 'doc',
        'formSchema': jsonEncode({
          'kind': 'doc',
          'v': 1,
          'docHtml': '<table></table>',
          'orientation': 'landscape',
          'protectHeaders': false,
        }),
        'createdAt': '2026-12-14T09:00:00',
        'updatedAt': '2026-12-14T09:00:00',
      });
      expect(t.isDoc, isTrue);
      expect(t.docHtml, '<table></table>');
      expect(t.docOrientation, 'landscape');
      expect(t.docProtectHeaders, isFalse);
      expect(t.formFields, isEmpty); // 칸 조립식 필드는 없다
    });

    test('옛 양식(form)은 문서형이 아니다', () {
      final t = ApprovalTemplate.fromJson({
        'id': 1,
        'companyId': 1,
        'name': '휴가',
        'templateType': 'form',
        'formSchema': {'fields': []},
        'createdAt': '2026-12-14T09:00:00',
        'updatedAt': '2026-12-14T09:00:00',
      });
      expect(t.isDoc, isFalse);
      expect(t.docHtml, isNull);
      expect(t.docOrientation, 'portrait');
      expect(t.docProtectHeaders, isTrue);
    });
  });

  group('X-Carev-Doc 머리글', () {
    test('결재 요청에 머리글이 붙는다', () async {
      late http.Request seen;
      final client = MockClient((req) async {
        seen = req;
        return _json({'approval': _requestJson()}, 200);
      });
      await http.runWithClient(
        () => ApiService().getApprovalRequestDetail(approvalId: 7),
        () => client,
      );
      expect(seen.headers['X-Carev-Doc'], '1');
    });

    test('임시저장 이어쓰기 — expectedDocRev를 보내고, 없으면 안 보낸다', () async {
      final bodies = <Map<String, dynamic>>[];
      final client = MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        return _json({'approval': _requestJson()}, 200);
      });
      await http.runWithClient(() async {
        await ApiService().updateApprovalDraft(
          approvalId: 7,
          templateId: 3,
          title: 't',
          formData: docFormData('<p>x</p>'),
          expectedDocRev: 4,
        );
        await ApiService().updateApprovalDraft(
          approvalId: 7,
          templateId: 3,
          title: 't',
          formData: {'a': 1},
        );
      }, () => client);
      expect(bodies[0]['expectedDocRev'], 4);
      expect(jsonDecode(bodies[0]['formData'] as String)['__v'], 1);
      expect(bodies[1].containsKey('expectedDocRev'), isFalse);
    });

    test('409 DOC_CONFLICT — 오류 코드와 serverRev가 예외에 실린다', () async {
      final client = MockClient(
        (req) async => _json({
          'error': '다른 곳에서 먼저 고쳤어요',
          'code': 'DOC_CONFLICT',
          'serverRev': 9,
        }, 409),
      );
      Object? caught;
      await http.runWithClient(() async {
        try {
          await ApiService().updateApprovalDraft(
            approvalId: 7,
            templateId: 3,
            title: 't',
            expectedDocRev: 4,
          );
        } catch (e) {
          caught = e;
        }
      }, () => client);
      final err = docErrorFromException(caught!);
      expect(err!.kind, DocErrorKind.conflict);
      expect(err.serverRev, 9);
      expect(err.message, '다른 곳에서 먼저 고쳤어요');
    });

    test('403 DOC_CLIENT_TOO_OLD — 토큰 갱신으로 돌려보내지 않고 바로 안내', () async {
      var calls = 0;
      final client = MockClient((req) async {
        calls++;
        return _json({
          'error': '이 문서는 새 버전 앱이나 웹에서 볼 수 있어요',
          'code': 'DOC_CLIENT_TOO_OLD',
        }, 403);
      });
      Object? caught;
      await http.runWithClient(() async {
        try {
          await ApiService().approveApprovalRequest(
            approvalId: 7,
            processedBy: '1',
            processedByName: '관리자',
          );
        } catch (e) {
          caught = e;
        }
      }, () => client);
      expect(calls, 1); // 갱신 뒤 재시도가 없다
      expect(docErrorFromException(caught!)!.kind, DocErrorKind.clientTooOld);
    });

    test('400 DOC_REQUIRED — 서버 문구를 그대로 보여 준다', () {
      final e = ApiParseException('‘담당자’를 입력해 주세요', 400, code: 'DOC_REQUIRED');
      final err = docErrorFromException(e)!;
      expect(err.kind, DocErrorKind.required);
      expect(err.message, '‘담당자’를 입력해 주세요');
    });

    test('문서형이 아닌 오류는 null — 평소 오류 처리로', () {
      expect(docErrorFromException(ApiParseException('x', 500)), isNull);
      expect(docErrorFromException(StateError('x')), isNull);
    });
  });

  group('CarevDoc 메시지 해석', () {
    test('ready · change · height · pickDate · toast', () {
      expect(parseCarevDocMessage('{"type":"ready"}'), isA<CarevDocReady>());
      final c =
          parseCarevDocMessage(
                '{"type":"change","html":"<p>a</p>","dirty":true}',
              )
              as CarevDocChange;
      expect(c.html, '<p>a</p>');
      expect(c.dirty, isTrue);
      final h =
          parseCarevDocMessage('{"type":"height","px":1234}') as CarevDocHeight;
      expect(h.px, 1234);
      final p =
          parseCarevDocMessage(
                '{"type":"pickDate","key":"start","value":"2026-12-14"}',
              )
              as CarevDocPickDate;
      expect(p.key, 'start');
      expect(p.value, '2026-12-14');
      final pn =
          parseCarevDocMessage('{"type":"pickDate","key":"start","value":null}')
              as CarevDocPickDate;
      expect(pn.value, isNull);
      final t =
          parseCarevDocMessage('{"type":"toast","text":" 안내 "}')
              as CarevDocToast;
      expect(t.text, '안내');
    });

    test('모르거나 깨진 메시지는 null — 조용히 무시', () {
      expect(parseCarevDocMessage('nope'), isNull);
      expect(parseCarevDocMessage('[]'), isNull);
      expect(parseCarevDocMessage('{"type":"zzz"}'), isNull);
      expect(parseCarevDocMessage('{"type":"change"}'), isNull);
      expect(parseCarevDocMessage('{"type":"height","px":-5}'), isNull);
      expect(parseCarevDocMessage('{"type":"height","px":"1"}'), isNull);
      expect(parseCarevDocMessage('{"type":"pickDate"}'), isNull);
      expect(parseCarevDocMessage('{"type":"toast","text":"  "}'), isNull);
    });

    test('높이 범위 — 터무니없는 값을 막는다', () {
      expect(clampDocHeight(5), 120);
      expect(clampDocHeight(1234), 1234);
      expect(clampDocHeight(9e9), 20000);
      expect(clampDocHeight(double.nan), 120);
    });
  });

  group('이동 허용 목록', () {
    bool ok(String u, {bool main = true}) =>
        isAllowedDocNavigation(u, isMainFrame: main);

    test('메인 프레임은 편집기 페이지뿐', () {
      expect(ok(docEditorUrl(edit: true)), isTrue);
      expect(ok(docEditorUrl(edit: false)), isTrue);
      expect(ok('https://carev.kr/doc-editor/x'), isTrue);
      expect(ok('about:blank'), isTrue);
      expect(ok('https://carev.kr/login'), isFalse);
      expect(ok('https://carev.kr/doc-editorx'), isFalse);
      expect(ok('http://carev.kr/doc-editor'), isFalse);
      expect(ok('https://carev.kr.evil.com/doc-editor'), isFalse);
      expect(ok('https://evil.example/doc-editor'), isFalse);
      expect(ok('javascript:alert(1)'), isFalse);
    });

    test('하위 프레임 이동은 막는다', () {
      expect(ok('https://fonts.example/x', main: false), isFalse);
    });

    test('주소 모양', () {
      expect(
        docEditorUrl(edit: true),
        'https://carev.kr/doc-editor?mode=edit&embed=1',
      );
      expect(
        docEditorUrl(edit: false),
        'https://carev.kr/doc-editor?mode=view&embed=1',
      );
    });
  });

  group('스크립트·내용', () {
    test('init 내용 — 계약서 §2 모양', () {
      final p = docInitPayload(
        edit: true,
        html: '<p>a</p>',
        orientation: 'landscape',
        protectHeaders: false,
      );
      expect(p, {
        'mode': 'edit',
        'html': '<p>a</p>',
        'orientation': 'landscape',
        'protectHeaders': false,
        'builder': false,
        'readOnly': false,
      });
      expect(docInitPayload(edit: false, html: '')['readOnly'], isTrue);
      expect(
        docInitPayload(edit: true, html: '', orientation: 'x')['orientation'],
        'portrait',
      );
    });

    test('U+2028·U+2029·따옴표·줄바꿈이 있어도 스크립트가 한 줄로 안전하다', () {
      final s = carevDocInitScript({'html': 'a b c"d\'e\nf'});
      expect(s.contains(' '), isFalse);
      expect(s.contains(' '), isFalse);
      expect(s, isNot(contains('\n')));
      expect(s, contains('__carevDocInit'));
      expect(s, contains('__carevDocQueue')); // 준비 전이면 줄에 쌓는다
    });

    test('날짜 칸 채우기 스크립트 — 키·값이 문자열로 이스케이프된다', () {
      final s = carevDocSetFieldScript('k"ey', '2026-12-14');
      expect(s, contains('__carevDocSetField("k\\"ey","2026-12-14")'));
    });

    test('본문 읽기 결과 — JSON 문자열이든 맨 글자든', () {
      expect(decodeDocHtmlResult('"<p>가</p>"'), '<p>가</p>');
      expect(decodeDocHtmlResult('<p>가</p>'), '<p>가</p>');
      expect(decodeDocHtmlResult(null), isNull);
      expect(decodeDocHtmlResult('null'), isNull);
    });

    test('formData — __v와 __doc', () {
      expect(docFormData('<p/>'), {'__v': 1, '__doc': '<p/>'});
    });

    test('날짜 글자', () {
      expect(docDateText(DateTime(2026, 1, 5)), '2026-01-05');
      expect(parseDocDate('2026-12-14'), DateTime(2026, 12, 14));
      expect(parseDocDate('2026-02-30'), isNull);
      expect(parseDocDate(null), isNull);
    });
  });

  group('양식 그대로인가 · 글자만 뽑기', () {
    test('공백 차이는 같은 것으로 본다', () {
      expect(
        isDocUnchanged(
          current: '<p>가 </p>\n',
          template: '<p>가 </p>',
          everChanged: true,
        ),
        isTrue,
      );
      expect(
        isDocUnchanged(
          current: '<p>가 나</p>',
          template: '<p>가</p>',
          everChanged: true,
        ),
        isFalse,
      );
    });

    test('편집기가 한 번도 바뀌었다고 알리지 않았으면 같은 것', () {
      expect(
        isDocUnchanged(
          current: '<p>다름</p>',
          template: '<p>x</p>',
          everChanged: false,
        ),
        isTrue,
      );
    });

    test('docPlainText — 표 칸 사이는 탭, 문단은 줄바꿈, 엔티티 풀기', () {
      final t = docPlainText(
        '<table><tr><th>이름</th><td>김&amp;이&nbsp;씨</td></tr></table><p>둘째<br>줄</p>',
      );
      expect(t, contains('이름\t김&이 씨'));
      expect(t, contains('둘째\n줄'));
      expect(t, isNot(contains('<')));
    });
  });

  test('DOC_BAD_BODY(400)도 해요체 안내로 바뀐다', () {
    final e = docErrorOf(400, 'DOC_BAD_BODY', 'bad');
    expect(e?.kind, DocErrorKind.other);
    expect(e?.message, docBadBodyMessage);
  });

  test('이동 허용 목록 — 하위 프레임·포트·인코딩된 경로·사용자 정보는 막는다', () {
    bool ok(String u, {bool main = true}) =>
        isAllowedDocNavigation(u, isMainFrame: main);
    expect(ok('https://carev.kr/doc-editor?mode=edit&embed=1'), isTrue);
    expect(ok('https://carev.kr:443/doc-editor'), isTrue);
    expect(ok('https://carev.kr:8443/doc-editor'), isFalse);
    expect(ok('https://carev.kr/doc-editor/%2e%2e/login'), isFalse);
    expect(ok('https://carev.kr/doc-editor/../login'), isFalse);
    expect(ok('https://user@carev.kr/doc-editor'), isFalse);
    expect(ok('https://evil.example/doc-editor'), isFalse);
    expect(ok('https://carev.kr/doc-editor', main: false), isFalse);
    expect(ok('data:text/html,<p>x</p>', main: false), isFalse);
    expect(ok('https://evil.example/', main: false), isFalse);
    expect(ok('about:blank', main: false), isTrue);
  });

  test('채널 메시지가 터무니없이 크면 읽지 않는다', () {
    final big = '{"type":"change","html":"${'a' * (maxDocMessageChars + 1)}"}';
    expect(parseCarevDocMessage(big), isNull);
  });

  test('가로 문서 — formData에 __o를 같이 보내고, 기안의 __o를 읽는다', () {
    expect(docFormData('<p>x</p>', orientation: 'landscape'), {
      '__v': 1,
      '__doc': '<p>x</p>',
      '__o': 'landscape',
    });
    expect(docFormData('<p>x</p>').containsKey('__o'), isFalse);
    final a = ApprovalRequest.fromJson({
      'id': 1,
      'templateId': 3,
      'title': 't',
      'status': 'DRAFT',
      'formData': {'__v': 1, '__doc': '<p>x</p>', '__o': 'landscape'},
      'createdAt': '2026-12-14T09:00:00',
      'updatedAt': '2026-12-14T09:00:00',
    });
    expect(a.docOrientationOverride, 'landscape');
    expect(docEditorUrl(edit: true), contains('embed=1'));
    expect(
      isAllowedDocNavigation(docEditorUrl(edit: false), isMainFrame: true),
      isTrue,
    );
  });
}
