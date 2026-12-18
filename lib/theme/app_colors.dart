import 'package:flutter/material.dart';

/// 케어브이 앱 컬러 팔레트.
///
/// 당근 Seed 디자인 시스템의 팔레트·시맨틱 토큰 구조를 이식하되,
/// 브랜드(프라이머리)는 케어브이 틸(#20C997) 스케일로 치환했다.
/// 스케일 매핑: 앱 50~900 ↔ Seed 100~1000.
class AppColors {
  // Base colors
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color transparent = Colors.transparent;

  // Base color variants
  static const Color white70 = Color(0xB3FFFFFF); // white with 70% opacity
  static const Color black87 = Color(0xDE000000); // black with 87% opacity
  static const Color black26 = Color(0x42000000); // black with 26% opacity

  // Gray palette (Seed gray)
  static const Color gray50 = Color(0xFFF7F8F9);
  static const Color gray100 = Color(0xFFF3F4F5);
  static const Color gray200 = Color(0xFFEEEFF1);
  static const Color gray300 = Color(0xFFDCDEE3);
  static const Color gray400 = Color(0xFFD1D3D8);
  static const Color gray500 = Color(0xFFB0B3BA);
  static const Color gray600 = Color(0xFF868B94);
  static const Color gray700 = Color(0xFF555D6D);
  static const Color gray800 = Color(0xFF2A3038);
  static const Color gray900 = Color(0xFF1A1C20);

  // Grey aliases (for backwards compatibility)
  static const Color grey50 = gray50;
  static const Color grey100 = gray100;
  static const Color grey200 = gray200;
  static const Color grey300 = gray300;
  static const Color grey400 = gray400;
  static const Color grey500 = gray500;
  static const Color grey600 = gray600;
  static const Color grey700 = gray700;
  static const Color grey800 = gray800;
  static const Color grey900 = gray900;

  // Blue palette (Seed blue)
  static const Color blue50 = Color(0xFFEFF6FF);
  static const Color blue100 = Color(0xFFE2EDFC);
  static const Color blue200 = Color(0xFFCBDFFA);
  static const Color blue300 = Color(0xFFAACEFD);
  static const Color blue400 = Color(0xFF85B8FD);
  static const Color blue500 = Color(0xFF5E98FE);
  static const Color blue600 = Color(0xFF217CF9);
  static const Color blue700 = Color(0xFF135FCD);
  static const Color blue800 = Color(0xFF0B4596);
  static const Color blue900 = Color(0xFF032451);

  // Green palette (Seed green)
  static const Color green50 = Color(0xFFEDFAF6);
  static const Color green100 = Color(0xFFD9F6E9);
  static const Color green200 = Color(0xFFB9E9D2);
  static const Color green300 = Color(0xFF7DDCB3);
  static const Color green400 = Color(0xFF42C593);
  static const Color green500 = Color(0xFF10AB7D);
  static const Color green600 = Color(0xFF079171);
  static const Color green700 = Color(0xFF00745F);
  static const Color green800 = Color(0xFF075445);
  static const Color green900 = Color(0xFF0A2B24);

  // Yellow palette (Seed yellow)
  static const Color yellow50 = Color(0xFFFFF7DE);
  static const Color yellow100 = Color(0xFFFDEFB9);
  static const Color yellow200 = Color(0xFFFBDC65);
  static const Color yellow300 = Color(0xFFE9C647);
  static const Color yellow400 = Color(0xFFD4AB28);
  static const Color yellow500 = Color(0xFFC49725);
  static const Color yellow600 = Color(0xFF9B7821);
  static const Color yellow700 = Color(0xFF755B22);
  static const Color yellow800 = Color(0xFF4F3E1F);
  static const Color yellow900 = Color(0xFF2C2512);

  // Red palette (Seed red)
  static const Color red50 = Color(0xFFFDF0F0);
  static const Color red100 = Color(0xFFFDE7E7);
  static const Color red200 = Color(0xFFFED4D2);
  static const Color red300 = Color(0xFFFEB7B3);
  static const Color red400 = Color(0xFFFE928D);
  static const Color red500 = Color(0xFFFC6A66);
  static const Color red600 = Color(0xFFFA342C);
  static const Color red700 = Color(0xFFCA1D13);
  static const Color red800 = Color(0xFF921708);
  static const Color red900 = Color(0xFF4A1209);

