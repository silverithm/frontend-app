/// 문서형 전자결재 — 앱과 웹 편집기(`/doc-editor`) 사이의 약속(계약서 §2)과 순수 규칙.
///
/// WebView 위젯·화면과 떼어 놓아 네트워크·WebView 없이 시험한다.
library;

import 'dart:convert';

import 'api_response_parser.dart';

/// 서버가 문서형을 이해하는 앱인지 알아보는 머리글(계약서 §1.3)
const String docClientHeaderName = 'X-Carev-Doc';
const String docClientHeaderValue = '1';

/// 편집기 웹페이지(공개 페이지, 로그인 없음)
const String docEditorOrigin = 'https://carev.kr';
const String docEditorPath = '/doc-editor';

/// 'edit' | 'view'
String docEditorUrl({required bool edit}) =>
    '$docEditorOrigin$docEditorPath?mode=${edit ? 'edit' : 'view'}&embed=1';

/// WebView가 갈 수 있는 곳 — 메인 프레임은 편집기 페이지(`https://carev.kr/doc-editor`)뿐.
/// JS 채널이 붙은 채 남의 사이트로 가면 안 된다. iframe 같은 하위 프레임 이동도 막는다
/// (채널이 하위 프레임에도 열려 있어 남의 페이지가 글을 바꿔 칠 수 있다). 글꼴·이미지는 이동이 아니라 불러오기라 영향 없다.
bool isAllowedDocNavigation(String url, {required bool isMainFrame}) {
  final u = Uri.tryParse(url);
  if (u == null) return false;
  if (u.scheme == 'about') return url == 'about:blank';
  if (!isMainFrame) return false;
  final pathOk =
      u.path == docEditorPath ||
      (u.path.startsWith('$docEditorPath/') &&
          !u.path.contains('%') &&
          !u.pathSegments.contains('..') &&
          !u.pathSegments.contains('.'));
  return u.scheme == 'https' &&
      u.host == 'carev.kr' &&
      (!u.hasPort || u.port == 443) &&
      u.userInfo.isEmpty &&
      pathOk;
}

/// 편집기에 처음 넘기는 내용(`window.__carevDocInit`).
Map<String, dynamic> docInitPayload({
  required bool edit,
  required String html,
  String orientation = 'portrait',
  bool protectHeaders = true,
  bool builder = false,
}) => {
  'mode': edit ? 'edit' : 'view',
  'html': html,
  'orientation': orientation == 'landscape' ? 'landscape' : 'portrait',
  'protectHeaders': protectHeaders,
  'builder': builder,
  'readOnly': !edit,
};

/// U+2028/2029는 JSON에선 괜찮지만 옛 JS 엔진에선 줄 끝으로 읽혀 스크립트가 깨진다
String _escapeLineSeparators(String json) => json
    .replaceAll(String.fromCharCode(0x2028), r'\u2028')
    .replaceAll(String.fromCharCode(0x2029), r'\u2029');

/// 앱 → 페이지: 처음 내용. 페이지가 아직 `__carevDocInit`을 못 만들었으면 줄(queue)에 쌓는다.
String carevDocInitScript(Map<String, dynamic> payload) {
  final json = _escapeLineSeparators(jsonEncode(payload));
  return '(function(p){'
      'if(window.__carevDocInit){window.__carevDocInit(p);}'
      'else{(window.__carevDocQueue=window.__carevDocQueue||[]).push(p);}'
      '})($json);';
}

/// 앱 → 페이지: 날짜 칸에 값 넣기(`pickDate` 뒤).
String carevDocSetFieldScript(String key, String value) {
  final k = _escapeLineSeparators(jsonEncode(key));
  final v = _escapeLineSeparators(jsonEncode(value));
  return 'window.__carevDocSetField&&window.__carevDocSetField($k,$v);';
}

/// 앱 → 페이지: 저장 직전 현재 HTML을 달라고 하는 식. 결과는 JSON 문자열로 돌아온다.
const String carevDocGetHtmlScript =
    'window.__carevDocGetHtml?window.__carevDocGetHtml():null';

/// 앱 → 페이지: 찾기.
String carevDocFindScript(String text) {
  final t = _escapeLineSeparators(jsonEncode(text));
  return 'window.__carevDocFind&&window.__carevDocFind($t);';
}

