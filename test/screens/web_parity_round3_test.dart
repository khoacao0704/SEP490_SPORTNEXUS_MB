import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/strings/lfg_strings.dart';
import 'package:test1/core/strings/profile_strings.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/mock/mock_auth_repository.dart';
import 'package:test1/data/mock/mock_player_profile_repository.dart';
import 'package:test1/data/mock/mock_rating_repository.dart';
import 'package:test1/models/geo_point.dart';
import 'package:test1/models/lfg_match.dart';
import 'package:test1/models/player_survey.dart';
import 'package:test1/models/sport.dart';
import 'package:test1/screens/lfg/lfg_screen.dart';
import 'package:test1/widgets/lfg/lfg_actions.dart';
import 'package:test1/widgets/profile/profile_sports_section.dart';

import '../helpers/layout_check.dart';

/// Vòng đối chiếu web 2 — đợt 3 (B8–B12), chốt 04/12/2026.
LfgMatch _match({
  int? sideSize,
  int hostFairPlay = 95,
  int startHour = 18,
  List<LfgMember> joiners = const [],
}) {
  final start = DateTime(2026, 12, 10, startHour);
  return LfgMatch(
    id: 'm1',
    facilityId: 'f1',
    facilityName: 'Sân Cầu Lông Thiên Triều',
    city: 'Hồ Chí Minh',
    district: 'Quận 7',
    location: const GeoPoint(10.7, 106.7),
    sport: Sport.badminton,
    format: LfgFormat.doubles,
    start: start,
    end: start.add(const Duration(hours: 1)),
    courtPrice: 200000,
    createdAt: DateTime(2026, 12, 1),
    sideSize: sideSize,
    members: [
      LfgMember(
        userId: 'h',
        name: 'Chủ kèo',
        fairPlayScore: hostFairPlay,
        joinedAt: DateTime(2026, 12, 1),
        isHost: true,
        side: 'A',
      ),
      ...joiners,
    ],
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AppRepositories.playerProfile = MockPlayerProfileRepository();
    AppRepositories.rating = MockRatingRepository();
    await MockAuthRepository(latency: Duration.zero)
        .login('player@sportnexus.vn', 'Player@123');
  });

  group('B10 chọn phe khi nhận suất', () {
    test('chỉ kèo đối kháng cá nhân (có sideSize) mới chọn phe', () {
      expect(hasSides(_match(sideSize: 2)), isTrue);
      expect(hasSides(_match()), isFalse);
    });

    testWidgets(
      'bảng chọn phe: tự xếp / phe A / phe B; phe đủ người thì khóa',
      (tester) async {
        final match = _match(
          sideSize: 2,
          joiners: [
            LfgMember(
              userId: 'x',
              name: 'X',
              fairPlayScore: 90,
              joinedAt: DateTime(2026, 12, 2),
              side: 'A',
            ),
          ],
        );
        String? picked = 'chưa';
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async =>
                      picked = await pickClaimSide(context, match),
                  child: const Text('mở'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('mở'));
        await tester.pumpAndSettle();
        expect(find.text(LfgStrings.sideAuto), findsOneWidget);
        expect(find.text(LfgStrings.sideLabel('A', 2, 2)), findsOneWidget);
        expect(find.text(LfgStrings.sideFull), findsOneWidget);

        await tester.tap(find.text(LfgStrings.sideLabel('A', 2, 2)));
        await tester.pumpAndSettle();
        expect(
          find.text(LfgStrings.sideAuto),
          findsOneWidget,
          reason: 'phe A đã đủ: bấm không đóng bảng',
        );

        await tester.tap(find.text(LfgStrings.sideLabel('B', 0, 2)));
        await tester.pumpAndSettle();
        expect(picked, 'B');
      },
    );
  });

  group('B11 bộ lọc bảng tin như Web', () {
    LfgFeedItem item({int hour = 18, int fairPlay = 95, double? km}) =>
        LfgFeedItem(
          match: _match(startHour: hour, hostFairPlay: fairPlay),
          distanceKm: km,
        );

    test('khung giờ (chọn nhiều), khoảng cách, Host Fair Play ≥ 90', () {
      const none = LfgExtraFilters();
      expect(none.count, 0);
      expect(none.accepts(item()), isTrue);

      const morning = LfgExtraFilters(dayParts: {LfgDayPart.morning});
      expect(morning.accepts(item(hour: 7)), isTrue);
      expect(morning.accepts(item(hour: 18)), isFalse);
      const morningEvening = LfgExtraFilters(
        dayParts: {LfgDayPart.morning, LfgDayPart.evening},
      );
      expect(morningEvening.accepts(item(hour: 18)), isTrue);
      expect(morningEvening.accepts(item(hour: 13)), isFalse);

      const near = LfgExtraFilters(maxKm: 5);
      expect(near.accepts(item(km: 4.9)), isTrue);
      expect(near.accepts(item(km: 7)), isFalse);
      expect(
        near.accepts(item()),
        isTrue,
        reason: 'không có khoảng cách thì không loại',
      );

      const fair = LfgExtraFilters(fairPlay90: true);
      expect(fair.accepts(item(fairPlay: 90)), isTrue);
      expect(fair.accepts(item(fairPlay: 89)), isFalse);
      expect(
        const LfgExtraFilters(
          dayParts: {LfgDayPart.evening},
          maxKm: 3,
          fairPlay90: true,
        ).count,
        3,
      );
    });
  });

  group('B12 môn và trình độ trong Hồ sơ', () {
    testWidgets(
      'như Web: thêm môn (trình độ theo khảo sát Elo, chưa làm = Mới chơi), xóa môn — lưu vào hồ sơ',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: ProfileSportsSection()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // Tài khoản demo đã có Cầu lông (Trung bình) từ khảo sát.
        expect(find.text(Sport.badminton.label), findsOneWidget);
        expect(find.text(SkillLevel.intermediate.label), findsOneWidget);

        await tester.tap(find.text(ProfileStrings.addSport));
        await tester.pumpAndSettle();
        expect(
          find.text(Sport.badminton.label),
          findsOneWidget,
          reason: 'môn đã có không hiện lại trong danh sách thêm',
        );
        await tester.tap(find.text(Sport.tennis.label));
        await tester.pumpAndSettle();
        expect(find.text(Sport.tennis.label), findsOneWidget);
        var saved = await tester.runAsync(
          () => AppRepositories.playerProfile.getMySports(),
        );
        expect(saved!.map((s) => (s.sport, s.level)), [
          (Sport.badminton, SkillLevel.intermediate),
          (Sport.tennis, SkillLevel.beginner),
        ]);

        await tester.tap(find.byTooltip(ProfileStrings.removeSport).last);
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(TextButton, ProfileStrings.removeSport),
        );
        await tester.pumpAndSettle();
        expect(find.text(Sport.tennis.label), findsNothing);
        saved = await tester.runAsync(
          () => AppRepositories.playerProfile.getMySports(),
        );
        expect(saved!.map((s) => (s.sport, s.level)), [
          (Sport.badminton, SkillLevel.intermediate),
        ]);
      },
    );
  });

  testWidgets(
    'bố cục: bảng chọn phe và khối môn không tràn ở máy nhỏ / chữ to',
    (tester) async {
      await expectNoOverflow(
        tester,
        'Khối môn và trình độ',
        () => const Scaffold(
          body: SingleChildScrollView(child: ProfileSportsSection()),
        ),
      );
      await expectNoOverflow(
        tester,
        'Bảng chọn phe',
        () => Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => pickClaimSide(context, _match(sideSize: 2)),
              child: const Text('mở'),
            ),
          ),
        ),
        interact: (tester) async {
          await tester.tap(find.text('mở'));
          await settleFrames(tester);
        },
      );
    },
  );
}