  // Purple palette (Seed purple)
  static const Color purple50 = Color(0xFFF5F3FE);
  static const Color purple100 = Color(0xFFEFEAFE);
  static const Color purple200 = Color(0xFFE1D8FF);
  static const Color purple300 = Color(0xFFD0C0FF);
  static const Color purple400 = Color(0xFFB8A1FF);
  static const Color purple500 = Color(0xFF9F84FB);
  static const Color purple600 = Color(0xFF8969EA);
  static const Color purple700 = Color(0xFF6D50CB);
  static const Color purple800 = Color(0xFF50379B);
  static const Color purple900 = Color(0xFF29175D);

  // Orange palette (Seed carrot — 포인트 색으로만 사용)
  static const Color orange50 = Color(0xFFFFF2EC);
  static const Color orange100 = Color(0xFFFFE8DB);
  static const Color orange200 = Color(0xFFFFD5C0);
  static const Color orange300 = Color(0xFFFFB999);
  static const Color orange400 = Color(0xFFFF9364);
  static const Color orange500 = Color(0xFFFF6600);
  static const Color orange600 = Color(0xFFE14D00);
  static const Color orange700 = Color(0xFFB93901);
  static const Color orange800 = Color(0xFF862B00);
  static const Color orange900 = Color(0xFF471601);

  // Amber palette (yellow 톤 유지 — 하위 호환)
  static const Color amber50 = Color(0xFFFFF7DE);
  static const Color amber100 = Color(0xFFFDEFB9);
  static const Color amber200 = Color(0xFFFBDC65);
  static const Color amber300 = Color(0xFFE9C647);
  static const Color amber400 = Color(0xFFD4AB28);
  static const Color amber500 = Color(0xFFC49725);
  static const Color amber600 = Color(0xFF9B7821);
  static const Color amber700 = Color(0xFF755B22);
  static const Color amber800 = Color(0xFF4F3E1F);
  static const Color amber900 = Color(0xFF2C2512);

  // Indigo palette (blue 계열 유지 — 하위 호환)
  static const Color indigo50 = Color(0xFFEEF2FF);
  static const Color indigo100 = Color(0xFFE0E7FF);
  static const Color indigo200 = Color(0xFFC7D2FE);
  static const Color indigo300 = Color(0xFFA5B4FC);
  static const Color indigo400 = Color(0xFF818CF8);
  static const Color indigo500 = Color(0xFF6366F1);
  static const Color indigo600 = Color(0xFF4F46E5);
  static const Color indigo700 = Color(0xFF4338CA);
  static const Color indigo800 = Color(0xFF3730A3);
  static const Color indigo900 = Color(0xFF312E81);

  // Teal palette — 케어브이 브랜드 스케일 (#20C997 기준)
  static const Color teal50 = Color(0xFFE9FBF4);
  static const Color teal100 = Color(0xFFD4F7EA);
  static const Color teal200 = Color(0xFFA9EFD5);
  static const Color teal300 = Color(0xFF79E4BE);
  static const Color teal400 = Color(0xFF4AD8A8);
  static const Color teal500 = Color(0xFF2ECF9C);
  static const Color teal600 = Color(0xFF20C997);
  static const Color teal700 = Color(0xFF17A87D);
  static const Color teal800 = Color(0xFF128A67);
  static const Color teal900 = Color(0xFF0B5C45);

  // Care teal — 웹(관리자)과 같은 케어브이 기본 틸 #0F766E 계열. 상단 바·화면 안쪽 머리 전용.
  // 위 민트 스케일(#20C997)의 밝은 칸(#79E4BE)을 바탕에 깔면 형광처럼 떠 보여서(2026-10-04 시안 B 승인)
  // 머리줄만 이 색으로 옮겼다.
  static const Color careTeal = Color(0xFF0F766E);
  static const Color careTealDeep = Color(0xFF0B5D57);
  static const Color careTealDarker = Color(0xFF084843); // 눌림(active) — 주색 한 단계 더 진하게
  static const Color careTealInkSoft = Color(0xFFE1F0EE); // 진한 틸 위 보조 글자 (4.7:1)
  static const Color careTealTint = Color(0xFFF1F7F6); // 기본 틸 6%
  static const Color careTealRule = Color(0xFF93C4BF); // 기본 틸 45% — 제목 아래 선
  static const Color careTealTintLine = Color(0xFFC3DDDB); // 기본 틸 25%
  // B안(2026-11-12) 옅은 틸 — 둥근 아이콘 바탕·숫자 알약·아바타·안내 띠. 위 6%보다 한 단계 짙어
  // 회색 바탕·흰 카드 위에서 모두 보인다. 이 위 진한 틸 글자(careTealDeep) 6.8:1.
  static const Color careTealWash = Color(0xFFE6F4F1);
  static const Color careTealWashPressed = Color(0xFFD4ECE6);

