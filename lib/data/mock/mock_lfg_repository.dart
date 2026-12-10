import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/fair_play_rules.dart';
import '../../core/constants/lfg_rules.dart';
import '../../core/strings/lfg_strings.dart';
import '../../core/utils/geo_utils.dart';
import '../../models/booking.dart' show CancelReason, PlayerLookup;
import '../../models/court_type.dart';
import '../../models/facility.dart';
import '../../models/lfg_match.dart';
import '../../models/review.dart' show FairPlayEventType;
import '../../models/sport.dart';
import '../../models/time_slot.dart';
import '../../models/wallet_transaction.dart';
import '../repositories/lfg_repository.dart';
import '../repositories/review_repository.dart';
import '../repositories/wallet_repository.dart';
import '../../models/player_survey.dart' show SkillLevel;
import 'mock_auth_repository.dart';
import 'mock_facility_data.dart';
import 'mock_review_repository.dart';
import 'mock_wallet_repository.dart';

/// Bản giả lập [LfgRepository].
///
/// - Kèo mẫu sinh theo ngày hôm nay (bắt đầu sau 3–5 ngày) nên lúc nào mở app cũng có kèo để thử.
///   Kèo nào đã thay đổi (có người vào/rời/hủy) hoặc do người dùng tạo thì lưu lại.
/// - Việc BE chạy định kỳ (chốt kèo đủ người / hủy kèo thiếu người tại T−48h và hoàn Điểm)
///   được làm lúc đọc dữ liệu.
/// - Tiền cọc trừ/hoàn qua ví giả lập; giữ chỗ Flash Claim lưu trong bộ nhớ, hết hạn sau 10 phút.
class MockLfgRepository implements LfgRepository, SandboxLfgSimulator {
  /// Đổi tên key khi đổi cấu trúc dữ liệu (bỏ cờ locked / lý do HostCancelled) để bỏ dữ liệu cũ.
  static const String keyMatches = 'lfg_matches_v2';

  /// matchId -> {userId: số Điểm cọc đã trả qua ví} để biết cần hoàn bao nhiêu cho ai.
  static const String keyPayments = 'lfg_payments';

  final Duration latency;
  final DateTime Function() _now;
  final MockWalletRepository _wallet;
  final ReviewRepository _review;
  final List<_Claim> _claims = [];
  int _counter = 0;

  /// Ví riêng của từng người (demo nhiều tài khoản trên một máy / test). Bỏ trống: mọi người dùng chung [_wallet]
  /// của máy, khi đó tiền đền bù bùng kèo không cộng cho chủ kèo (chủ kèo là người khác, không có ví trên máy).
  final MockWalletRepository Function(String userId)? walletOf;

  MockLfgRepository({
    this.latency = const Duration(milliseconds: 400),
    DateTime Function()? now,
    MockWalletRepository? wallet,
    ReviewRepository? review,
    this.walletOf,
  })  : _now = now ?? DateTime.now,
        _wallet = wallet ?? MockWalletRepository(latency: Duration.zero),
        _review = review ?? MockReviewRepository(latency: Duration.zero);

  MockWalletRepository _walletFor(String userId) => walletOf?.call(userId) ?? _wallet;

  @override
  Future<List<LfgFeedItem>> getFeed(LfgFeedQuery query) async {
    await _delay();
    final now = _now();
    final me = await _currentUser();
    final items = (await _all(me?.id))
        .where((m) => m.isClaimable(now) || (me != null && m.isMember(me.id) && m.status(now) == LfgStatus.open))
        .where((m) => m.city == query.city)
        .where((m) => query.district == null || m.district == query.district)
        .where((m) => query.sport == null || m.sport == query.sport)
        .where((m) => query.format == null || m.format == query.format)
        .where((m) => query.courtType == null || m.courtType == query.courtType)
        .where((m) => query.skillLevel == null || m.skillLevel == null || m.skillLevel == query.skillLevel)
        .where((m) => query.maxPricePerPerson == null || m.depositPerSlot <= query.maxPricePerPerson!)
        .map((m) => LfgFeedItem(
              match: m,
              distanceKm: query.userLocation == null ? null : GeoUtils.distanceKm(query.userLocation!, m.location),
            ))
        .toList()
      ..sort((a, b) => a.match.start.compareTo(b.match.start));
    return items;
  }

