import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test1/data/api/api_client.dart';
import 'package:test1/data/api/api_host_tournament_repository.dart';
import 'package:test1/data/api/token_store.dart';
import 'package:test1/models/organized_tournament.dart';
import 'package:test1/models/tournament_management.dart';


/// Giải đấu đợt 3: người tham gia + điểm danh, mời giải nội bộ, thiếu người, nhân sự, sinh sơ đồ.
class _FakeServer implements HttpClientAdapter {
  final Map<String, (int, Object?)> routes = {};
  final List<RequestOptions> requests = [];

  void ok(String method, String path, Object? data) => routes['$method $path'] = (200, data);
  void fail(String method, String path, int code) => routes['$method $path'] = (code, null);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final (code, data) = routes['${options.method} ${options.path}'] ?? (400, null);
    return ResponseBody.fromString(
      jsonEncode({'statusCode': code, 'message': code == 200 ? 'OK' : 'Lỗi', 'data': data}),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('đọc / gửi BE', () {
    late _FakeServer server;
    late ApiHostTournamentRepository repo;

    setUp(() async {
      server = _FakeServer();
      final tokens = MemoryTokenStore();
      await tokens.write('token');
      final dio = Dio(BaseOptions(baseUrl: 'https://be.test', validateStatus: (_) => true))..httpClientAdapter = server;
      repo = ApiHostTournamentRepository(api: ApiClient(tokens: tokens, dio: dio));
    });

    test('người tham gia: đội kèm thành viên, đã điểm danh, lệ phí', () async {
      server.ok('GET', ApiHostTournamentRepository.participantsPath('t1'), [
        {
          'participantId': 'p1',
          'fullName': 'Khoa',
          'teamName': 'Smash',
          'teamMembers': [
            {'fullName': 'Khoa'},
            {'fullName': 'Tuấn'},
          ],
          'paymentStatus': 'PAID',
          'checkedInAt': '2026-11-27T08:00:00Z',
        },
        {'participantId': 'p2', 'fullName': 'Hà', 'username': 'ha', 'paymentStatus': 'PENDING'},
      ]);
      final list = await repo.getParticipants('t1');
      expect(list[0].displayName, 'Smash');
      expect(list[0].members, ['Khoa', 'Tuấn']);
      expect(list[0].isCheckedIn, isTrue);
      expect(list[0].paymentLabel, 'Đã đóng lệ phí');
      expect(list[1].isPaid, isFalse);
      expect(list[1].paymentLabel, 'Chưa đóng lệ phí');
    });

    test('mời / quyết định / điểm danh / sinh sơ đồ / nhân sự gửi đúng body', () async {
      server.ok('POST', ApiHostTournamentRepository.invitationsPath('t1'), null);
      server.ok('POST', ApiHostTournamentRepository.decisionPath('t1'), null);
      server.ok('POST', ApiHostTournamentRepository.checkInPath('t1'), null);
      server.ok('POST', ApiHostTournamentRepository.generatePath('t1'), null);
      server.ok('POST', ApiHostTournamentRepository.staffPath('t1'), null);
      server.ok('GET', ApiHostTournamentRepository.teamsPath, {
        'items': [
          {'id': 'team-1', 'name': 'Smash', 'captainName': 'Khoa', 'totalMembers': 2},
        ],
      });

      await repo.invite('t1', teamId: 'team-1');
      expect(server.requests.last.data, {'userId': null, 'phone': null, 'teamId': 'team-1', 'message': null});
      await repo.invite('t1', phone: ' 0912345678 ');
      expect((server.requests.last.data as Map)['phone'], '0912345678');
      await repo.decideRegistration('t1', proceed: false, reason: '  Ít người ');
      expect(server.requests.last.data, {'decision': 'CANCEL', 'newDeadline': null, 'reason': 'Ít người'});
      await repo.decideRegistration('t1', proceed: true);
      expect((server.requests.last.data as Map)['decision'], 'CONTINUE');
      await repo.checkIn('t1', 'p1');
      expect(server.requests.last.data, {'participantId': 'p1', 'qrCode': null});
      await repo.generateBracket('t1', BracketFormat.roundRobin);
      expect(server.requests.last.queryParameters, {'format': 'ROUND_ROBIN'});
      await repo.addStaff(
        't1',
        const StaffDraft(fullName: ' Minh ', phone: '0912', role: StaffRole.referee, accountId: 'u1'),
      );
      expect(server.requests.last.data, {
        'fullName': 'Minh',
        'phone': '0912',
        'role': 'REFEREE',
        'accountId': 'u1',
        'note': null,
      });
      final teams = await repo.searchTeams('smash', categoryId: 'c1');
      expect(teams.single.captainName, 'Khoa');
      expect(server.requests.last.queryParameters, {
        'keyword': 'smash',
        'pageSize': 20,
        'excludeLocked': true,
        'sportCategoryId': 'c1',
      });
    });

    test('tra cứu SĐT: có thì lấy id + họ tên; 404 = không có', () async {
      server.ok('GET', ApiHostTournamentRepository.lookupPath, {'id': 'u9', 'fullName': 'Trọng Tài', 'phoneMasked': '09***'});
      expect((await repo.lookupAccount('0912345678'))?.fullName, 'Trọng Tài');
      server.fail('GET', ApiHostTournamentRepository.lookupPath, 404);
      expect(await repo.lookupAccount('0999999999'), isNull);
    });

    test('thiếu người chỉ khi đã duyệt, còn mở, quá hạn và < 4', () {
      final now = DateTime(2026, 11, 27, 12);
      OrganizedTournament t({int count = 2, String approval = 'APPROVED', String deadline = '2026-11-27T10:00:00'}) =>
          OrganizedTournament.fromApi({
            'id': 't',
            'status': 'OPEN',
            'approvalStatus': approval,
            'registrationDeadline': deadline,
            'registeredCount': count,
          });
      expect(t().needsRegistrationDecision(now), isTrue);
      expect(t(count: 4).needsRegistrationDecision(now), isFalse);
      expect(t(approval: 'PENDING').needsRegistrationDecision(now), isFalse);
      expect(t(deadline: '2026-11-27T14:00:00').needsRegistrationDecision(now), isFalse);
    });
  });

}
