import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/strings/match_strings.dart';
import 'package:test1/core/strings/organizer_strings.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/mock/mock_auth_repository.dart';
import 'package:test1/data/mock/mock_host_tournament_repository.dart';
import 'package:test1/data/mock/mock_player_tournament_repository.dart';
import 'package:test1/data/mock/mock_team_repository.dart';
import 'package:test1/models/organized_tournament.dart';
import 'package:test1/screens/tournament/organized_tournament_screen.dart';
import 'package:test1/screens/tournament/organized_tournaments_tab.dart';

import '../helpers/layout_check.dart';

/// Chốt 04/12/2026: mobile chỉ XEM giải do tài khoản mình tạo; tạo giải và mọi thao tác quản lý chỉ làm trên Web.
void main() {
  late MockHostTournamentRepository host;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    host = MockHostTournamentRepository(latency: Duration.zero);
    AppRepositories.hostTournament = host;
    AppRepositories.playerTournament = MockPlayerTournamentRepository(
      teams: MockTeamRepository(latency: Duration.zero),
      latency: Duration.zero,
    );
    final auth = MockAuthRepository(latency: Duration.zero);
    AppRepositories.auth = auth;
    await auth.login('player@sportnexus.vn', 'Player@123');
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1600, 8000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: Scaffold(body: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Không còn nút / ô nào để quản lý giải.
  void expectNoManagement() {
    for (final label in [
      OrganizerStrings.createNew,
      OrganizerStrings.editInfo,
      OrganizerStrings.cancel,
      OrganizerStrings.delete,
      OrganizerStrings.saveFee,
      OrganizerStrings.checkIn,
      OrganizerStrings.generate,
      OrganizerStrings.invite,
      OrganizerStrings.addStaff,
      MatchStrings.autoSchedule,
      MatchStrings.blockAction,
    ]) {
      expect(find.text(label), findsNothing, reason: label);
    }
    expect(find.byType(TextField), findsNothing);
  }

  testWidgets(
    'danh sách: không có nút tạo giải, nhắc tạo trên web; lọc nhóm vẫn dùng được',
    (tester) async {
      await pump(tester, const OrganizedTournamentsTab());
      expect(find.text(OrganizerStrings.createNew), findsNothing);
      expect(find.text(OrganizerStrings.createOnWeb), findsOneWidget);
      expect(find.text('${OrganizerStrings.all} (3)'), findsOneWidget);
      expect(
        find.text(OrganizerStrings.rejectedBanner('Thiếu hợp đồng thuê sân.')),
        findsOneWidget,
      );
      await tester.tap(find.text('${OrganizedGroup.pending.label} (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Giải Pickleball Giao lưu Quận 7'), findsNothing);
      expect(find.text('Giải Cầu Lông Bán chuyên'), findsOneWidget);
    },
  );

  testWidgets(
    'giải đang mở đăng ký: xem thông tin + người tham gia, không thao tác gì được',
    (tester) async {
      await pump(tester, const OrganizedTournamentScreen(tournamentId: 'ht-1'));
      expect(find.text(OrganizerStrings.manageTitle), findsOneWidget);
      expect(find.text('Giải Pickleball Giao lưu Quận 7'), findsOneWidget);
      expect(
        find.text(OrganizerStrings.participantsTitle(false, 3, 8)),
        findsOneWidget,
      );
      expect(find.text('Lê Minh Tuấn'), findsOneWidget);
      expect(find.text(OrganizerStrings.checkedIn), findsOneWidget);
      expect(find.text(OrganizerStrings.manageOnWeb), findsOneWidget);
      expect(find.byTooltip(OrganizerStrings.remove), findsNothing);
      expectNoManagement();
    },
  );

  testWidgets('giải đang thi đấu: xem sơ đồ, trận không bấm để nhập tỉ số', (
    tester,
  ) async {
    await host.generateBracket('ht-1', null);
    await pump(tester, const OrganizedTournamentScreen(tournamentId: 'ht-1'));
    expect(find.text(OrganizerStrings.bracketTitle), findsOneWidget);
    expect(find.text(MatchStrings.tapToScore), findsNothing);
    expectNoManagement();
  });

  testWidgets('bố cục: danh sách và màn xem giải', (tester) async {
    Future<void> scrollToEnd(WidgetTester t) async {
      for (var i = 0; i < 12; i++) {
        await t.drag(
          find.byType(Scrollable).first,
          const Offset(0, -400),
          warnIfMissed: false,
        );
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    await expectNoOverflow(
      tester,
      'Giải tôi tổ chức',
      () => const Scaffold(body: OrganizedTournamentsTab()),
      interact: scrollToEnd,
    );
    await expectNoOverflow(
      tester,
      'Xem giải bị từ chối',
      () => const OrganizedTournamentScreen(tournamentId: 'ht-2'),
      interact: scrollToEnd,
    );
  });
}
