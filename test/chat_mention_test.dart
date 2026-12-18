import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_app/models/chat_participant.dart';
import 'package:frontend_app/utils/chat_mention.dart';
import 'package:frontend_app/widgets/chat/mention_chip.dart';

ChatParticipant _p(String id, String name, {String? position}) =>
    ChatParticipant(
      id: 1,
      chatRoomId: 9,
      userId: id,
      userName: name,
      position: position,
      joinedAt: DateTime(2026, 11, 1),
    );

MentionTargets get _targets => MentionTargets.fromJson({
  'teams': [
    {
      'name': '요양팀',
      'members': [
        {'userId': '12', 'name': '박소향', 'position': '요양보호사'},
        {'userId': '13', 'name': '최미경', 'position': '요양보호사'},
      ],
    },
    {
      'name': '사무팀',
      'members': [
        {'userId': '20', 'name': '이사무'},
      ],
    },
  ],
  'elders': [
    {'id': 1, 'name': '김복순'},
    {'id': 2, 'name': '김복'},
    {'id': 3, 'name': '박말순'},
  ],
});

void main() {
  final people = [
    _p('12', '박소향', position: '요양보호사'),
    _p('13', '최미경'),
    _p('20', '이사무'),
    _p('me', '김원장'),
  ];

  group('tokenizeMentions — 경계 규칙', () {
    final names = MentionNames.from(
      participants: people,
      targets: _targets,
      myName: '김원장',
    );

    List<MentionSegment> t(String s) => tokenizeMentions(s, names);

    test('팀·어르신·직원·나를 종류별로 가른다', () {
      expect(t('@요양팀 오늘 목욕 순서 확인 부탁해요 @김복순'), [
        const MentionSegment('@요양팀', MentionStyleKind.team),
        const MentionSegment(' 오늘 목욕 순서 확인 부탁해요 '),
        const MentionSegment('@김복순', MentionStyleKind.elder),
      ]);
      expect(t('@박소향 @김원장'), [
        const MentionSegment('@박소향', MentionStyleKind.member),
        const MentionSegment(' '),
        const MentionSegment('@김원장', MentionStyleKind.me),
      ]);
    });

    test('이름 바로 뒤가 글자·숫자면 그 이름이 아니다(가장 긴 이름 우선)', () {
      // 김복순이 어르신 김복순이 아니다 → 아는 이름이 아니므로 직원 호출 토큰으로 폴백
      final seg = t('@김복순이 왔어요');
      expect(seg.first.text, '@김복순이');
      expect(seg.first.kind, MentionStyleKind.member);
      // 뒤가 공백·문장부호·끝이면 호출
      expect(t('@김복순,').first.kind, MentionStyleKind.elder);
      expect(t('@김복순.').first.kind, MentionStyleKind.elder);
      expect(t('@김복순').single.kind, MentionStyleKind.elder);
      // 더 긴 이름이 있으면 긴 쪽: @김복순 은 김복(어르신)이 아니라 김복순
      expect(
        t('@김복순 님').first,
        const MentionSegment('@김복순', MentionStyleKind.elder),
      );
      expect(
        t('@김복 님').first,
        const MentionSegment('@김복', MentionStyleKind.elder),
      );
    });

    test('@ 앞이 글자면 호출이 아니다(이메일)', () {
      expect(t('a@요양팀'), [const MentionSegment('a@요양팀')]);
      expect(t('mail me: kim@carev.kr'), [
        const MentionSegment('mail me: kim@carev.kr'),
      ]);
    });

    test('모르는 @토큰은 예전처럼 직원 호출로 칠한다', () {
      expect(t('@퇴사자 안녕'), [
        const MentionSegment('@퇴사자', MentionStyleKind.member),
        const MentionSegment(' 안녕'),
      ]);
    });

    test('@만 있거나 줄 끝이면 그대로 둔다', () {
      expect(t('@'), [const MentionSegment('@')]);
      expect(t('안녕 @'), [const MentionSegment('안녕 @')]);
    });

    test('기본 팀 넷은 목록을 못 받았어도 팀으로 칠한다', () {
      final bare = MentionNames.from(participants: const []);
      for (final team in kPresetTeams) {
        expect(
          tokenizeMentions('@$team 확인', bare).first.kind,
          MentionStyleKind.team,
        );
      }
    });
  });

  group('buildMentionOptions — 팀·직원·어르신 후보', () {
    test('세 묶음이 팀 → 직원 → 어르신 순, 팀은 N명', () {
      final o = buildMentionOptions(
        query: '',
        participants: people,
        targets: _targets,
        myId: 'me',
      );
      expect(o.map((e) => e.kind).toSet(), {
        MentionKind.team,
        MentionKind.member,
        MentionKind.elder,
      });
      final firstMember = o.indexWhere((e) => e.kind == MentionKind.member);
      final firstElder = o.indexWhere((e) => e.kind == MentionKind.elder);
      expect(o.first.kind, MentionKind.team);
      expect(firstMember < firstElder, isTrue);
      expect(o.first.subtitle, '2명');
      // 나는 빠진다
      expect(o.any((e) => e.name == '김원장'), isFalse);
    });

    test('입력 글자로 걸러진다', () {
      final o = buildMentionOptions(
        query: '김복',
        participants: people,
        targets: _targets,
      );
      expect(o.map((e) => e.name), ['김복순', '김복']);
      expect(o.every((e) => e.kind == MentionKind.elder), isTrue);
    });

    test('어르신은 8명까지만', () {
      final many = MentionTargets.fromJson({
        'teams': [],
        'elders': [
          for (var i = 0; i < 82; i++) {'id': i, 'name': '어르신$i'},
        ],
      });
      final o = buildMentionOptions(
        query: '',
        participants: const [],
        targets: many,
      );
      expect(o.length, kMentionElderLimit);
    });

    test('빈 묶음은 빠진다', () {
      final o = buildMentionOptions(
        query: '소향',
        participants: people,
        targets: _targets,
      );
      expect(o.map((e) => e.kind).toSet(), {MentionKind.member});
    });
  });

  group('전달 대상 정렬', () {
    test('업무 팀 사람이 먼저, 나는 뺀다', () {
      final list = orderAssignCandidates(
        participants: people,
        taskTeams: const ['요양팀'],
        targets: _targets,
        myId: 'me',
      );
      expect(list.map((p) => p.userName), ['박소향', '최미경', '이사무']);
    });
  });

  group('칩 색 (안 B)', () {
    test('남의 말풍선: 직원·팀은 틸 글자+옅은 틸, 나는 꽉 찬 틸, 어르신은 호박색', () {
      final member = MentionChipColors.of(
        MentionStyleKind.member,
        onBrand: false,
      );
      expect(member.foreground, const Color(0xFF0F766E));
      expect(member.background.a, closeTo(0.12, 0.01));
      final me = MentionChipColors.of(MentionStyleKind.me, onBrand: false);
      expect(me.background, const Color(0xFF0F766E));
      expect(me.foreground, Colors.white);
      final elder = MentionChipColors.of(
        MentionStyleKind.elder,
        onBrand: false,
      );
      // 2026-12-18 "태그 시 조금 더 찐하게" — 진한 갈색 글자 + 꽉 찬 호박 면
      expect(elder.foreground, const Color(0xFF92400E));
      expect(elder.background, const Color(0xFFFDE68A));
    });

    test('내 말풍선(틸): 어르신 태그만 호박 면 그대로, 나머지는 흰 글자·흰 22%', () {
      final elder = MentionChipColors.of(MentionStyleKind.elder, onBrand: true);
      expect(elder.foreground, const Color(0xFF78350F));
      expect(elder.background, const Color(0xFFFDE68A));
      for (final k in MentionStyleKind.values.where(
        (k) => k != MentionStyleKind.elder,
      )) {
        final c = MentionChipColors.of(k, onBrand: true);
        expect(c.foreground, Colors.white);
        expect(c.background.a, closeTo(0.22, 0.01));
      }
    });

    testWidgets('칩은 700 굵기·모서리 4·좌우 3', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Text.rich(
            TextSpan(
              children: [
                mentionChipSpan(
                  text: '@요양팀',
                  kind: MentionStyleKind.team,
                  onBrand: false,
                ),
              ],
            ),
          ),
        ),
      );
      final box = tester.widget<Container>(
        find.byKey(const ValueKey('mention-chip:@요양팀')),
      );
      final deco = box.decoration! as BoxDecoration;
      expect(deco.borderRadius, BorderRadius.circular(4));
      expect(box.padding, const EdgeInsets.symmetric(horizontal: 3));
      final text = tester.widget<Text>(find.text('@요양팀'));
      expect(text.style!.fontWeight, FontWeight.w700);
    });
  });
}
