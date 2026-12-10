import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/strings/lfg_strings.dart';
import 'package:test1/data/api/api_client.dart';
import 'package:test1/data/api/api_error_codes.dart';
import 'package:test1/data/api/api_facility_repository.dart';
import 'package:test1/data/api/api_lfg_repository.dart';
import 'package:test1/data/api/token_store.dart';
import 'package:test1/data/repositories/lfg_repository.dart';
import 'package:test1/data/session_store.dart';
import 'package:test1/models/app_user.dart';
import 'package:test1/models/booking.dart' show PlayerLookup;
import 'package:test1/models/facility.dart';
import 'package:test1/models/lfg_match.dart';
import 'package:test1/models/player_survey.dart';
import 'package:test1/models/sport.dart';
import 'package:test1/models/time_slot.dart';
import 'package:test1/models/user_role.dart';

/// Giả lập server: trả JSON theo "METHOD path", ghi lại request đã gửi. Không gọi mạng.
class _FakeServer implements HttpClientAdapter {
  final Map<String, (int, Object?)> routes = {};
  final List<RequestOptions> requests = [];

  void ok(String method, String path, Object? data) =>
      routes['$method $path'] = (200, {'statusCode': 200, 'message': 'OK', 'data': data});

  void fail(String method, String path, int code, String message) =>
      routes['$method $path'] = (code, {'statusCode': code, 'message': message, 'data': null});

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final route = routes['${options.method} ${options.path}'];
    if (route == null) return ResponseBody.fromString('', 404);
    final (status, body) = route;
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _me = 'u-me';
const _badminton = 'cat-badminton';

/// Một kèo như BE trả (bảng tin / my-cards); [extra] ghi đè trường.
Map<String, dynamic> _card({
  String id = 'c1',
  int totalSlots = 3,
  int remaining = 2,
  String hostId = 'u-host',
  String sport = 'Cầu lông',
  int daysAhead = 4,
  Map<String, dynamic> extra = const {},
}) {
  final start = DateTime.now().add(Duration(days: daysAhead)).toUtc();
  return {
    'id': id,
    'bookingId': 'b-$id',
    'hostId': hostId,
    'hostName': 'Chủ Kèo',
    'hostFairPlayScore': 92.5,
    'facilityId': 'f1',
    'facilityName': 'Hà Nội Badminton Center',
    'facilityAddress': '36 Trần Duy Hưng, Cầu Giấy, Hà Nội',
    'latitude': 21.01,
    'longitude': 105.8,
    'distanceKm': 1.5,
    'courtName': 'Sân 1',
    'sportName': sport,
    'startTime': start.toIso8601String(),
    'endTime': start.add(const Duration(hours: 1)).toIso8601String(),
    'description': 'Trình độ trung bình',
    'totalSlots': totalSlots,
    'remainingSlots': remaining,
    'sideSize': null,
    'format': null,
    'pricePerPerson': 50000,
    'requireApproval': false,
    'status': remaining == 0 ? 'FILLED' : 'PENDING',
    'createdAt': DateTime.now().toUtc().toIso8601String(),
    ...extra,
  };
}

void main() {
  late _FakeServer server;
  late ApiLfgRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SessionStore.save(
      const AppUser(id: _me, fullName: 'Khoa Cao', email: 'k@x.com', phone: '0978809952', role: UserRole.player, fairPlayScore: 90),
      rememberMe: true,
    );
    server = _FakeServer();
    final tokens = MemoryTokenStore();
    await tokens.write('token');
    final dio = Dio(BaseOptions(baseUrl: 'https://be.test', validateStatus: (_) => true))..httpClientAdapter = server;
    final api = ApiClient(tokens: tokens, dio: dio);
    repo = ApiLfgRepository(api: api, facility: ApiFacilityRepository(api: api));
    server.ok('GET', ApiFacilityRepository.sportsPath, [
      {'id': _badminton, 'name': 'Cầu lông'},
    ]);
  });

  test('gợi ý: đọc card + điểm + lý do; bỏ phần tử không có card', () async {
    server.ok('GET', ApiLfgRepository.recommendedPath, [
      {
        'card': _card(id: 'r1', extra: {'skillLevelTag': 'INTERMEDIATE'}),
        'score': 87.4,
        'reasons': ['Cùng trình độ Trung bình', 'Cách bạn 2.5 km'],
      },
      {'score': 50},
    ]);
    final recs = await repo.getRecommended(limit: 99);
    expect(server.requests.last.queryParameters, {'limit': 50});
    expect(recs.single.match.id, 'r1');
    expect(recs.single.score, 87);
    expect(recs.single.reasons, hasLength(2));
    expect(recs.single.distanceKm, 1.5);
    expect(recs.single.match.skillLevel, SkillLevel.intermediate);
  });

  test('bảng tin: gửi trình độ + giá mỗi người tối đa', () async {
    server.ok('GET', ApiLfgRepository.feedPath, {'items': <Object>[]});
    await repo.getFeed(
      const LfgFeedQuery(city: 'x', skillLevel: SkillLevel.advanced, maxPricePerPerson: 100000),
    );
    expect(server.requests.last.queryParameters['skillLevelTag'], 'ADVANCED');
    expect(server.requests.last.queryParameters['maxPricePerPerson'], 100000);
  });

  test('tạo kèo nhiều ca: gửi ca đầu + numberOfSlots + trình độ; ca không liền nhau bị chặn', () async {
    final start = DateTime.now().add(const Duration(days: 3));
    TimeSlot slot(String id, DateTime s, {String court = 'Sân 1'}) => TimeSlot(
      id: id,
      facilityId: 'f1',
      sport: Sport.badminton,
      courtName: court,
      start: s,
      end: s.add(const Duration(hours: 2)),
      price: 200000,
      isAvailable: true,
    );
    final facility = Facility(
      id: 'f1',
      name: 'X',
      address: '',
      city: '',
      district: '',
      location: Facility.noLocation,
      offerings: const [],
      rating: 0,
      reviewCount: 0,
      imageUrls: const [],
      openTime: '06:00',
      closeTime: '22:00',
      phone: '',
    );
    server.routes['POST ${ApiLfgRepository.feedPath}'] = (
      201,
      {'statusCode': 201, 'message': 'OK', 'data': _card(hostId: _me, extra: {'skillLevelTag': 'ADVANCED'})},
    );
    final a = slot('s1', start);
    final b = slot('s2', start.add(const Duration(hours: 2)));
    final match = await repo.createMatch(
      hold: SlotHold(holdId: 'h', slots: [b, a], expiresAt: start),
      facility: facility,
      format: LfgFormat.doubles,
      skillLevel: SkillLevel.advanced,
    );
    expect(server.requests.last.data, {
      'courtSlotId': 's1',
      'numberOfSlots': 2,
      'slotsNeeded': 3,
      'sideSize': 2,
      'skillLevelTag': 'ADVANCED',
    });
    expect(match.skillLevel, SkillLevel.advanced);

    final gap = slot('s3', start.add(const Duration(hours: 5)));
    await expectLater(
      repo.createMatch(hold: SlotHold(holdId: 'h', slots: [a, gap], expiresAt: start), facility: facility, format: LfgFormat.doubles),
      throwsA(isA<LfgException>().having((e) => e.message, 'message', LfgStrings.slotsNotConsecutive)),
    );
    final otherCourt = slot('s4', start.add(const Duration(hours: 2)), court: 'Sân 2');
    await expectLater(
      repo.createMatch(
        hold: SlotHold(holdId: 'h', slots: [a, otherCourt], expiresAt: start),
        facility: facility,
        format: LfgFormat.doubles,
      ),
      throwsA(isA<LfgException>()),
    );
    expect(repo.maxSlotsPerMatch, 6);
  });

  test('khác bản giả lập: không lọc khu vực, host trả cả sân và chỉ hủy kèo', () {
    expect(repo.supportsAreaFilter, isFalse);
    expect(repo.hostPaysCourt, isTrue);
    expect(repo.hostCanLeave, isFalse);
    expect(repo.createCost(200000, LfgFormat.doubles), 200000);
  });

  test('chuyển dữ liệu: cộng chỗ của host, ghép 4 = host + 3 suất, giá mỗi người của BE', () {
    final m = ApiLfgRepository.matchFromApi(_card(), myId: _me)!;
    expect(m.totalSlots, 4);
    expect(m.format, LfgFormat.doubles);
    expect(m.formatLabel, LfgFormat.doubles.label);
    expect(m.slotsLeft, 2);
    expect(m.members.length, 2); // host + 1 người đã vào
    expect(m.host.name, 'Chủ Kèo');
    expect(m.host.fairPlayScore, 93);
    expect(m.depositPerSlot, 50000);
    expect(m.isFull, isFalse);
    expect(m.district, '36 Trần Duy Hưng, Cầu Giấy, Hà Nội');
    expect(m.bookingId, 'b-c1');

    final filled = ApiLfgRepository.matchFromApi(_card(remaining: 0), myId: _me)!;
    expect(filled.isFull, isTrue);

    // Kèo tạo trên Web: 5v5, hoặc ghép lẻ 3 người.
    final team = ApiLfgRepository.matchFromApi(
        _card(sport: 'Bóng đá', totalSlots: 9, remaining: 5, extra: {'sideSize': 5, 'format': '5v5'}), myId: _me)!;
    expect(team.format, LfgFormat.teamVsTeam);
    expect(team.totalSlots, 10);
    expect(team.formatLabel, '5v5');
    final three = ApiLfgRepository.matchFromApi(_card(totalSlots: 2, remaining: 2), myId: _me)!;
    expect(three.formatLabel, LfgStrings.playersLabel(3));

    // Môn app chưa có thì bỏ qua; kèo đã hủy.
    expect(ApiLfgRepository.matchFromApi(_card(sport: 'Bóng chuyền'), myId: _me), isNull);
    final cancelled = ApiLfgRepository.matchFromApi(_card(extra: {'status': 'CANCELLED'}), myId: _me)!;
    expect(cancelled.cancelReason, LfgCancelReason.cancelled);
  });

  test('chi tiết: thành viên là người ACCEPTED, người được mời là chỗ đang giữ; trạng thái của mình', () {
    final m = ApiLfgRepository.matchFromApi(
      _card(remaining: 1, extra: {
        'myStatus': 'INVITED',
        'participants': [
          {'userId': 'u-a', 'fullName': 'An', 'fairPlayScore': 88.0, 'status': 'ACCEPTED', 'joinedAt': DateTime.now().toUtc().toIso8601String()},
          {'userId': _me, 'fullName': 'Khoa Cao', 'fairPlayScore': 90.0, 'status': 'INVITED'},
          {'userId': 'u-b', 'fullName': 'Bình', 'fairPlayScore': 70.0, 'status': 'LEFT'},
        ],
      }),
      myId: _me,
    )!;
    expect(m.members.map((x) => x.name), ['Chủ Kèo', 'An']);
    expect(m.heldSlots, 1);
    expect(m.myStatus, LfgMyStatus.invited);
    expect(m.isMember(_me), isFalse);
  });

  test('bảng tin: gửi môn + vị trí, sớm nhất trước; lọc thể thức gửi SideSize + lọc lại trên máy', () async {
    server.ok('GET', ApiLfgRepository.feedPath, {
      'items': [_card(id: 'c1'), _card(id: 'c2', totalSlots: 1, remaining: 1)],
    });

    final all = await repo.getFeed(const LfgFeedQuery(city: '', sport: Sport.badminton));
    final request = server.requests.last;
    expect(request.queryParameters['categoryId'], _badminton);
    expect(request.queryParameters['sortBy'], 'soonest');
    expect(all.map((i) => i.match.id), ['c1', 'c2']);
    expect(all.first.distanceKm, 1.5);

    final singles = await repo.getFeed(const LfgFeedQuery(city: '', format: LfgFormat.singles));
    expect(singles.map((i) => i.match.id), ['c2']);
    // Như Web: lọc thể thức gửi số người mỗi phe.
    expect(server.requests.last.queryParameters['SideSize'], 1);
    expect(all.length, 2);
  });

  test('kèo của tôi: kèo mình tạo + kèo tham gia; bỏ kèo đã rời / bị từ chối', () async {
    server.ok('GET', ApiLfgRepository.myCardsPath, [_card(id: 'host', hostId: _me, daysAhead: 5)]);
    server.ok('GET', ApiLfgRepository.joinedPath, [
      _card(id: 'joined', daysAhead: 3, extra: {'myStatus': 'ACCEPTED'}),
      _card(id: 'left', extra: {'myStatus': 'LEFT'}),
      _card(id: 'pending', daysAhead: 4, extra: {'myStatus': 'PENDING'}),
      _card(id: 'withdrawn', extra: {'myStatus': 'CANCELLED'}), // mình rút yêu cầu, kèo vẫn mở
      _card(id: 'gone', daysAhead: 2, extra: {'myStatus': 'CANCELLED', 'status': 'CANCELLED'}), // kèo bị hủy
    ]);

    final mine = await repo.getMyMatches();
    expect(mine.map((m) => m.id), ['joined', 'pending', 'host', 'gone']);
    expect(mine.last.cancelReason, LfgCancelReason.cancelled);
    expect(mine.first.isMember(_me), isTrue);
    expect(mine[1].myStatus, LfgMyStatus.pendingApproval);
    expect(mine[2].isHostedBy(_me), isTrue);
  });

  test('vào kèo: giữ chỗ trên máy rồi gọi claim khi xác nhận thanh toán; hết chỗ thì báo ngay', () async {
    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card());
    server.ok('POST', ApiLfgRepository.claimPath('c1'), {'lfgCardId': 'c1', 'status': 'ACCEPTED', 'amountPaid': 50000});

    final claim = await repo.claimSlot('c1');
    expect(claim.amount, 50000);
    expect(server.requests.where((r) => r.method == 'POST'), isEmpty);

    await repo.confirmClaim(claim.claimId, side: 'A');
    final post = server.requests.where((r) => r.method == 'POST').single;
    expect(post.path, ApiLfgRepository.claimPath('c1'));
    expect(post.data, {'side': 'A'}); // chọn phe như Web; bỏ trống = hệ thống tự xếp
    await expectLater(repo.confirmClaim(claim.claimId), throwsA(isA<LfgException>()));

    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card(remaining: 0));
    await expectLater(
      repo.claimSlot('c1'),
      throwsA(isA<LfgException>().having((e) => e.message, 'message', LfgStrings.full)),
    );
  });

  test('kèo Đội vs Đội: đọc 2 đội + phe; nhận kèo gửi challengerTeamId; tạo kèo gửi hostTeamId + sideSize', () async {
    final filled = ApiLfgRepository.matchFromApi(
      _card(totalSlots: 9, remaining: 0, sport: 'Bóng đá', extra: {
        'sideSize': 5,
        'format': '5v5',
        'hostTeamId': 't-a',
        'hostTeamName': 'FC Sài Gòn',
        'challengerTeamId': 't-b',
        'challengerTeamName': 'Kiệt FC',
        'participants': [
          {'userId': 'u1', 'fullName': 'An', 'status': 'ACCEPTED', 'side': 'A'},
          {'userId': 'u2', 'fullName': 'Bình', 'status': 'ACCEPTED', 'side': 'b'},
        ],
      }),
      myId: _me,
    )!;
    expect(filled.isTeamMatch, isTrue);
    expect(filled.hostTeam!.name, 'FC Sài Gòn');
    expect(filled.challengerTeam!.name, 'Kiệt FC');
    expect(filled.sideSize, 5);
    expect(filled.totalSlots, 10);
    expect(filled.host.side, 'A');
    expect(filled.members.map((m) => m.side), ['A', 'A', 'B']);

    final waiting = ApiLfgRepository.matchFromApi(_card(), myId: _me)!;
    expect(waiting.isTeamMatch, isFalse);

    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card(extra: {'hostTeamId': 't-a', 'hostTeamName': 'FC Sài Gòn', 'sideSize': 1}));
    server.ok('POST', ApiLfgRepository.claimPath('c1'), {'lfgCardId': 'c1'});
    final claim = await repo.claimSlot('c1');
    await repo.confirmClaim(claim.claimId, teamId: 't-b');
    expect(server.requests.where((r) => r.method == 'POST').last.data, {'challengerTeamId': 't-b'});

    final start = DateTime.now().add(const Duration(days: 3));
    final slot = TimeSlot(
      id: 's1',
      facilityId: 'f1',
      sport: Sport.football,
      courtName: 'Sân 1',
      start: start,
      end: start.add(const Duration(hours: 1)),
      price: 1000000,
      isAvailable: true,
    );
    final facility = Facility(
      id: 'f1',
      name: 'Sân bóng',
      address: '',
      city: '',
      district: '',
      location: Facility.noLocation,
      offerings: const [],
      rating: 0,
      reviewCount: 0,
      imageUrls: const [],
      openTime: '06:00',
      closeTime: '22:00',
      phone: '',
    );
    server.routes['POST ${ApiLfgRepository.feedPath}'] = (
      201,
      {'statusCode': 201, 'message': 'OK', 'data': _card(hostId: _me, sport: 'Bóng đá', totalSlots: 9, remaining: 9, extra: {'hostTeamId': 't-a', 'sideSize': 5})},
    );
    await repo.createMatch(
      hold: SlotHold(holdId: 'h', slots: [slot], expiresAt: start),
      facility: facility,
      format: LfgFormat.teamVsTeam,
      hostTeamId: 't-a',
      sideSize: 5,
    );
    expect(server.requests.last.data, {'courtSlotId': 's1', 'hostTeamId': 't-a', 'sideSize': 5});
  });

  test('vào kèo bị BE chặn (Fair Play / ví không đủ): hiện câu của BE', () async {
    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card());
    server.fail('POST', ApiLfgRepository.claimPath('c1'), 403, 'Điểm Fair Play của bạn (25) thấp hơn mức tối thiểu 30');
    final claim = await repo.claimSlot('c1');
    await expectLater(
      repo.confirmClaim(claim.claimId),
      throwsA(isA<LfgException>().having((e) => e.message, 'message', contains('Fair Play'))),
    );
  });

  test('tạo kèo: không gửi công tắc duyệt (như Web), gửi số người mỗi phe, cần thêm (số người − 1); chặn ngoài 48h–5 ngày; Fair Play / khảo sát do BE chặn', () async {
    final start = DateTime.now().add(const Duration(days: 3));
    final slot = TimeSlot(
      id: 's1',
      facilityId: 'f1',
      sport: Sport.badminton,
      courtName: 'Sân 1',
      start: start,
      end: start.add(const Duration(hours: 1)),
      price: 200000,
      isAvailable: true,
    );
    final facility = Facility(
      id: 'f1',
      name: 'Hà Nội Badminton Center',
      address: '36 Trần Duy Hưng',
      city: '',
      district: '',
      location: Facility.noLocation,
      offerings: const [],
      rating: 0,
      reviewCount: 0,
      imageUrls: const [],
      openTime: '06:00',
      closeTime: '22:00',
      phone: '',
    );
    server.routes['POST ${ApiLfgRepository.feedPath}'] = (
      201,
      {'statusCode': 201, 'message': 'OK', 'data': _card(hostId: _me, totalSlots: 3, remaining: 3, extra: {'bookingTotalAmount': 200000})},
    );

    final match = await repo.createMatch(
      hold: SlotHold(holdId: 'local-1', slots: [slot], expiresAt: start),
      facility: facility,
      format: LfgFormat.doubles,
      note: ' Trình độ khá ',
    );
    expect(server.requests.last.data, {
      'courtSlotId': 's1',
      'slotsNeeded': 3,
      'sideSize': 2,
      'description': 'Trình độ khá',
    });
    expect(match.isHostedBy(_me), isTrue);
    expect(match.courtPrice, 200000);

    final tooSoon = TimeSlot(
      id: 's2',
      facilityId: 'f1',
      sport: Sport.badminton,
      courtName: 'Sân 1',
      start: DateTime.now().add(const Duration(hours: 20)),
      end: DateTime.now().add(const Duration(hours: 21)),
      price: 200000,
      isAvailable: true,
    );
    await expectLater(
      repo.createMatch(hold: SlotHold(holdId: 'x', slots: [tooSoon], expiresAt: start), facility: facility, format: LfgFormat.doubles),
      throwsA(isA<LfgException>().having((e) => e.message, 'message', LfgStrings.createWindow)),
    );

    // Fair Play thấp: app KHÔNG tự chặn bằng điểm lưu trên máy, BE chặn (403) → hiện nguyên câu của BE.
    await SessionStore.save(
      const AppUser(id: _me, fullName: 'Khoa Cao', email: 'k@x.com', phone: '0978809952', role: UserRole.player, fairPlayScore: 25),
      rememberMe: true,
    );
    const blocked = 'Điểm Fair Play của bạn (25) thấp hơn mức tối thiểu 30 để tham gia ghép kèo.';
    server.routes['POST ${ApiLfgRepository.feedPath}'] = (403, {'statusCode': 403, 'message': blocked, 'data': null});
    await expectLater(
      repo.createMatch(hold: SlotHold(holdId: 'x', slots: [slot], expiresAt: start), facility: facility, format: LfgFormat.doubles),
      throwsA(isA<LfgException>().having((e) => e.message, 'message', blocked)),
    );

    // Chưa làm khảo sát: giữ mã lỗi của BE để app mở màn khảo sát.
    server.routes['POST ${ApiLfgRepository.feedPath}'] = (
      403,
      {'statusCode': 403, 'message': 'Bạn cần hoàn thành khảo sát.', 'errorCode': 'ONBOARDING_REQUIRED', 'data': null},
    );
    await expectLater(
      repo.createMatch(hold: SlotHold(holdId: 'x', slots: [slot], expiresAt: start), facility: facility, format: LfgFormat.doubles),
      throwsA(isA<LfgException>().having((e) => e.isOnboardingRequired, 'isOnboardingRequired', isTrue)),
    );
  });

  test('rời kèo gửi kèm lý do; hoàn theo bậc như Web (7 ngày 100%, 3 ngày 80%, 48h 50%), dưới 48h không hoàn', () async {
    expect(repo.lateLeaveAllowed, isTrue);
    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card(daysAhead: 4));
    server.ok('POST', ApiLfgRepository.leavePath('c1'), null);
    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card(daysAhead: 8));
    expect(await repo.leaveMatch('c1', reason: 'x'), 50000);
    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card(daysAhead: 4));
    expect(await repo.leaveMatch('c1', reason: ' Bận việc '), 40000);
    expect(server.requests.last.data, {'reason': 'Bận việc'});

    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card(daysAhead: 1));
    expect(await repo.leaveMatch('c1', reason: 'Bận việc'), 0);
    expect(server.requests.last.path, ApiLfgRepository.leavePath('c1'));
  });

  test('lý do rời kèo: dạng {code, label, isCustom} hoặc chuỗi', () async {
    server.ok('GET', ApiLfgRepository.leaveReasonsPath, [
      {'code': 1, 'label': 'Bận việc đột xuất', 'isCustom': false},
      {'code': 6, 'label': 'Khác', 'isCustom': true},
    ]);
    expect((await repo.getLeaveReasons()).map((r) => (r.code, r.label, r.isCustom)), [
      (1, 'Bận việc đột xuất', false),
      (6, 'Khác', true),
    ]);
    server.ok('GET', ApiLfgRepository.leaveReasonsPath, ['Ốm', 'Bận']);
    expect((await repo.getLeaveReasons()).map((r) => r.label), ['Ốm', 'Bận']);
  });

  test('host hủy kèo, chấp nhận / từ chối lời mời: gọi đúng API', () async {
    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card());
    server.ok('POST', ApiLfgRepository.cancelPath('c1'), {'lfgCardId': 'c1'});
    server.ok('POST', ApiLfgRepository.acceptPath('c1'), {'status': 'ACCEPTED', 'amountPaid': 50000});
    server.ok('POST', ApiLfgRepository.declinePath('c1'), null);

    await repo.cancelMatch('c1');
    await repo.acceptInvitation('c1');
    await repo.declineInvitation('c1');

    expect(server.requests.where((r) => r.method == 'POST').map((r) => r.path), [
      ApiLfgRepository.cancelPath('c1'),
      ApiLfgRepository.acceptPath('c1'),
      ApiLfgRepository.declinePath('c1'),
    ]);
  });

  test('kèo cần duyệt: đọc requireApproval, người chờ duyệt và người đã rời / bị loại / từ chối; bỏ host trùng', () {
    final now = DateTime.now().toUtc().toIso8601String();
    final m = ApiLfgRepository.matchFromApi(
      _card(hostId: _me, remaining: 1, extra: {
        'requireApproval': true,
        'participants': [
          {'userId': _me, 'fullName': 'Khoa Cao', 'fairPlayScore': 90.0, 'status': 'ACCEPTED'},
          {'userId': 'u-a', 'fullName': 'An', 'fairPlayScore': 88.0, 'status': 'ACCEPTED', 'joinedAt': now},
          {'userId': 'u-p', 'fullName': 'Phúc', 'fairPlayScore': 75.0, 'status': 'PENDING', 'joinedAt': now},
          {'userId': 'u-b', 'fullName': 'Bình', 'fairPlayScore': 70.0, 'status': 'LEFT'},
          {'userId': 'u-r', 'fullName': 'Rin', 'fairPlayScore': 60.0, 'status': 'REMOVED'},
          {'userId': 'u-x', 'fullName': 'Xuân', 'fairPlayScore': 65.0, 'status': 'REJECTED'},
        ],
      }),
      myId: _me,
    )!;
    expect(m.requireApproval, isTrue);
    expect(m.members.map((x) => x.name), ['Chủ Kèo', 'An']);
    expect(m.pendingMembers.map((x) => x.userId), ['u-p']);
    expect(m.pendingCount, 1);
    expect(m.pastMembers.map((x) => x.status),
        [LfgMemberStatus.left, LfgMemberStatus.removed, LfgMemberStatus.rejected]);
    expect(m.canManage(DateTime.now()), isTrue);
  });

  test('sửa kèo gửi requireApproval; duyệt / từ chối / loại / sửa kèo gọi đúng API', () async {
    server.ok('GET', ApiLfgRepository.cardPath('c1'), _card());
    server.ok('POST', ApiLfgRepository.approvePath('c1', 'u-p'), null);
    server.ok('POST', ApiLfgRepository.rejectPath('c1', 'u-x'), null);
    server.ok('DELETE', ApiLfgRepository.participantPath('c1', 'u-a'), null);
    server.ok('PUT', ApiLfgRepository.cardPath('c1'), null);

    await repo.approveRequest('c1', 'u-p');
    await repo.rejectRequest('c1', 'u-x');
    await repo.removeMember('c1', 'u-a');
    await repo.updateMatch(
      'c1',
      const LfgMatchUpdate(slotsNeeded: 2, skillLevel: SkillLevel.advanced, note: '  Đánh vui  ', requireApproval: true),
    );
    await repo.updateMatch('c1', const LfgMatchUpdate());

    final writes = server.requests.where((r) => r.method != 'GET').toList();
    expect(writes.map((r) => '${r.method} ${r.path}'), [
      'POST ${ApiLfgRepository.approvePath('c1', 'u-p')}',
      'POST ${ApiLfgRepository.rejectPath('c1', 'u-x')}',
      'DELETE ${ApiLfgRepository.participantPath('c1', 'u-a')}',
      'PUT ${ApiLfgRepository.cardPath('c1')}',
      'PUT ${ApiLfgRepository.cardPath('c1')}',
    ]);
    expect(writes[3].data, {
      'totalSlots': 2,
      'skillLevelTag': SkillLevel.advanced.apiValue,
      'description': 'Đánh vui',
      'requireApproval': true,
    });
    // Kèo đội: không gửi số người; mọi trình độ = null.
    expect(writes[4].data, {'skillLevelTag': null, 'description': '', 'requireApproval': false});
  });

  test('duyệt bị BE chặn (hết chỗ / người xin vào thiếu Điểm): hiện câu của BE', () async {
    server.fail('POST', ApiLfgRepository.approvePath('c1', 'u-p'), 400, 'Người chơi không đủ số dư.');
    await expectLater(
      repo.approveRequest('c1', 'u-p'),
      throwsA(isA<LfgException>().having((e) => e.message, 'message', 'Người chơi không đủ số dư.')),
    );
  });

  test('vé: người vào kèo dùng vé LFG; host dùng vé của đơn đặt sân', () async {
    final m = ApiLfgRepository.matchFromApi(_card(), myId: _me)!;
    server.ok('GET', ApiLfgRepository.ticketPath('c1'), {'lfgCardId': 'c1', 'qrCode': 'LFG_c1_u-me'});
    expect(await repo.getTicketCode(m, _me), 'LFG_c1_u-me');

    server.ok('GET', ApiLfgRepository.bookingTicketPath('b-c1'), 'TICKET_b-c1_u-host_123');
    expect(await repo.getTicketCode(m, 'u-host'), 'TICKET_b-c1_u-host_123');
  });

  test('tạo kèo có người đi cùng (như Web 08/12): gửi friendIds + PAYER, slotsNeeded trừ người đi cùng; quá số bị chặn',
      () async {
    final start = DateTime.now().add(const Duration(days: 3));
    final s1 = TimeSlot(
      id: 's1',
      facilityId: 'f1',
      sport: Sport.badminton,
      courtName: 'Sân 1',
      start: start,
      end: start.add(const Duration(hours: 2)),
      price: 200000,
      isAvailable: true,
    );
    final facility = Facility(
      id: 'f1',
      name: 'X',
      address: '',
      city: '',
      district: '',
      location: Facility.noLocation,
      offerings: const [],
      rating: 0,
      reviewCount: 0,
      imageUrls: const [],
      openTime: '06:00',
      closeTime: '22:00',
      phone: '',
    );
    server.routes['POST ${ApiLfgRepository.feedPath}'] = (
      201,
      {'statusCode': 201, 'message': 'OK', 'data': _card(hostId: _me)},
    );
    const friend = PlayerLookup(id: 'u-friend', fullName: 'Nguyễn An', phoneMasked: '******1111');
    await repo.createMatch(
      hold: SlotHold(holdId: 'h', slots: [s1], expiresAt: start),
      facility: facility,
      format: LfgFormat.doubles,
      friends: const [friend],
    );
    expect(server.requests.last.data, {
      'courtSlotId': 's1',
      'slotsNeeded': 2, // 4 người − chủ kèo − 1 người đi cùng
      'friendIds': ['u-friend'],
      'friendPayMode': 'PAYER',
      'sideSize': 2,
    });

    // Không có người đi cùng: không gửi friendIds.
    await repo.createMatch(hold: SlotHold(holdId: 'h', slots: [s1], expiresAt: start), facility: facility, format: LfgFormat.doubles);
    expect((server.requests.last.data as Map).containsKey('friendIds'), isFalse);
    expect((server.requests.last.data as Map)['slotsNeeded'], 3);

    // Ghép 4 chỉ mang tối đa 2 người (luôn còn 1 suất tìm người lạ).
    final calls = server.requests.length;
    await expectLater(
      repo.createMatch(
        hold: SlotHold(holdId: 'h', slots: [s1], expiresAt: start),
        facility: facility,
        format: LfgFormat.doubles,
        friends: const [
          friend,
          PlayerLookup(id: 'u-b', fullName: 'B', phoneMasked: ''),
          PlayerLookup(id: 'u-c', fullName: 'C', phoneMasked: ''),
        ],
      ),
      throwsA(isA<LfgException>().having((e) => e.message, 'message', LfgStrings.companionLimit(2))),
    );
    expect(server.requests.length, calls);
  });
}