  /// Gợi ý giả lập: kèo còn nhận người, không phải của mình; điểm giảm dần theo giờ chơi.
  @override
  Future<List<LfgRecommendation>> getRecommended({int limit = 20}) async {
    await _delay();
    final me = await _currentUser();
    if (me == null) return const [];
    final now = _now();
    final open = (await _all(me.id)).where((m) => m.isClaimable(now) && !m.isMember(me.id)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    return [
      for (var i = 0; i < open.length && i < limit; i++)
        LfgRecommendation(
          match: open[i],
          score: (90 - i * 7).clamp(10, 100),
          reasons: ['Đúng môn bạn chơi: ${open[i].sport.label}', if (i == 0) 'Chủ kèo có điểm Fair Play cao'],
        ),
    ];
  }

  @override
  Future<LfgMatch> getMatch(String matchId) async {
    await _delay();
    return _find(matchId, (await _currentUser())?.id);
  }

  @override
  Future<List<LfgMatch>> getMyMatches() async {
    await _delay();
    final me = await _requireUser();
    final now = _now();
    bool isPast(LfgMatch m) => const [LfgStatus.cancelled, LfgStatus.completed].contains(m.status(now));

    final mine = (await _all(me.id)).where((m) => m.isMember(me.id) || m.myStatus != null).toList();
    final upcoming = mine.where((m) => !isPast(m)).toList()..sort((a, b) => a.start.compareTo(b.start));
    final past = mine.where(isPast).toList()..sort((a, b) => b.start.compareTo(a.start));
    return [...upcoming, ...past];
  }

  @override
  Future<LfgClaim> claimSlot(String matchId) async {
    await _delay();
    final me = await _requireUser();
    await _ensureFairPlay();
    final now = _now();
    _purgeExpiredClaims();

    final existing = _claims.where((c) => c.matchId == matchId && c.userId == me.id).firstOrNull;
    final match = await _find(matchId, me.id);
    if (existing != null) {
      return LfgClaim(claimId: existing.id, match: match, amount: match.depositPerSlot, expiresAt: existing.expiresAt);
    }
    if (match.isMember(me.id) || match.myStatus != null) throw const LfgException(LfgStrings.alreadyJoined);
    if (match.status(now) != LfgStatus.open || !now.isBefore(match.fillDeadline)) {
      throw const LfgException(LfgStrings.closed);
    }
    if (match.slotsLeft <= 0) throw const LfgException(LfgStrings.full);

    final claim = _Claim('claim-${++_counter}', matchId, me.id, now.add(LfgRules.claimHold));
    _claims.add(claim);
    return LfgClaim(
      claimId: claim.id,
      match: match.copyWith(heldSlots: match.heldSlots + 1),
      amount: match.depositPerSlot,
      expiresAt: claim.expiresAt,
    );
  }

  @override
  Future<LfgMatch> confirmClaim(String claimId, {String? teamId, String? side}) async {
    await _delay();
    final me = await _requireUser();
    final now = _now();
    final claim = _claims.where((c) => c.id == claimId && c.userId == me.id).firstOrNull;
    if (claim == null || !claim.expiresAt.isAfter(now)) {
      _claims.removeWhere((c) => c.id == claimId);
      throw const LfgException(LfgStrings.claimExpired);
    }

    final match = await _find(claim.matchId, me.id);
    if (match.isMember(me.id)) throw const LfgException(LfgStrings.alreadyJoined);
    if (match.status(now) != LfgStatus.open || !now.isBefore(match.fillDeadline)) {
      throw const LfgException(LfgStrings.closed);
    }

    // Kèo cần duyệt: chỉ gửi yêu cầu, chưa trừ Điểm (trừ khi chủ kèo duyệt).
    if (match.requireApproval) {
      _claims.remove(claim);
      final updated = match.copyWith(
        pendingMembers: [
          ...match.pendingMembers,
          LfgMember(
            userId: me.id,
            name: me.name,
            fairPlayScore: await _myFairPlay(),
            joinedAt: now,
            status: LfgMemberStatus.pending,
            side: side,
          ),
        ],
      );
      await _saveMatch(updated);
      return _withHeldSlots(updated, me.id);
    }

    final amount = match.depositPerSlot;
    await _pay(me.id, amount, TransactionType.flashClaim, 'Cọc Flash Claim ${match.sport.label} • ${match.facilityName}', match.id);
    _claims.remove(claim);

    final updated = match.copyWith(
      members: [
        ...match.members,
        LfgMember(userId: me.id, name: me.name, fairPlayScore: await _myFairPlay(), joinedAt: now, side: side),
      ],
      heldSlots: 0,
    );
    await _saveMatch(updated);
    await _recordPayment(match.id, me.id, amount);
    return _withHeldSlots(updated, me.id);
  }

  @override
  Future<void> releaseClaim(String claimId) async {
    _claims.removeWhere((c) => c.id == claimId);
  }

  @override
  Future<LfgMatch> createMatch({
    required SlotHold hold,
    required Facility facility,
    required LfgFormat format,
    String note = '',
    SkillLevel? skillLevel,
    String? hostTeamId,
    int? sideSize,
    bool requireApproval = false,
    List<PlayerLookup> friends = const [],
  }) async {
    await _delay();
    final me = await _requireUser();
    await _ensureFairPlay();
    final now = _now();

    if (hold.slots.length != 1) throw const LfgException(LfgStrings.singleSlotOnly);
    if (!hold.expiresAt.isAfter(now)) throw const LfgException(LfgStrings.claimExpired);
    final slot = hold.slots.single;
    if (!LfgRules.canCreateFor(slot.start, now)) throw const LfgException(LfgStrings.createWindow);
    if (!LfgFormat.forSport(slot.sport).contains(format)) throw const LfgException(LfgStrings.invalidFormat);
    if (friends.length > LfgRules.maxCompanions(format.totalSlots)) {
      throw LfgException(LfgStrings.companionLimit(LfgRules.maxCompanions(format.totalSlots)));
    }
    if (friends.any((f) => f.id == me.id)) throw const LfgException(LfgStrings.companionIsSelf);

    // Chủ kèo trả hộ người đi cùng (PAYER): cọc phần mình + phần của họ.
    final deposit = LfgRules.depositPerSlot(slot.price, format.totalSlots) * (1 + friends.length);
    final id = 'lfg-u-${now.millisecondsSinceEpoch}-${++_counter}';
    await _pay(me.id, deposit, TransactionType.lfgDeposit, 'Cọc tạo kèo ${slot.sport.label} • ${facility.name}', id);

    final match = LfgMatch(
      id: id,
      facilityId: facility.id,
      facilityName: facility.name,
      city: facility.city,
      district: facility.district,
      location: facility.location,
      sport: slot.sport,
      format: format,
      courtType: slot.courtType,
      courtName: slot.courtName,
      start: slot.start,
      end: slot.end,
      courtPrice: slot.price,
      members: [
        LfgMember(userId: me.id, name: me.name, fairPlayScore: await _myFairPlay(), joinedAt: now, isHost: true),
        for (final f in friends) LfgMember(userId: f.id, name: f.fullName, fairPlayScore: 100, joinedAt: now),
      ],
      createdAt: now,
      note: note.trim(),
      skillLevel: skillLevel,
      requireApproval: requireApproval,
    );
    await _saveMatch(match);
    await _recordPayment(id, me.id, deposit);
    return match;
  }

  // ---- Chủ kèo quản lý người / sửa kèo ----

  /// Duyệt: giữ Điểm của người xin vào. Chỉ trừ được khi có ví riêng từng người ([walletOf]); demo một máy thì
  /// người xin vào là người giả lập (không có ví) nên bỏ qua bước trừ, giống "giả lập có người vào kèo".
  @override
  Future<LfgMatch> approveRequest(String matchId, String userId) async {
    final (me, match) = await _managedMatch(matchId);
    final request = match.pendingMembers.where((p) => p.userId == userId).firstOrNull;
    if (request == null) throw const LfgException(LfgStrings.requestNotFound);
    if (match.slotsLeft <= 0) throw const LfgException(LfgStrings.full);
    if (walletOf != null) {
      await _pay(
        userId,
        match.depositPerSlot,
        TransactionType.flashClaim,
        'Cọc Flash Claim ${match.sport.label} • ${match.facilityName}',
        match.id,
      );
      await _recordPayment(match.id, userId, match.depositPerSlot);
    }
    final updated = match.copyWith(
      members: [...match.members, request.withStatus(LfgMemberStatus.accepted)],
      pendingMembers: match.pendingMembers.where((p) => p.userId != userId).toList(),
    );
    await _saveMatch(updated);
    return _withHeldSlots(updated, me);
  }

  @override
  Future<LfgMatch> rejectRequest(String matchId, String userId) async {
    final (me, match) = await _managedMatch(matchId);
    final request = match.pendingMembers.where((p) => p.userId == userId).firstOrNull;
    if (request == null) throw const LfgException(LfgStrings.requestNotFound);
    final updated = match.copyWith(
      pendingMembers: match.pendingMembers.where((p) => p.userId != userId).toList(),
      pastMembers: [...match.pastMembers, request.withStatus(LfgMemberStatus.rejected)],
    );
    await _saveMatch(updated);
    return _withHeldSlots(updated, me);
  }

  /// Loại người đã vào: hoàn 100% số họ đã trả, chỗ mở lại.
  @override
  Future<LfgMatch> removeMember(String matchId, String userId) async {
    final (me, match) = await _managedMatch(matchId);
    final member = match.members.where((m) => m.userId == userId && !m.isHost).firstOrNull;
    if (member == null) throw const LfgException(LfgStrings.notMember);
    final payments = await _payments();
    final paid = payments[matchId]?.remove(userId);
    await _savePayments(payments);
    if (paid != null && paid > 0) {
      await _walletFor(userId).creditRefund(
        amount: paid,
        description: 'Hoàn 100% cọc • bị chủ kèo loại khỏi kèo ${match.sport.label} • ${match.facilityName}',
        reference: matchId,
      );
    }
    final updated = match.copyWith(
      members: match.members.where((m) => m.userId != userId).toList(),
      pastMembers: [...match.pastMembers, member.withStatus(LfgMemberStatus.removed)],
    );
    await _saveMatch(updated);
    return _withHeldSlots(updated, me);
  }

  @override
  Future<LfgMatch> updateMatch(String matchId, LfgMatchUpdate update) async {
    final (me, match) = await _managedMatch(matchId);
    final needed = update.slotsNeeded;
    if (needed != null && (needed < 1 || needed < match.joinerCount)) {
      throw const LfgException(LfgStrings.slotsBelowJoined);
    }
    final updated = match.copyWith(
      totalSlotsOverride: needed == null ? match.totalSlotsOverride : needed + 1,
      skillLevel: update.skillLevel,
      note: update.note.trim(),
      requireApproval: update.requireApproval,
    );
    await _saveMatch(updated);
    return _withHeldSlots(updated, me);
  }

  /// Kèo của chính người dùng, còn quản lý được (chưa hủy, chưa tới giờ chơi).
  Future<(String, LfgMatch)> _managedMatch(String matchId) async {
    await _delay();
    final me = await _requireUser();
    final match = await _find(matchId, me.id);
    if (!match.isHostedBy(me.id)) throw const LfgException(LfgStrings.hostOnly);
    if (!match.canManage(_now())) throw const LfgException(LfgStrings.alreadyEnded);
    return (me.id, match);
  }

  // ---- Khác biệt với BE thật ----

  @override
  bool get supportsAreaFilter => true;

  /// Bản giả lập chưa có kèo Đội vs Đội.
  @override
  bool get supportsTeamMatch => false;

  @override
  bool get hostCanLeave => true;

  @override
  int get maxSlotsPerMatch => 1;

  @override
  bool get supportsExtraFilters => true;

  /// Host chỉ cọc phần của mình.
  @override
  bool get hostPaysCourt => false;

  @override
  int createCost(int courtPrice, LfgFormat format) => LfgRules.depositPerSlot(courtPrice, format.totalSlots);

  /// Bản giả lập: host rời kèo thay cho hủy kèo; không có lời mời.
  @override
  Future<LfgMatch> cancelMatch(String matchId) async => throw const LfgException(LfgStrings.notFound);

  @override
  Future<LfgMatch> acceptInvitation(String matchId) async => throw const LfgException(LfgStrings.notFound);

  @override
  Future<void> declineInvitation(String matchId) async => throw const LfgException(LfgStrings.notFound);

  @override
  Future<String> getTicketCode(LfgMatch match, String userId) async => match.ticketCode(userId);

  /// Giống BE: người tham gia vẫn rời được tới giờ chơi, nhưng từ T−48h là bùng kèo (không hoàn, đền bù cho host).
  @override
  bool get lateLeaveAllowed => true;

  /// Bản giả lập không hỏi lý do.
  @override
  Future<List<CancelReason>> getLeaveReasons() async => const [];

  @override
  Future<int> leaveMatch(String matchId, {String? reason}) async {
    await _delay();
    final me = await _requireUser();
    final match = await _find(matchId, me.id);
    // Rút yêu cầu đang chờ duyệt: chưa trả gì nên không hoàn.
    final request = match.pendingMembers.where((p) => p.userId == me.id).firstOrNull;
    if (request != null) {
      await _saveMatch(
        match.copyWith(
          pendingMembers: match.pendingMembers.where((p) => p.userId != me.id).toList(),
          pastMembers: [...match.pastMembers, request.withStatus(LfgMemberStatus.cancelled)],
        ),
      );
      return 0;
    }
    if (!match.isMember(me.id)) throw const LfgException(LfgStrings.notMember);
    _ensureNotEnded(match);
    // Luật Web (08/12): rời được tới trước giờ chơi; dưới 48 giờ là bùng kèo (không hoàn, cọc cho host, −10 Fair Play);
    // trước đó hoàn theo bậc 7 ngày 100% / 3 ngày 80% / 48 giờ 50%, phần còn lại chuyển cho host.
    if (!match.canLeave(_now())) throw const LfgException(LfgStrings.leaveTooLate);
    if (match.isLateLeave(_now())) {
      if (match.isHostedBy(me.id)) throw const LfgException(LfgStrings.hostLateLeave);
      return _forfeit(match, me.id);
    }

    final payments = await _payments();
    final paid = payments[matchId]?.remove(me.id) ?? match.depositPerSlot;
    await _savePayments(payments);
    final rest = match.members.where((m) => m.userId != me.id).toList();
    // Người cuối cùng rời (kèo bị hủy): hoàn đủ.
    final percent = rest.isEmpty ? 100 : match.leaveRefundPercent(_now());
    final refund = (paid * percent / 100).round();
    await _walletFor(me.id).creditRefund(
      amount: refund,
      description: 'Hoàn $percent% cọc • rời kèo ${match.sport.label} • ${match.facilityName}',
      reference: matchId,
    );
    final host = match.members.where((m) => m.isHost && m.userId != me.id).firstOrNull;
    if (paid > refund && host != null && walletOf != null) {
      await walletOf!(host.userId).credit(
        type: TransactionType.lfgForfeitIn,
        amount: paid - refund,
        description: 'Nhận phần cọc không hoàn • người chơi rời kèo ${match.sport.label} • ${match.facilityName}',
        reference: matchId,
      );
    }

    if (rest.isEmpty) {
      // Người cuối cùng rời: kèo bị hủy (giữ danh sách để còn hiện trong "Kèo của tôi").
      await _saveMatch(match.copyWith(cancelReason: LfgCancelReason.everyoneLeft));
    } else if (match.isHostedBy(me.id)) {
      // Chuyển quyền host cho người vào sớm nhất.
      rest.sort((a, b) => a.joinedAt.compareTo(b.joinedAt));
      final members = [
        for (var i = 0; i < rest.length; i++)
          LfgMember(
            userId: rest[i].userId,
            name: rest[i].name,
            fairPlayScore: rest[i].fairPlayScore,
            joinedAt: rest[i].joinedAt,
            isHost: i == 0,
          ),
      ];
      await _saveMatch(match.copyWith(members: members));
    } else {
      await _saveMatch(match.copyWith(members: rest));
    }
    return refund;
  }

  @override
  Future<LfgMatch> simulatePlayerJoined(String matchId) async {
    final me = await _currentUser();
    final match = await _find(matchId, me?.id);
    if (match.status(_now()) != LfgStatus.open || match.isFull) throw const LfgException(LfgStrings.full);

    final taken = {...match.members, ...match.pendingMembers, ...match.pastMembers}.map((m) => m.userId).toSet();
    final guest = _guestPool.where((g) => !taken.contains(g.id)).firstOrNull;
    if (guest == null) throw const LfgException(LfgStrings.full);
    final player = LfgMember(
      userId: guest.id,
      name: match.format.isTeam ? guest.team : guest.name,
      fairPlayScore: guest.fairPlay,
      joinedAt: _now(),
    );
    // Kèo cần duyệt: người giả lập gửi yêu cầu để chủ kèo thử duyệt / từ chối.
    final updated = match.requireApproval
        ? match.copyWith(pendingMembers: [...match.pendingMembers, player.withStatus(LfgMemberStatus.pending)])
        : match.copyWith(members: [...match.members, player]);
    await _saveMatch(updated);
    return _withHeldSlots(updated, me?.id);
  }

  /// Bùng kèo (BE LfgEscrowHelper.ForfeitToHostAsync): không hoàn, cọc của người rời chuyển thẳng cho host
  /// (2 giao dịch: bên người rời đã trừ lúc vào kèo, bên host "nhận tiền đền bù"), người rời −10 Fair Play.
  /// Chỗ không mở lại (giữ nguyên số chỗ, chỉ bỏ người rời khỏi danh sách). Trả về 0 (không hoàn).
  Future<int> _forfeit(LfgMatch match, String userId) async {
    final payments = await _payments();
    final paid = payments[match.id]?.remove(userId) ?? match.depositPerSlot;
    await _savePayments(payments);

    final host = match.members.where((m) => m.isHost).firstOrNull;
    if (host != null && walletOf != null && paid > 0) {
      await walletOf!(host.userId).credit(
        type: TransactionType.lfgForfeitIn,
        amount: paid,
        description: 'Nhận tiền đền bù • người chơi rời kèo ${match.sport.label} • ${match.facilityName} sát giờ',
        reference: match.id,
      );
    }
    final review = _review;
    if (review is MockReviewRepository) {
      await review.addFairPlayEvent(
        userId,
        type: FairPlayEventType.cancellation,
        delta: -LfgRules.lateLeaveFairPlay,
        reason: LfgStrings.lateLeaveFairPlayReason(match.sport.label, match.facilityName),
      );
    }
    // Kèo đã chốt (đủ người lúc T−48h): giữ trạng thái chốt, chỗ của người bùng không mở lại.
    await _saveMatch(match.copyWith(
      members: match.members.where((m) => m.userId != userId).toList(),
      slotsLeftOverride: 0,
    ));
    return 0;
  }

  // ---------------- Nội bộ ----------------

  Future<void> _delay() => latency == Duration.zero ? Future.value() : Future.delayed(latency);

  Future<({String id, String name})?> _currentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(MockAuthRepository.keyCurrentUser);
    if (raw == null) return null;
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (id: json['id'] as String, name: json['fullName'] as String);
  }