  // ── B안(2026-11-12) 바탕·글자·선 — 시안 template.html :root 값 그대로 ──
  // 맑은 바탕: 회색 화면 위 흰 카드(테두리 없음). 글자 회색은 회색 바탕에서도 4.5:1을 넘게 짙혔다.
  static const Color canvas = Color(0xFFF2F4F6); // --bg·--fill: 화면 바탕, 입력·보조 단추 바탕
  static const Color fillStrong = Color(0xFFE8EBEE); // --fill2: 보조 단추 눌림·나눔 조절 바탕
  static const Color pressed = Color(0xFFEEF0F3); // --press: 줄·칩 눌림
  static const Color hairline = Color(0xFFE4E7EB); // --line: 하단 탭 위 선 같은 아주 옅은 선
  static const Color ink = Color(0xFF191C21); // --ink
  static const Color ink2 = Color(0xFF4B5361); // --ink2 보조 글자 (회색 바탕 7.0:1)
  static const Color ink3 = Color(0xFF5F6773); // --ink3 옅은 글자·자리표시 (회색 바탕 5.2:1)
  static const Color ink4 = Color(0xFF6B7280); // --ink4 꺾쇠·꺼진 탭 아이콘 — 아이콘 전용(흰 바탕 4.8:1, 회색 바탕 4.4:1)
  static const Color skeleton = Color(0xFFE3E6EA); // --sk 회색 바탕 위 뼈대
  static const Color skeletonOnCard = Color(0xFFEDEFF2); // --sk-in 흰 카드 위 뼈대
  static const Color sheetHandle = Color(0xFFD5D9DE); // 시트 손잡이
  static const Color switchTrackOff = Color(0xFFC5CAD1); // 꺼진 스위치
  static const Color scrim = Color(0x730B0F14); // rgba(11,15,20,.45) 시트·창 뒤 어둠
  static const Color toast = Color(0xEB191C21); // rgba(25,28,33,.92) 알림 띠
  static const Color danger = Color(0xFFC8281E); // 위험 단추(흰 글자 5.6:1)
  static const Color dangerPressed = Color(0xFFA61F17);
  static const Color badgeRed = Color(0xFFD92D20); // 숫자 배지(흰 글자 4.8:1)
  // 상태 알약 — 대기·승인·반려 (바탕 / 글자 / 점)
  static const Color waitBg = Color(0xFFFFF2CC);
  static const Color waitInk = Color(0xFF6E5300);
  static const Color waitDot = Color(0xFFC9971C);
  static const Color okBg = Color(0xFFE1F4E8);
  static const Color okInk = Color(0xFF17703F);
  static const Color okDot = Color(0xFF1E9E61);
  static const Color rejBg = Color(0xFFFDE8E7);
  static const Color rejInk = Color(0xFFB42318);
  static const Color rejDot = Color(0xFFE5483D);

  // Pink palette (하위 호환 유지)
  static const Color pink50 = Color(0xFFFDF2F8);
  static const Color pink100 = Color(0xFFFCE7F3);
  static const Color pink200 = Color(0xFFFBCFE8);
  static const Color pink300 = Color(0xFFF9A8D4);
  static const Color pink400 = Color(0xFFF472B6);
  static const Color pink500 = Color(0xFFEC4899);
  static const Color pink600 = Color(0xFFDB2777);
  static const Color pink700 = Color(0xFFBE185D);
  static const Color pink800 = Color(0xFF9D174D);
  static const Color pink900 = Color(0xFF831843);

  // Cyan palette (하위 호환 유지)
  static const Color cyan50 = Color(0xFFECFEFF);
  static const Color cyan100 = Color(0xFFCFFAFE);
  static const Color cyan200 = Color(0xFFA5F3FC);
  static const Color cyan300 = Color(0xFF67E8F9);
  static const Color cyan400 = Color(0xFF22D3EE);
  static const Color cyan500 = Color(0xFF06B6D4);
  static const Color cyan600 = Color(0xFF0891B2);
  static const Color cyan700 = Color(0xFF0E7490);
  static const Color cyan800 = Color(0xFF155E75);
  static const Color cyan900 = Color(0xFF164E63);
}

