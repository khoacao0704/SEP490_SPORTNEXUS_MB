import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test1/core/strings/lfg_strings.dart';
import 'package:test1/core/strings/player_tournament_strings.dart';
import 'package:test1/core/strings/team_strings.dart';
import 'package:test1/data/api/api_player_tournament_repository.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/mock/mock_team_repository.dart';
import 'package:test1/models/sport.dart';
import 'package:test1/models/team.dart';
import 'package:test1/models/tournament_listing.dart';
import 'package:test1/screens/tournament/tournament_register_screen.dart';
import 'package:test1/widgets/lfg/team_picker.dart';

Team _team(
  String id, {
  Sport? sport = Sport.football,
  String sportName = '',
  int members = 5,
}) => Team(
  id: id,
  name: 'Đội $id',
  sport: sport,
  sportName: sportName,
  captainId: 'me',
  members: [
    for (var i = 0; i < members; i++)
      TeamMember(accountId: '$id-$i', fullName: 'Người $i'),
  ],
);

final _teams = [
  _team('bd'),
  _team('cl', sport: Sport.badminton),
  _team('la', sport: null, sportName: 'Bóng bàn'),
  _team('cu', sport: null),
];

class _Teams extends MockTeamRepository {
  @override
  Future<List<Team>> getMyTeams() async => _teams;
}

void main() {
  testWidgets(
    'LFG bóng đá: ẩn đội cầu lông / môn lạ, đội chưa khai môn hiện mờ kèm lý do',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CaptainTeamDropdown(
              teams: _teams,
              sport: Sport.football,
              sideSize: 5,
              selectedId: null,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.tap(find.text(LfgStrings.pickTeamHint));
      await tester.pumpAndSettle();
      expect(find.text('Đội bd'), findsWidgets);
      expect(find.text('Đội cu'), findsWidgets);
      expect(find.text(TeamStrings.needsSportShort), findsOneWidget);
      expect(find.text('Đội cl'), findsNothing);
      expect(find.text('Đội la'), findsNothing);
      expect(find.text(LfgStrings.teamWrongSport), findsNothing);
    },
  );

  testWidgets(
    'Đăng ký giải bóng đá: chỉ hiện đội bóng đá, tự chọn đội đúng môn',
    (tester) async {
      final saved = AppRepositories.team;
      addTearDown(() => AppRepositories.team = saved);
      AppRepositories.team = _Teams();
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const details = TournamentDetails(
        info: TournamentListItem(
          id: 't1',
          name: 'Giải bóng đá',
          phase: TournamentPhase.open,
          facilityId: 'f1',
          facilityName: 'Sân A',
          sport: Sport.football,
        ),
        divisions: [
          TournamentDivision(
            id: 'd1',
            name: 'Bảng 5 người',
            type: DivisionType.premadeTeams,
            maxEntries: 8,
            minTeamSize: 5,
            maxTeamSize: 7,
            entryFee: 0,
            phase: TournamentPhase.open,
            isRegistrationOpen: true,
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: TournamentRegisterScreen(
            details: details,
            division: details.divisions.first,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đội bd'), findsOneWidget);
      expect(find.text('Đội cu'), findsOneWidget);
      expect(find.text(TeamStrings.needsSportShort), findsOneWidget);
      expect(find.text('Đội cl'), findsNothing);
      expect(find.text('Đội la'), findsNothing);
      final picked = tester.widget<RadioGroup<String>>(
        find.byType(RadioGroup<String>),
      );
      expect(picked.groupValue, 'bd');
    },
  );

  test('isOtherSport: chưa khai môn không tính là khác môn', () {
    expect(_team('cu', sport: null).isOtherSport(Sport.football), isFalse);
    expect(
      _team(
        'la',
        sport: null,
        sportName: 'Bóng bàn',
      ).isOtherSport(Sport.football),
      isTrue,
    );
    expect(
      _team('cl', sport: Sport.badminton).isOtherSport(Sport.football),
      isTrue,
    );
    expect(_team('bd').isOtherSport(Sport.football), isFalse);
  });

  test(
    'BE không gửi số người mỗi đội: để null, đội bao nhiêu người cũng vừa',
    () {
      final d = ApiPlayerTournamentRepository.divisionFromApi({
        'id': 'd1',
        'name': 'Vua Cactus',
        'categoryType': 'PREMADE_TEAMS',
        'minTeamSize': null,
        'maxTeamSize': null,
        'status': 'OPEN',
      });
      expect(d.minTeamSize, isNull);
      expect(d.maxTeamSize, isNull);
      expect(d.fitsTeamSize(1), isTrue);
      expect(d.fitsTeamSize(3), isTrue);
      expect(
        PlayerTournamentStrings.teamSize(null, null),
        'Số người / đội theo ban tổ chức',
      );
      expect(PlayerTournamentStrings.teamSize(5, 7), '5–7 người / đội');
      expect(PlayerTournamentStrings.teamSize(null, 7), 'tối đa 7 người / đội');
    },
  );

  testWidgets(
    'Đăng ký giải không có số người: đội 1 người và 3 người đều chọn được',
    (tester) async {
      final saved = AppRepositories.team;
      addTearDown(() => AppRepositories.team = saved);
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final teams = [_team('mot', members: 1), _team('ba', members: 3)];
      AppRepositories.team = _FixedTeams(teams);
      const details = TournamentDetails(
        info: TournamentListItem(
          id: 't2',
          name: 'Vua Cactus',
          phase: TournamentPhase.open,
          facilityId: 'f1',
          facilityName: 'Sân A',
          sport: Sport.football,
        ),
        divisions: [
          TournamentDivision(
            id: 'd1',
            name: 'Vua Cactus',
            type: DivisionType.premadeTeams,
            maxEntries: 8,
            entryFee: 0,
            phase: TournamentPhase.open,
            isRegistrationOpen: true,
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: TournamentRegisterScreen(
            details: details,
            division: details.divisions.first,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(PlayerTournamentStrings.teamSizeRequired(null, null)),
        findsOneWidget,
      );
      expect(find.textContaining('1 người / đội'), findsNothing);
      expect(find.textContaining('không đủ điều kiện'), findsNothing);
      for (final id in ['mot', 'ba']) {
        final tile = tester.widget<RadioListTile<String>>(
          find.widgetWithText(RadioListTile<String>, 'Đội $id'),
        );
        expect(tile.enabled, isTrue, reason: 'Đội $id phải chọn được');
      }
    },
  );
}

class _FixedTeams extends MockTeamRepository {
  final List<Team> teams;
  _FixedTeams(this.teams);

  @override
  Future<List<Team>> getMyTeams() async => teams;
}