  Future<({String id, String name})> _requireUser() async =>
      await _currentUser() ?? (throw const LfgException(LfgStrings.loginRequired));

  Future<int> _myFairPlay() async => (await _review.getFairPlay()).score;

  Future<void> _ensureFairPlay() async {
    if (!FairPlayRules.canJoinLfg(await _myFairPlay())) throw const LfgException(LfgStrings.blocked);
  }

  void _ensureNotEnded(LfgMatch match) {
    final status = match.status(_now());
    if (status == LfgStatus.cancelled || status == LfgStatus.completed) {
      throw const LfgException(LfgStrings.alreadyEnded);
    }
  }

  Future<void> _pay(String userId, int amount, TransactionType type, String description, String reference) async {
    try {
      await _walletFor(userId).pay(amount: amount, type: type, description: description, reference: reference);
    } on WalletException catch (e) {
      throw LfgException(e.message);
    }
  }

  void _purgeExpiredClaims() {
    final now = _now();
    _claims.removeWhere((c) => !c.expiresAt.isAfter(now));
  }

  /// Kèm số chỗ người khác đang giữ và trạng thái chờ duyệt của người dùng hiện tại.
  /// Danh sách chờ duyệt / đã rời vẫn giữ nguyên (dữ liệu được lưu lại từ đây); màn hình chỉ hiện cho chủ kèo.
  LfgMatch _withHeldSlots(LfgMatch match, String? myId) {
    final held = _claims.where((c) => c.matchId == match.id && c.userId != myId).length;
    final waiting = myId != null && match.pendingMembers.any((p) => p.userId == myId);
    return match.copyWith(heldSlots: held, myStatus: waiting ? LfgMyStatus.pendingApproval : null);
  }