/// 시맨틱 토큰 — Seed의 역할 기반(bg/fg/stroke) 매핑을 따른다.
/// 브랜드 역할(interactivePrimary·brand*)은 케어브이 틸.
class AppSemanticColors {
  // Background colors (Seed bg.layer-*)
  static const Color backgroundPrimary = AppColors.white; // layer-default
  static const Color backgroundSecondary = AppColors.gray50; // gray-100
  static const Color backgroundTertiary = AppColors.gray100; // layer-basement
  // 대화방 바탕 — 남의 말풍선(흰색)이 테두리 없이도 읽히도록 한 단계 낮춘 면(흰색 대비 약 1.15:1)
  static const Color chatBackground = AppColors.gray200;
  static const Color backgroundElevated = AppColors.white; // layer-floating
  static const Color backgroundOverlay = Color(0x80000000);
  // B안(2026-11-12): 화면 바탕은 옅은 회색, 그 위 카드는 흰색(테두리 없음).
  static const Color backgroundCanvas = AppColors.canvas;
  static const Color overlayScrim = AppColors.scrim; // 시트·창 뒤

  // Surface colors
  static const Color surfaceDefault = AppColors.white;
  static const Color surfaceHover = AppColors.gray50; // layer-default-pressed
  static const Color surfaceActive = AppColors.gray100;
  static const Color surfaceDisabled = AppColors.gray100; // bg.disabled
  static const Color surfaceSelected = AppColors.careTealTint; // brand-weak
  static const Color surfaceCard = AppColors.white; // 회색 바탕 위 흰 카드
  static const Color surfacePressed = AppColors.pressed; // 줄·칩·카드 눌림
  static const Color fillDefault = AppColors.canvas; // 입력칸·보조 단추·카드 안 칩 바탕
  static const Color fillStrong = AppColors.fillStrong; // 보조 단추 눌림·나눔 조절 바탕
  static const Color skeletonBase = AppColors.skeleton;
  static const Color skeletonBaseOnCard = AppColors.skeletonOnCard;
  static const Color sheetHandle = AppColors.sheetHandle;
  static const Color switchTrackOff = AppColors.switchTrackOff;
  static const Color toastBackground = AppColors.toast;
  static const Color badgeBackground = AppColors.badgeRed;

  // Border colors (Seed stroke.neutral-*)
  static const Color borderDefault = AppColors.gray300; // stroke.neutral-weak
  // 목록 구분선·묶음 카드 테두리 — 흐려서 구분이 안 된다는 요청으로 gray200에서 한 단계 진하게
  static const Color borderSubtle = AppColors.gray300;
  static const Color borderHover = AppColors.gray400;
  static const Color borderFocus = AppColors.careTeal; // brand
  static const Color borderDisabled = AppColors.gray200;
  // B안: 선은 거의 쓰지 않는다 — 하단 탭 위·입력창 아래처럼 꼭 필요한 자리만 이 옅은 선.
  static const Color borderHairline = AppColors.hairline;

  // Text colors (Seed fg.neutral-*)
  // B안(2026-11-12): 회색 바탕 위에서도 4.5:1을 넘게 시안의 ink 단계로 짙혔다
  // (예전 gray700 #555D6D / gray600 #868B94 — gray600은 회색 바탕에서 3.1:1).
  static const Color textPrimary = AppColors.ink; // fg.neutral
  static const Color textSecondary = AppColors.ink2; // fg.neutral-muted
  static const Color textTertiary = AppColors.ink3; // fg.neutral-subtle
  /// 꺾쇠(›)·꺼진 하단 탭 아이콘·목록 보조 아이콘
  static const Color iconSubtle = AppColors.ink4;
  static const Color textDisabled = AppColors.gray500; // fg.disabled
  static const Color textInverse = AppColors.white;
  static const Color textLink = AppColors.careTeal; // fg.brand-contrast (흰 바탕 5.5:1)
  static const Color textError = AppColors.red600;

  // Header — 화면 상단 바. 웹과 같은 케어브이 기본 틸 바탕 + 흰 글자, 아래 한 단계 진한 틸 선.
  // (2026-10-04 시안 B 승인 — 그 전 민트 #79E4BE 바탕은 형광처럼 떠 보였다.)
  // 대비: 흰 글자 5.5:1, 보조 글자 #E1F0EE 4.7:1. 상태표시줄 아이콘은 AppBar가 바탕 밝기로 정한다.
  static const Color headerBackground = AppColors.careTeal;
  static const Color headerBorder = AppColors.careTealDeep;
  static const Color headerForeground = AppColors.white;
  static const Color headerForegroundMuted = AppColors.careTealInkSoft;
  static const Color headerTabIndicator = AppColors.white;

