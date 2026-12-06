/// 출퇴근 홈 칸 시안 — 검토 뒤 고른 것만 남기고 나머지는 지운다.
///
/// 송영 담당(어르신 댁 출퇴근) 칸 A1·A2·A3, 관리자 칸 B1·B2·B3.
/// 기본값은 A2·B2. 시험·캡처가 값을 바꿔 가며 찍을 수 있게 변수로 둔다.
enum HomeCardVariant {
  /// A1 — [QR 찍기] [어르신 댁에서] 나란히, 같은 무게
  a1,

  /// A2 — 어르신 댁 먼저(큰 단추) + 아래 글자 단추 "센터에서는 QR로 찍기"
  a2,

  /// A3 — 한 단추 "출근하기" → 시트에서 센터 QR / 어르신 댁 근처 고르기
  a3,
}

enum AdminCardVariant {
  /// B1 — 직원과 같은 칸을 맨 위에
  b1,

  /// B2 — 같은 칸 + 아래 한 줄 "직원 출근 12 · 아직 3명 >"
  b2,

  /// B3 — 얇은 한 줄 띠 "출퇴근 · 아직 안 찍었어요 [QR 찍기]"
  b3,
}

HomeCardVariant homeCardVariant = HomeCardVariant.a2;
AdminCardVariant adminCardVariant = AdminCardVariant.b2;