  Future<LfgMatch> _find(String matchId, String? myId) async {
    final match = (await _all(myId)).where((m) => m.id == matchId).firstOrNull;
    return match ?? (throw const LfgException(LfgStrings.notFound));
  }

  /// Kèo mẫu + kèo đã lưu, đã chạy bước chốt/hủy T−48h, kèm số chỗ người khác đang giữ.
  Future<List<LfgMatch>> _all(String? myId) async {
    _purgeExpiredClaims();
    final stored = await _storedMatches();
    final merged = {for (final m in _seedMatches()) m.id: m, ...stored};

    final settled = <LfgMatch>[];
    for (final match in merged.values) {
      final result = await _settle(match);
      if (!identical(result, match) && stored.containsKey(match.id)) await _saveMatch(result);
      settled.add(_withHeldSlots(result, myId));
    }
    return settled;
  }

  /// Việc BE làm tại T−48h: đủ người thì chốt, thiếu người thì hủy và hoàn 100% cho tất cả.
  Future<LfgMatch> _settle(LfgMatch match) async {
    if (match.cancelReason != null) return match;
    if (match.isFull || _now().isBefore(match.fillDeadline)) return match;

    final payments = await _payments();
    final paid = payments.remove(match.id) ?? {};
    for (final MapEntry(key: userId, value: amount) in paid.entries) {
      await _walletFor(userId).creditRefund(
        amount: amount,
        description: 'Hoàn 100% cọc • kèo ${match.sport.label} • ${match.facilityName} không đủ người',
        reference: match.id,
      );
    }
    if (paid.isNotEmpty) await _savePayments(payments);
    return match.copyWith(cancelReason: LfgCancelReason.notEnoughPlayers);
  }