/// `runJavaScriptReturningResult`가 돌려준 값(JSON 문자열일 수도, 이미 풀린 글자일 수도)에서 HTML을 꺼낸다.
String? decodeDocHtmlResult(Object? raw) {
  if (raw == null) return null;
  var s = raw.toString();
  if (s == 'null' || s.isEmpty) return null;
  // Android는 JSON 문자열("<p>..</p>")로, iOS는 따옴표 없이 줄 수 있다
  if (s.startsWith('"') && s.endsWith('"') && s.length >= 2) {
    try {
      final d = json.decode(s);
      if (d is String) s = d;
    } catch (_) {}
  }
  return s;
}

/// 페이지 → 앱 메시지(채널 `CarevDoc`, JSON 문자열)
sealed class CarevDocMessage {
  const CarevDocMessage();
}

/// 편집기가 준비됨 → 앱이 `__carevDocInit`을 부른다
class CarevDocReady extends CarevDocMessage {
  const CarevDocReady();
}

/// 편집할 때마다(웹이 300ms 디바운스)
class CarevDocChange extends CarevDocMessage {
  const CarevDocChange(this.html, this.dirty);
  final String html;
  final bool dirty;
}

/// 보기 모드·표 편집 때 문서 높이(px)
class CarevDocHeight extends CarevDocMessage {
  const CarevDocHeight(this.px);
  final double px;
}

/// 날짜 칸을 눌렀다 → 앱이 달력을 띄우고 값을 돌려준다
class CarevDocPickDate extends CarevDocMessage {
  const CarevDocPickDate(this.key, this.value);
  final String key;

  /// 지금 값("yyyy-MM-dd") — 없으면 null
  final String? value;
}

/// 편집기 안내(스낵바로)
class CarevDocToast extends CarevDocMessage {
  const CarevDocToast(this.text);
  final String text;
}

/// 모르는 모양이면 null — 앱이 조용히 무시한다
/// 채널 메시지 한 건의 글자 수 상한 — 위조·오작동으로 터무니없이 큰 글이 와도 읽지 않는다(서버 문서 한도보다 넉넉히)
const int maxDocMessageChars = 8 * 1024 * 1024;

CarevDocMessage? parseCarevDocMessage(String raw) {
  if (raw.length > maxDocMessageChars) return null;
  Object? d;
  try {
    d = json.decode(raw);
  } catch (_) {
    return null;
  }
  if (d is! Map) return null;
  switch (d['type']) {
    case 'ready':
      return const CarevDocReady();
    case 'change':
      final html = d['html'];
      if (html is! String) return null;
      return CarevDocChange(html, d['dirty'] != false);
    case 'height':
      final px = d['px'];
      if (px is! num || !px.isFinite || px < 0) return null;
      return CarevDocHeight(px.toDouble());
    case 'pickDate':
      final key = d['key'];
      if (key is! String || key.isEmpty) return null;
      final v = d['value'];
      return CarevDocPickDate(key, v is String && v.isNotEmpty ? v : null);
    case 'toast':
      final t = d['text'];
      if (t is! String || t.trim().isEmpty) return null;
      return CarevDocToast(t.trim());
  }
  return null;
}

/// 웹뷰 높이 — 문서 높이를 그대로 따르되, 터무니없는 값(0·음수·너무 큼)은 막는다.
/// 5쪽 문서도 앱이 죽지 않게 상한을 둔다.
double clampDocHeight(double px, {double min = 120, double max = 20000}) {
  if (!px.isFinite) return min;
  return px.clamp(min, max).toDouble();
}

/// "yyyy-MM-dd"
String docDateText(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? parseDocDate(String? s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s ?? '');
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final da = int.parse(m.group(3)!);
  final d = DateTime(y, mo, da);
  // 2월 30일 같은 값은 거른다
  return d.month == mo && d.day == da ? d : null;
}

/// 저장할 formData — 계약서 §1.3 `{"__v":1,"__doc":"<html>"}`
/// [orientation]이 있으면 `__o`로 같이 보관한다(가로 문서를 저장할 때 그대로 돌려보낸다)
Map<String, dynamic> docFormData(String html, {String? orientation}) => {
  '__v': 1,
  '__doc': html,
  if (orientation == 'landscape' || orientation == 'portrait')
    '__o': orientation,
};