  // Subheader — 화면 안쪽 머리(카드 제목줄·필터 띠·시트 제목·달력 연월 줄).
  // 같은 기본 틸을 아주 옅게(6%) 깐 면 + 25% 선. 상단 바보다 훨씬 약해 "화면 머리 > 안쪽 머리" 위계가 보인다.
  static const Color subheaderBackground = AppColors.careTealTint;
  static const Color subheaderBorder = AppColors.careTealTintLine;
  // 안쪽 머리 위 글자 링크("전체보기") — 연한 틸 면 위에서 민트 글자는 1.9:1이라 진한 틸(약 7:1)
  static const Color subheaderLink = AppColors.careTealDeep;
  // 묶음 제목 앞 세로 막대("내 업무"·"소통")
  static const Color sectionMarker = AppColors.careTeal;
  // 칸·구역 제목 글자(흰 바탕 5.5:1)와 그 아래 선 — 2026-12-18 "제목에 초록색과 구분선"
  static const Color sectionTitle = AppColors.careTeal;
  static const Color sectionTitleRule = AppColors.careTealRule;

  // Brand (케어브이 틸 — Seed bg.brand-*)
  static const Color brandDefault = AppColors.careTeal;
  static const Color brandPressed = AppColors.careTealDeep;
  // B안: 옅은 틸은 한 단계 짙은 careTealWash(#E6F4F1) — 둥근 아이콘 바탕·아바타·숫자 알약·안내 띠
  static const Color brandWeak = AppColors.careTealWash;
  static const Color brandWeakPressed = AppColors.careTealWashPressed;
  /// 옅은 틸 위 글자·아이콘(6.8:1)
  static const Color brandWeakForeground = AppColors.careTealDeep;

  // Interactive colors — 프라이머리 액션은 브랜드 틸
  static const Color interactivePrimaryDefault = AppColors.careTeal;
  static const Color interactivePrimaryHover = AppColors.careTealDeep;
  static const Color interactivePrimaryActive = AppColors.careTealDarker;
  static const Color interactivePrimaryDisabled = AppColors.gray400;

  static const Color interactiveSecondaryDefault = AppColors.gray100;
  static const Color interactiveSecondaryHover = AppColors.gray200;
  static const Color interactiveSecondaryActive = AppColors.gray300;
  static const Color interactiveSecondaryDisabled = AppColors.gray100;

  // 위험 단추(삭제·반려 확인) — 예전 statusErrorIcon(#FA342C) 바탕은 흰 글자 3.6:1로 모자랐다
  static const Color dangerDefault = AppColors.danger;
  static const Color dangerPressed = AppColors.dangerPressed;

  // Status colors (Seed positive/warning/critical/informative)
  // 상태 바탕·글자는 B안 알약 값(뜻은 그대로: 초록=승인·완료, 노랑=대기·주의, 빨강=반려·오류).
  // 승인 초록 글자를 틸(#0F766E)과 구분되는 #17703F로 옮겼다(예전 #00745F는 틸과 거의 같았다).
  static const Color statusSuccessBackground = AppColors.okBg;
  static const Color statusSuccessBorder = AppColors.green200;
  static const Color statusSuccessText = AppColors.okInk;
  static const Color statusSuccessDot = AppColors.okDot;
  static const Color statusSuccessIcon = AppColors.green600;

  static const Color statusWarningBackground = AppColors.waitBg;
  static const Color statusWarningBorder = AppColors.yellow200;
  static const Color statusWarningText = AppColors.waitInk;
  static const Color statusWarningDot = AppColors.waitDot;
  static const Color statusWarningIcon = AppColors.yellow600;

  static const Color statusErrorBackground = AppColors.rejBg;
  static const Color statusErrorBorder = AppColors.red200;
  static const Color statusErrorText = AppColors.rejInk;
  static const Color statusErrorDot = AppColors.rejDot;
  static const Color statusErrorIcon = AppColors.red600;

  static const Color statusInfoBackground = AppColors.blue50;
  static const Color statusInfoBorder = AppColors.blue200;
  static const Color statusInfoText = AppColors.blue700;
  static const Color statusInfoIcon = AppColors.blue600;
}

class AppDarkColors {
  // Dark mode overrides (Seed gray dark 계열)
  static const Color backgroundPrimary = AppColors.gray900;
  static const Color backgroundSecondary = AppColors.gray800;
  static const Color backgroundTertiary = Color(0xFF3E4550);

  static const Color surfaceDefault = AppColors.gray900;
  static const Color surfaceHover = AppColors.gray800;
  static const Color surfaceActive = Color(0xFF3E4550);

  static const Color borderDefault = Color(0xFF3E4550);
  static const Color borderHover = AppColors.gray700;

  static const Color textPrimary = AppColors.gray50;
  static const Color textSecondary = AppColors.gray400;
  static const Color textTertiary = AppColors.gray500;
}