  Future<Map<String, LfgMatch>> _storedMatches() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyMatches);
    if (raw == null) return {};
    return (jsonDecode(raw) as Map<String, dynamic>)
        .map((id, json) => MapEntry(id, LfgMatch.fromJson(json as Map<String, dynamic>)));
  }

  Future<void> _saveMatch(LfgMatch match) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = await _storedMatches();
    stored[match.id] = match.copyWith(heldSlots: 0);
    await prefs.setString(keyMatches, jsonEncode(stored.map((id, m) => MapEntry(id, m.toJson()))));
  }

  Future<Map<String, Map<String, int>>> _payments() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyPayments);
    if (raw == null) return {};
    return (jsonDecode(raw) as Map<String, dynamic>)
        .map((matchId, byUser) => MapEntry(matchId, Map<String, int>.from(byUser as Map)));
  }

  Future<void> _savePayments(Map<String, Map<String, int>> payments) async {
    final prefs = await SharedPreferences.getInstance();
    payments.removeWhere((_, byUser) => byUser.isEmpty);
    await prefs.setString(keyPayments, jsonEncode(payments));
  }

  Future<void> _recordPayment(String matchId, String userId, int amount) async {
    final payments = await _payments();
    payments.putIfAbsent(matchId, () => {})[userId] = amount;
    await _savePayments(payments);
  }

  // ---------------- Dữ liệu mẫu ----------------

  static const _guestPool = [
    (id: 'u-guest-1', name: 'Phương Linh', team: 'Đội Phương Linh', fairPlay: 97),
    (id: 'u-guest-2', name: 'Tuấn Kiệt', team: 'Kiệt FC', fairPlay: 89),
    (id: 'u-guest-3', name: 'Bảo Ngọc', team: 'Ngọc Team', fairPlay: 100),
    (id: 'u-guest-4', name: 'Gia Huy', team: 'Huy United', fairPlay: 83),
  ];

  /// Kèo mẫu của ngày hôm nay; id gắn theo ngày nên mỗi ngày có một bộ mới.
  List<LfgMatch> _seedMatches() {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    final dayKey = '${today.year}${today.month.toString().padLeft(2, '0')}${today.day.toString().padLeft(2, '0')}';
    final createdAt = today.subtract(const Duration(hours: 3));
    final facilities = {for (final f in MockFacilityData.facilities) f.id: f};

    LfgMember member(String id, String name, int fp, {bool host = false}) =>
        LfgMember(userId: id, name: name, fairPlayScore: fp, joinedAt: createdAt, isHost: host);

    LfgMatch seed(int n, String facilityId, Sport sport, LfgFormat format, int dayOffset, int hour,
        List<LfgMember> members, {String note = '', CourtType courtType = CourtType.standard}) {
      final f = facilities[facilityId]!;
      final start = today.add(Duration(days: dayOffset, hours: hour));
      final base = f.offeringFor(sport, courtType: courtType)!.priceFrom;
      return LfgMatch(
        id: 'lfg-$dayKey-$n',
        facilityId: f.id,
        facilityName: f.name,
        city: f.city,
        district: f.district,
        location: f.location,
        sport: sport,
        format: format,
        courtType: courtType,
        courtName: 'Sân ${n % f.offeringFor(sport, courtType: courtType)!.courtCount + 1}',
        start: start,
        end: start.add(Duration(minutes: sport == Sport.football ? 90 : 60)),
        // Giờ cao điểm (từ 17:00) giá x1.4, giống bản giả lập khung giờ.
        courtPrice: hour >= 17 ? ((base * 1.4) / 10000).round() * 10000 : base,
        members: members,
        createdAt: createdAt,
        note: note,
      );
    }

    return [
      seed(1, 'f-hcm-thientrieu', Sport.badminton, LfgFormat.doubles, 3, 19, [
        member('u-minhtuan', 'Minh Tuấn', 95, host: true),
        member('u-hoangnam', 'Hoàng Nam', 100),
      ], note: 'Trình độ trung bình, đánh vui là chính.'),
      seed(2, 'f-hcm-eco-q7', Sport.pickleball, LfgFormat.singles, 3, 18, [
        member('u-quocbao', 'Quốc Bảo', 88, host: true),
      ]),
      seed(3, 'f-hcm-govap', Sport.badminton, LfgFormat.doubles, 3, 20, [
        member('u-ductri', 'Đức Trí', 72, host: true),
        member('u-player-001', 'Khoa Cao', 93),
        member('u-lananh', 'Lan Anh', 85),
      ]),
      seed(4, 'f-hcm-hoalu', Sport.football, LfgFormat.teamVsTeam, 4, 19, [
        member('u-fcsaigon', 'FC Sài Gòn', 98, host: true),
      ], note: 'Cần 1 đội giao lưu. Mặc áo tối màu.', courtType: CourtType.football7),
      seed(5, 'f-hcm-chuvanan', Sport.basketball, LfgFormat.teamVsTeam, 4, 17, [
        member('u-ballers', 'Ballers Bình Thạnh', 90, host: true),
      ], courtType: CourtType.basketballFull),
      seed(6, 'f-hcm-kyhoa', Sport.tennis, LfgFormat.singles, 5, 6, [
        member('u-thutrang', 'Thu Trang', 100, host: true),
      ], note: 'Đánh đơn tập luyện, trình độ khá.'),
      seed(7, 'f-hcm-thaodien', Sport.pickleball, LfgFormat.doubles, 5, 8, [
        member('u-lananh', 'Lan Anh', 85, host: true),
      ]),
      seed(8, 'f-hn-caugiay', Sport.badminton, LfgFormat.doubles, 4, 19, [
        member('u-ngocha', 'Ngọc Hà', 94, host: true),
        member('u-vietanh', 'Việt Anh', 90),
      ]),
      // Kèo đã chốt (đủ người) có Khoa Cao.
      seed(9, 'f-hcm-thaodien', Sport.pickleball, LfgFormat.doubles, 4, 18, [
        member('u-hoangnam', 'Hoàng Nam', 100, host: true),
        member('u-player-001', 'Khoa Cao', 93),
        member('u-lananh', 'Lan Anh', 85),
        member('u-quocbao', 'Quốc Bảo', 88),
      ]),
      // Kèo đã chốt, sáng mai (trong 24h tới).
      seed(10, 'f-hcm-kyhoa', Sport.tennis, LfgFormat.singles, 1, 7, [
        member('u-thutrang', 'Thu Trang', 100, host: true),
        member('u-player-001', 'Khoa Cao', 93),
      ]),
    ];
  }
}

class _Claim {
  final String id;
  final String matchId;
  final String userId;
  final DateTime expiresAt;

  _Claim(this.id, this.matchId, this.userId, this.expiresAt);
}
