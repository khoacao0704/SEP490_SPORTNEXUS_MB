import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/constants/lfg_rules.dart';
import 'package:test1/core/strings/lfg_strings.dart';
import 'package:test1/data/mock/mock_auth_repository.dart';
import 'package:test1/data/mock/mock_facility_data.dart';
import 'package:test1/data/mock/mock_lfg_repository.dart';
import 'package:test1/data/mock/mock_review_repository.dart';
import 'package:test1/data/mock/mock_wallet_repository.dart';
import 'package:test1/data/repositories/lfg_repository.dart';
import 'package:test1/models/court_type.dart';
import 'package:test1/models/lfg_match.dart';
import 'package:test1/models/player_survey.dart' show SkillLevel;
import 'package:test1/models/sport.dart';
import 'package:test1/models/time_slot.dart';

void main() {
  late DateTime clock;
  late MockWalletRepository wallet;
  late MockLfgRepository repo;

  Future<void> loginAs(String identifier) =>
      MockAuthRepository(latency: Duration.zero).login(identifier, 'Player@123');

  Matcher lfgError(String message) => throwsA(isA<LfgException>().having((e) => e.message, 'message', message));

  const hcm = LfgFeedQuery(city: 'Hồ Chí Minh');
  String seedId(int n) => 'lfg-20261014-$n';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    clock = DateTime(2026, 10, 14, 20, 0);
    wallet = MockWalletRepository(latency: Duration.zero, now: () => clock);
    repo = MockLfgRepository(
      latency: Duration.zero,
      now: () => clock,
      wallet: wallet,
      review: MockReviewRepository(latency: Duration.zero, now: () => clock),
    );
    await loginAs('player@sportnexus.vn');
  });

  group('LfgRules', () {
    test('cọc chia đều tiền sân, làm tròn lên 1.000đ', () {
      expect(LfgRules.depositPerSlot(140000, 4), 35000);
      expect(LfgRules.depositPerSlot(630000, 2), 315000);
      expect(LfgRules.depositPerSlot(100000, 3), 34000);
    });

    test('chỉ tạo kèo cho khung giờ từ 48 giờ đến 5 ngày tới', () {
      final now = DateTime(2026, 10, 14, 20);
      expect(LfgRules.canCreateFor(now.add(const Duration(hours: 47)), now), isFalse);
      expect(LfgRules.canCreateFor(now.add(const Duration(hours: 48)), now), isTrue);
      expect(LfgRules.canCreateFor(now.add(const Duration(days: 5)), now), isTrue);
      expect(LfgRules.canCreateFor(now.add(const Duration(days: 5, minutes: 1)), now), isFalse);
    });
  });

  group('bảng tin', () {
    test('lọc theo thành phố, môn và hình thức; sớm nhất trước', () async {
      final feed = await repo.getFeed(hcm);
      expect(feed, isNotEmpty);
      expect(feed.every((i) => i.match.city == 'Hồ Chí Minh'), isTrue);
      for (var i = 1; i < feed.length; i++) {
        expect(feed[i - 1].match.start.isAfter(feed[i].match.start), isFalse);
      }

      final football = await repo.getFeed(const LfgFeedQuery(city: 'Hồ Chí Minh', sport: Sport.football));
      expect(football.map((i) => i.match.format).toSet(), {LfgFormat.teamVsTeam});

      final hanoi = await repo.getFeed(const LfgFeedQuery(city: 'Hà Nội'));
      expect(hanoi.map((i) => i.match.facilityName), ['Sân Cầu Lông Cầu Giấy']);
    });

    test('kèo mình đang tham gia có trong "Kèo của tôi"', () async {
      final mine = await repo.getMyMatches();
      expect(mine.map((m) => m.id), [seedId(10), seedId(3), seedId(9)]);
    });
  });

  group('Flash Claim', () {
    test('giữ chỗ 10 phút, thanh toán xong thì vào kèo và bị trừ cọc', () async {
      final before = await wallet.getBalance();
      final claim = await repo.claimSlot(seedId(1));
      expect(claim.amount, claim.match.depositPerSlot);
      expect(claim.expiresAt, clock.add(LfgRules.claimHold));

      final match = await repo.confirmClaim(claim.claimId);
      expect(match.isMember('u-player-001'), isTrue);
      expect(await wallet.getBalance(), before - claim.amount);
      expect((await repo.getMyMatches()).map((m) => m.id), contains(seedId(1)));
    });

    test('chỗ đang được người khác giữ thì người sau không claim được', () async {
      // Kèo 1vs1 chỉ còn 1 chỗ: Khoa Cao giữ trước.
      await repo.claimSlot(seedId(2));

      await MockAuthRepository(latency: Duration.zero).login('owner@sportnexus.vn', 'Owner@123');
      expect(() => repo.claimSlot(seedId(2)), lfgError(LfgStrings.full));
      expect((await repo.getFeed(hcm)).map((i) => i.match.id), isNot(contains(seedId(2))));
    });

    test('Fair Play dưới 30 thì không claim được', () async {
      await loginAs('restricted@sportnexus.vn');
      expect(() => repo.claimSlot(seedId(1)), lfgError(LfgStrings.blocked));
    });

    test('hết 10 phút thì không xác nhận được nữa', () async {
      final claim = await repo.claimSlot(seedId(1));
      clock = clock.add(const Duration(minutes: 11));
      expect(() => repo.confirmClaim(claim.claimId), lfgError(LfgStrings.claimExpired));
    });

    test('đã ở trong kèo thì không claim lại', () async {
      expect(() => repo.claimSlot(seedId(3)), lfgError(LfgStrings.alreadyJoined));
    });

    test('ví không đủ tiền thì báo lỗi, chỗ vẫn giữ để trả bằng VietQR', () async {
      await SharedPreferences.getInstance().then((p) => p.setInt(MockWalletRepository.keyBalance, 1000));
      final claim = await repo.claimSlot(seedId(4));
      await expectLater(() => repo.confirmClaim(claim.claimId), throwsA(isA<LfgException>()));
      await SharedPreferences.getInstance().then((p) => p.setInt(MockWalletRepository.keyBalance, 1000000));
      expect((await repo.confirmClaim(claim.claimId)).isMember('u-player-001'), isTrue);
    });
  });

  group('hạn chốt T−48h', () {
    test('thiếu người thì tự hủy và hoàn 100% cọc', () async {
      final claim = await repo.claimSlot(seedId(1));
      await repo.confirmClaim(claim.claimId);
      final afterPay = await wallet.getBalance();

      // Kèo 1 bắt đầu 19:00 sau 3 ngày => hạn chốt 19:00 sau 1 ngày.
      clock = clock.add(const Duration(days: 1));
      final match = await repo.getMatch(seedId(1));
      expect(match.status(clock), LfgStatus.cancelled);
      expect(match.cancelReason, LfgCancelReason.notEnoughPlayers);
      expect(await wallet.getBalance(), afterPay + claim.amount);
    });

    test('host hủy được tới giờ chơi; tiền sân host hoàn theo bậc Web (7 ngày 100% / 3 ngày 80% / 48 giờ 50%)', () async {
      // Kèo 9 bắt đầu 18:00 sau 4 ngày (18/10), có 3 người vào ngoài host.
      final match = await repo.getMatch(seedId(9));
      expect(match.hostCancelRefundPercent(clock), 80);
      expect(match.hostCancelRefundPercent(DateTime(2026, 10, 16, 18)), 50);
      expect(match.hostCancelRefundPercent(DateTime(2026, 10, 16, 18, 1)), 0);
      expect(match.canHostCancel(DateTime(2026, 10, 18, 17, 59)), isTrue);
      expect(match.canHostCancel(match.start), isFalse);
      expect(match.joinerCount, 3);
    });
  });

  group('rời kèo chưa đủ người', () {
    test('hoàn cọc theo bậc thời gian còn lại (Web), chỗ mở lại', () async {
      final claim = await repo.claimSlot(seedId(1));
      await repo.confirmClaim(claim.claimId);
      final balance = await wallet.getBalance();

      final refund = (claim.amount * (await repo.getMatch(seedId(1))).leaveRefundPercent(clock) / 100).round();
      expect(await repo.leaveMatch(seedId(1)), refund);
      expect(await wallet.getBalance(), balance + refund);
      final match = await repo.getMatch(seedId(1));
      expect(match.isMember('u-player-001'), isFalse);
      expect(match.isClaimable(clock), isTrue);
    });

    test('host rời thì chuyển host cho người vào sớm nhất; người cuối cùng rời thì kèo hủy', () async {
      final created = await _createMatch(repo, clock);
      await MockAuthRepository(latency: Duration.zero).login('owner@sportnexus.vn', 'Owner@123');
      final claim = await repo.claimSlot(created.id);
      await repo.confirmClaim(claim.claimId);

      await loginAs('player@sportnexus.vn');
      final balance = await wallet.getBalance();
      final refund = created.leaveRefund(clock);
      expect(await repo.leaveMatch(created.id), refund);
      expect(await wallet.getBalance(), balance + refund);
      var match = await repo.getMatch(created.id);
      expect(match.host.userId, 'u-owner-001');
      expect(match.status(clock), LfgStatus.open);

      await MockAuthRepository(latency: Duration.zero).login('owner@sportnexus.vn', 'Owner@123');
      await repo.leaveMatch(created.id);
      match = await repo.getMatch(created.id);
      expect(match.cancelReason, LfgCancelReason.everyoneLeft);
    });
  });

  group('kèo đã chốt (đủ người)', () {
    test('đủ người là chốt: hết nhận người; trước T−48h vẫn rời được (hoàn theo bậc), chỗ mở lại', () async {
      final full = await repo.simulatePlayerJoined(seedId(3));
      expect(full.status(clock), LfgStatus.confirmed);
      expect(full.isClaimable(clock), isFalse);
      expect(clock.isBefore(full.leaveDeadline), isTrue);

      expect(await repo.leaveMatch(seedId(3)), full.leaveRefund(clock));
      expect((await repo.getMatch(seedId(3))).isClaimable(clock), isTrue);
    });

    test('hạn tự rời kèo là 48 giờ trước giờ chơi (trùng hạn đủ người)', () async {
      final match = await repo.getMatch(seedId(3));
      expect(match.leaveDeadline, match.start.subtract(const Duration(hours: 48)));
      expect(match.leaveDeadline, match.fillDeadline);
    });
  });

  group('tạo kèo', () {
    test('trừ cọc host, kèo lên bảng tin', () async {
      final before = await wallet.getBalance();
      final match = await _createMatch(repo, clock);
      expect(match.host.userId, 'u-player-001');
      expect(await wallet.getBalance(), before - match.depositPerSlot);
      expect((await repo.getFeed(hcm)).map((i) => i.match.id), contains(match.id));
    });

    test('khung giờ dưới 48 giờ thì không tạo được', () async {
      expect(
        () => _createMatch(repo, clock, startIn: const Duration(hours: 30)),
        lfgError(LfgStrings.createWindow),
      );
    });

    test('Team vs Team: kèo mang loại sân của khung giờ, lọc được theo số người mỗi đội', () async {
      await SharedPreferences.getInstance().then((p) => p.setInt(MockWalletRepository.keyBalance, 2000000));
      final facility = MockFacilityData.facilities.firstWhere((f) => f.id == 'f-hcm-hoalu');
      final start = DateTime(clock.year, clock.month, clock.day, 18).add(const Duration(days: 3));
      final slot = TimeSlot(
        id: 'slot-football7',
        facilityId: facility.id,
        sport: Sport.football,
        courtType: CourtType.football7,
        start: start,
        end: start.add(const Duration(minutes: 90)),
        price: 1120000,
        courtName: 'Sân 2',
        isAvailable: true,
      );
      final match = await repo.createMatch(
        hold: SlotHold(holdId: 'h', slots: [slot], expiresAt: clock.add(const Duration(minutes: 10))),
        facility: facility,
        format: LfgFormat.teamVsTeam,
      );
      expect(match.courtType, CourtType.football7);
      expect(match.formatLabel, 'Team vs Team • 7 vs 7');
      expect(match.depositPerSlot, 560000);

      final seven = await repo.getFeed(const LfgFeedQuery(city: 'Hồ Chí Minh', courtType: CourtType.football7));
      expect(seven.map((i) => i.match.id), containsAll([seedId(4), match.id]));
      final five = await repo.getFeed(const LfgFeedQuery(city: 'Hồ Chí Minh', courtType: CourtType.football5));
      expect(five, isEmpty);
    });

    test('kèo cần duyệt: người xin vào chỉ gửi yêu cầu (chưa trừ Điểm), rút được yêu cầu', () async {
      final match = await _createMatch(repo, clock, requireApproval: true);
      expect(match.requireApproval, isTrue);

      // Người khác xin vào (ví giả lập dùng chung máy nên số dư không được đổi).
      await MockAuthRepository(latency: Duration.zero).login('owner@sportnexus.vn', 'Owner@123');
      final before = await wallet.getBalance();
      final claim = await repo.claimSlot(match.id);
      final sent = await repo.confirmClaim(claim.claimId);
      expect(sent.myStatus, LfgMyStatus.pendingApproval);
      expect(sent.members.length, 1);
      expect(await wallet.getBalance(), before);
      expect((await repo.getMyMatches()).map((m) => m.id), contains(match.id));
      await expectLater(repo.claimSlot(match.id), lfgError(LfgStrings.alreadyJoined));
      // Không phải chủ kèo thì không duyệt được.
      await expectLater(repo.approveRequest(match.id, 'u-guest-1'), lfgError(LfgStrings.hostOnly));

      expect(await repo.leaveMatch(match.id), 0);
      expect((await repo.getMatch(match.id)).myStatus, isNull);

      await loginAs('player@sportnexus.vn');
      final hostView = await repo.getMatch(match.id);
      expect(hostView.pendingMembers, isEmpty);
      expect(hostView.pastMembers.single.status, LfgMemberStatus.cancelled);
    });

    test('chủ kèo duyệt / từ chối người chờ, loại người đã vào (mở lại suất), sửa kèo', () async {
      final match = await _createMatch(repo, clock, requireApproval: true);
      await repo.simulatePlayerJoined(match.id);
      await repo.simulatePlayerJoined(match.id);
      var m = await repo.getMatch(match.id);
      expect(m.pendingMembers.map((p) => p.userId), ['u-guest-1', 'u-guest-2']);
      expect(m.members.length, 1);

      m = await repo.approveRequest(match.id, 'u-guest-1');
      expect(m.members.map((x) => x.userId), contains('u-guest-1'));
      m = await repo.rejectRequest(match.id, 'u-guest-2');
      expect(m.pendingMembers, isEmpty);
      expect(m.pastMembers.single.status, LfgMemberStatus.rejected);
      await expectLater(repo.rejectRequest(match.id, 'u-guest-2'), lfgError(LfgStrings.requestNotFound));

      final slotsBefore = m.slotsLeft;
      m = await repo.removeMember(match.id, 'u-guest-1');
      expect(m.isMember('u-guest-1'), isFalse);
      expect(m.slotsLeft, slotsBefore + 1);
      expect(m.pastMembers.map((p) => p.status), [LfgMemberStatus.rejected, LfgMemberStatus.removed]);

      m = await repo.updateMatch(
        match.id,
        const LfgMatchUpdate(slotsNeeded: 2, skillLevel: SkillLevel.beginner, note: ' Vui là chính ', requireApproval: false),
      );
      expect(m.totalSlots, 3);
      expect(m.skillLevel, SkillLevel.beginner);
      expect(m.note, 'Vui là chính');
      expect(m.requireApproval, isFalse);
      // Tắt duyệt: người sau vào thẳng kèo.
      m = await repo.simulatePlayerJoined(match.id);
      expect(m.members.length, 2);
      await expectLater(
        repo.updateMatch(match.id, const LfgMatchUpdate(slotsNeeded: 0)),
        lfgError(LfgStrings.slotsBelowJoined),
      );

      // Tới giờ chơi thì không quản lý kèo được nữa.
      clock = m.start;
      await expectLater(repo.removeMember(match.id, 'u-guest-3'), lfgError(LfgStrings.alreadyEnded));
    });

    test('hình thức phải hợp với môn', () async {
      expect(
        () => _createMatch(repo, clock, format: LfgFormat.teamVsTeam),
        lfgError(LfgStrings.invalidFormat),
      );
    });
  });
}

Future<LfgMatch> _createMatch(
  MockLfgRepository repo,
  DateTime now, {
  Duration startIn = const Duration(days: 3),
  LfgFormat format = LfgFormat.doubles,
  bool requireApproval = false,
}) {
  final facility = MockFacilityData.facilities.firstWhere((f) => f.id == 'f-hcm-thientrieu');
  final start = DateTime(now.year, now.month, now.day, now.hour).add(startIn);
  final slot = TimeSlot(
    id: 'slot-test',
    facilityId: facility.id,
    sport: Sport.badminton,
    start: start,
    end: start.add(const Duration(hours: 1)),
    price: 168000,
    courtName: 'Sân 4',
    isAvailable: true,
  );
  return repo.createMatch(
    hold: SlotHold(holdId: 'hold-test', slots: [slot], expiresAt: now.add(const Duration(minutes: 10))),
    facility: facility,
    format: format,
    requireApproval: requireApproval,
  );
}