/// 쓴 내용이 양식 그대로인가 — 공백 차이는 무시한다.
/// [everChanged]가 false(편집기가 한 번도 바뀌었다고 알리지 않음)여도 같은 것으로 본다.
bool isDocUnchanged({
  required String current,
  required String template,
  required bool everChanged,
}) {
  if (!everChanged) return true;
  String norm(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return norm(current) == norm(template);
}

/// HTML에서 글자만 — "내 글 복사해 두기"에 쓴다(표 칸 사이는 공백·줄바꿈)
String docPlainText(String html) {
  var s = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(
        RegExp(r'</(p|tr|h[1-3]|li|div)>', caseSensitive: false),
        '\n',
      )
      .replaceAll(RegExp(r'</(td|th)>', caseSensitive: false), '\t')
      .replaceAll(RegExp(r'<[^>]*>'), '');
  s = s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&');
  return s
      .split('\n')
      .map((l) => l.trimRight())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// 문서형 API 오류의 코드
const String docConflictCode = 'DOC_CONFLICT';
const String docClientTooOldCode = 'DOC_CLIENT_TOO_OLD';
const String docRequiredCode = 'DOC_REQUIRED';
const String docDisabledCode = 'DOC_DISABLED';
const String docTooLargeCode = 'DOC_TOO_LARGE';
const String docBadBodyCode = 'DOC_BAD_BODY';

/// 서버 오류를 앱이 어떻게 보여 줄지
enum DocErrorKind {
  /// 409 — 다른 곳에서 먼저 고쳤어요
  conflict,

  /// 403 — 이 앱 버전으로는 문서형을 못 열어요
  clientTooOld,

  /// 400 — 필수 칸이 비었어요
  required,

  /// 400 — 문서가 너무 커요
  tooLarge,

  /// 그 밖의 문서형 오류(DOC_DISABLED 등)
  other,
}

class DocApiError {
  const DocApiError(this.kind, this.message, {this.serverRev});
  final DocErrorKind kind;

  /// 사용자에게 보일 해요체 문구
  final String message;

  /// 충돌일 때 서버의 현재 번호
  final int? serverRev;
}

const String docConflictMessage = '다른 곳에서 먼저 고쳤어요';
const String docClientTooOldMessage = '이 문서는 새 버전 앱이나 웹에서 볼 수 있어요';
const String docTooLargeMessage = '문서가 너무 커요. 사진을 줄이거나 내용을 나눠 주세요';

const String docBadBodyMessage = '문서를 저장하지 못했어요. 앱을 새로 열어 다시 시도해 주세요';

/// 문서형 오류가 아니면 null(= 평소 오류 처리로).
DocApiError? docErrorOf(
  int statusCode,
  String? code,
  String message, [
  Map<String, dynamic>? extra,
]) {
  switch (code) {
    case docConflictCode:
      final rev = extra?['serverRev'];
      return DocApiError(
        DocErrorKind.conflict,
        docConflictMessage,
        serverRev: rev is num ? rev.toInt() : null,
      );
    case docClientTooOldCode:
      return const DocApiError(
        DocErrorKind.clientTooOld,
        docClientTooOldMessage,
      );
    case docRequiredCode:
      return DocApiError(
        DocErrorKind.required,
        message.trim().isEmpty ? '필수 칸을 입력해 주세요' : message.trim(),
      );
    case docTooLargeCode:
      return const DocApiError(DocErrorKind.tooLarge, docTooLargeMessage);
    case docBadBodyCode:
      return const DocApiError(DocErrorKind.other, docBadBodyMessage);
    case docDisabledCode:
      return DocApiError(
        DocErrorKind.other,
        message.trim().isEmpty ? '문서형 양식은 아직 켜지지 않았어요' : message.trim(),
      );
  }
  return null;
}

/// ApiException·ApiParseException 어느 쪽이든 문서형 오류로 읽는다.
DocApiError? docErrorFromException(Object e) {
  if (e is ApiParseException) {
    return docErrorOf(e.statusCode, e.code, e.message, e.extra);
  }
  // api_service.dart의 ApiException은 같은 모양의 필드를 가진다(순환 import를 피하려 동적으로 읽음)
  try {
    final dynamic d = e;
    final status = d.statusCode;
    final code = d.code;
    final message = d.message;
    final extra = d.extra;
    if (status is int && message is String) {
      return docErrorOf(
        status,
        code is String ? code : null,
        message,
        extra is Map<String, dynamic> ? extra : null,
      );
    }
  } catch (_) {}
  return null;
}
