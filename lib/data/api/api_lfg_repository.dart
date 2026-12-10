import '../../core/constants/lfg_rules.dart';
import '../../core/strings/lfg_strings.dart';
import '../../models/booking.dart' show CancelReason, PlayerLookup;
import '../../models/facility.dart';
import '../../models/geo_point.dart';
import '../../models/lfg_match.dart';
import '../../models/player_survey.dart' show SkillLevel;
import '../../models/sport.dart';
import '../../models/time_slot.dart';
import '../repositories/lfg_repository.dart';
import '../session_store.dart';
import 'api_client.dart';
import 'api_facility_repository.dart';

/// [LfgRepository] gọi Backend thật.
///
/// - Host tạo kèo = đặt cả sân (trả 100% giá sân, BE tạo luôn đơn đặt sân); người vào kèo trả `pricePerPerson`,
///   tiền tạm giữ rồi chuyển cho host khi check-in / sau giờ chơi.
/// - `totalSlots` / `remainingSlots` của BE KHÔNG tính host → app cộng thêm 1 chỗ của host.
/// - Kèo tạo trên app ghép lẻ (không chia phe) hoặc Đội vs Đội. Kèo cần duyệt (`requireApproval`): người nhận suất
///   ở PENDING, chưa bị giữ Điểm; chủ kèo duyệt (giữ Điểm, vào kèo) / từ chối; chủ kèo loại được người đã vào
///   (hoàn 100%, mở lại 1 suất). Chủ kèo sửa được số người cần tìm, trình độ, mô tả, chế độ duyệt (PUT /lfgs/{id}).
/// - Rời / hủy kèo theo Web (chốt 04/12/2026): rời kèo phải có lý do; hoàn cọc theo bậc 7 ngày 100% / 3 ngày 80% /
///   48 giờ 50% (phần còn lại chuyển cho host); dưới 48 giờ không hoàn và −10 Fair Play; rời được tới trước giờ chơi
///   (08/12/2026, bỏ chặn 2 giờ cuối; đã check-in thì BE chặn).
///   Host không rời, chỉ hủy kèo: người tham gia hoàn 100% + mã giảm 5%, host hoàn tiền sân theo bậc, −10 Fair Play.
/// - BE đã bỏ vote hủy kèo (/cancel-requests) từ 20/11/2026.
/// - BE chưa có: giữ chỗ khi Flash Claim (app đếm 10 phút trên máy, vào kèo + trừ Điểm ở bước xác nhận),
///   chuyển quyền host, lọc tỉnh/quận cho bảng tin kèo.
class ApiLfgRepository implements LfgRepository {
  static const String feedPath = '/api/v1/lfgs';
  static const String myCardsPath = '/api/v1/lfgs/my-cards';
  static const String joinedPath = '/api/v1/lfgs/joined';
  static String cardPath(String id) => '/api/v1/lfgs/$id';
  static String claimPath(String id) => '/api/v1/lfgs/$id/claim';
  static String leavePath(String id) => '/api/v1/lfgs/$id/leave';
  static String cancelPath(String id) => '/api/v1/lfgs/$id/cancel';
  static String acceptPath(String id) => '/api/v1/lfgs/$id/invitation/accept';
  static String declinePath(String id) => '/api/v1/lfgs/$id/invitation/decline';
  static String ticketPath(String id) => '/api/v1/lfgs/$id/qr-ticket';
  static const String leaveReasonsPath = '/api/v1/lfgs/cancel-reasons';
  static const String recommendedPath = '/api/v1/lfgs/recommended';
  static String participantPath(String id, String userId) => '/api/v1/lfgs/$id/participants/$userId';
  static String approvePath(String id, String userId) => '${participantPath(id, userId)}/approve';
  static String rejectPath(String id, String userId) => '${participantPath(id, userId)}/reject';

  /// Lý do cuối trong danh sách của BE: chọn thì người dùng tự nhập lý do.
  static const String otherReasonLabel = 'lý do khác';
  static String bookingTicketPath(String bookingId) => '/api/v1/bookings/$bookingId/qr-ticket';

  /// Trạng thái của mình trong kèo được giữ lại ở "Kèo của tôi" (rời / bị loại / từ chối thì bỏ).
  /// CANCELLED chỉ giữ khi chính kèo bị hủy (còn lại là mình tự rút yêu cầu).
  static const Set<String> keptJoinedStatuses = {'ACCEPTED', 'PENDING', 'INVITED'};

  static bool _keepJoined(Map<String, dynamic> j) {
    final mine = (j['myStatus'] as String? ?? '').toUpperCase();
    return keptJoinedStatuses.contains(mine) ||
        (mine == 'CANCELLED' && (j['status'] as String? ?? '').toUpperCase() == 'CANCELLED');
  }

  final ApiClient _api;
  final ApiFacilityRepository _facility;

  /// Chỗ đang giữ trên máy: claimId → matchId.
  final Map<String, String> _claims = {};
  int _claimCounter = 0;

  ApiLfgRepository({required this._api, required this._facility});

  @override
  bool get supportsAreaFilter => false;

  @override
  bool get supportsTeamMatch => true;

  @override
  bool get hostCanLeave => false;

  @override
  bool get lateLeaveAllowed => true;

  @override
  bool get hostPaysCourt => true;

  @override
  int createCost(int courtPrice, LfgFormat format) => courtPrice;

  /// BE: POST /lfgs numberOfSlots 1–6 (gộp các ca liên tiếp cùng sân con).
  @override
  int get maxSlotsPerMatch => 6;

  @override
  bool get supportsExtraFilters => true;

  // ---------------- Gợi ý ----------------

  /// GET /lfgs/recommended?limit → [{card, score, reasons[]}]; card cùng dạng phần tử bảng tin.
  @override
  Future<List<LfgRecommendation>> getRecommended({int limit = 20}) async {
    final data = await _call(() => _api.get(recommendedPath, query: {'limit': limit.clamp(1, 50)}));
    final myId = await _myId();
    final result = <LfgRecommendation>[];
    for (final item in _items(data)) {
      final card = item['card'];
      if (card is! Map) continue;
      final json = Map<String, dynamic>.from(card);
      final match = matchFromApi(json, myId: myId);
      if (match == null) continue;
      result.add(
        LfgRecommendation(
          match: match,
          score: (item['score'] as num?)?.round() ?? 0,
          reasons: (item['reasons'] as List? ?? const []).map((e) => e.toString()).where((s) => s.isNotEmpty).toList(),
          distanceKm: (json['distanceKm'] as num?)?.toDouble(),
        ),
      );
    }
    return result;
  }

  // ---------------- Bảng tin & chi tiết ----------------

  /// BE chỉ trả kèo còn nhận người, chưa tới giờ chơi; sớm nhất trước.
  @override
  Future<List<LfgFeedItem>> getFeed(LfgFeedQuery query) async {
    final location = query.userLocation;
    final params = <String, dynamic>{
      'page': 1,
      'pageSize': 50,
      'sortBy': 'soonest',
      if (location != null) 'lat': location.latitude,
      if (location != null) 'lng': location.longitude,
    };
    final sport = query.sport;
    if (sport != null) {
      final categoryId = await _facility.categoryIdOf(sport);
      if (categoryId == null) return [];
      params['categoryId'] = categoryId;
    }
    if (query.skillLevel != null) params['skillLevelTag'] = query.skillLevel!.apiValue;
    if (query.maxPricePerPerson != null) params['maxPricePerPerson'] = query.maxPricePerPerson;
    // Như Web: lọc thể thức Đơn / Đôi gửi số người mỗi phe (SideSize).
    final format = query.format;
    if (format != null && format != LfgFormat.teamVsTeam) params['SideSize'] = format.totalSlots ~/ 2;
    final data = await _call(() => _api.get(feedPath, query: params));
    final myId = await _myId();
    return _items(data)
        .map((json) => (json: json, match: matchFromApi(json, myId: myId)))
        .where((e) => e.match != null && (query.format == null || e.match!.format == query.format))
        .map((e) => LfgFeedItem(match: e.match!, distanceKm: (e.json['distanceKm'] as num?)?.toDouble()))
        .toList();
  }

  @override
  Future<LfgMatch> getMatch(String matchId) async {
    final myId = await _myId();
    final match = matchFromApi(await _call(() => _api.get(cardPath(matchId))) as Map<String, dynamic>, myId: myId);
    if (match == null) throw const LfgException(LfgStrings.notFound);
    return match;
  }

  /// Kèo mình tạo (my-cards) + kèo mình tham gia / được mời / đang chờ duyệt (joined); sắp diễn ra trước.
  @override
  Future<List<LfgMatch>> getMyMatches() async {
    final myId = await _myId();
    final hosted = _items(await _call(() => _api.get(myCardsPath)));
    final joined = _items(await _call(() => _api.get(joinedPath))).where(_keepJoined);
    final all = [...hosted, ...joined].map((j) => matchFromApi(j, myId: myId)).whereType<LfgMatch>().toList();
    final now = DateTime.now();
    bool upcoming(LfgMatch m) => m.end.isAfter(now) && m.cancelReason == null;
    return [
      ...all.where(upcoming).toList()..sort((a, b) => a.start.compareTo(b.start)),
      ...all.where((m) => !upcoming(m)).toList()..sort((a, b) => b.start.compareTo(a.start)),
    ];
  }

  // ---------------- Vào kèo ----------------

  /// BE chưa có giữ chỗ: kiểm tra kèo còn nhận người rồi đếm 10 phút trên máy (BE không khóa chỗ).
  @override
  Future<LfgClaim> claimSlot(String matchId) async {
    final match = await getMatch(matchId);
    final myId = await _myId();
    if (match.isMember(myId) || match.myStatus != null) throw const LfgException(LfgStrings.alreadyJoined);
    if (!match.isClaimable(DateTime.now())) {
      throw LfgException(match.slotsLeft <= 0 ? LfgStrings.full : LfgStrings.closed);
    }
    final claimId = 'local-${++_claimCounter}';
    _claims[claimId] = matchId;
    return LfgClaim(
      claimId: claimId,
      match: match,
      amount: match.depositPerSlot,
      expiresAt: DateTime.now().add(LfgRules.claimHold),
    );
  }

  /// Vào kèo + tạm giữ tiền trong một lần gọi. Hết chỗ / Fair Play thấp / ví không đủ: BE trả câu tiếng Việt.
  /// Kèo cần duyệt (tạo trên Web) thì chưa trừ Điểm, trạng thái chờ chủ kèo duyệt.
  @override
  Future<LfgMatch> confirmClaim(String claimId, {String? teamId, String? side}) async {
    final matchId = _claims[claimId];
    if (matchId == null) throw const LfgException(LfgStrings.claimExpired);
    // Kèo đội: BE tự xếp đội nhận vào phe B, không cần gửi side.
    await _call(() => _api.post(claimPath(matchId), body: {'challengerTeamId': ?teamId, 'side': ?side}));
    _claims.remove(claimId);
    return getMatch(matchId);
  }

  @override
  Future<void> releaseClaim(String claimId) async => _claims.remove(claimId);

  // ---------------- Tạo / rời / hủy ----------------

  /// Ghép lẻ, không duyệt: cần thêm (số người − 1) người. Host trả cả giá sân.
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
    // Người đi cùng chỉ có ở kèo cá nhân (BE: kèo đội gửi friendIds → 400).
    final companions = hostTeamId == null ? friends : const <PlayerLookup>[];
    if (companions.length > LfgRules.maxCompanions(format.totalSlots)) {
      throw LfgException(LfgStrings.companionLimit(LfgRules.maxCompanions(format.totalSlots)));
    }
    final slots = [...hold.slots]..sort((a, b) => a.start.compareTo(b.start));
    if (slots.isEmpty || slots.length > maxSlotsPerMatch) throw const LfgException(LfgStrings.singleSlotOnly);
    // Nhiều ca: phải liên tiếp trên cùng một sân con (BE gộp từ ca đầu theo numberOfSlots).
    for (var i = 1; i < slots.length; i++) {
      if (slots[i].courtName != slots[0].courtName || !slots[i].start.isAtSameMomentAs(slots[i - 1].end)) {
        throw const LfgException(LfgStrings.slotsNotConsecutive);
      }
    }
    final slot = slots.first;
    final me = await SessionStore.readUser();
    if (me == null) throw const LfgException(LfgStrings.loginRequired);
    // Fair Play / lệnh cấm của host: BE tự chặn (403, mức tối thiểu do Admin đặt) → app không chặn bằng điểm
    // lưu trên máy (có thể cũ). BE không chặn quá 5 ngày: app tự chặn theo quy tắc nhóm.
    if (!LfgRules.canCreateFor(slot.start, DateTime.now())) throw const LfgException(LfgStrings.createWindow);

    final text = note.trim();
    final data = await _call(() => _api.post(feedPath, body: {
          'courtSlotId': slot.id,
          if (slots.length > 1) 'numberOfSlots': slots.length,
          // Kèo đội: BE tự tính số chỗ (2×sideSize − 1) và giá mỗi người (giá sân ÷ 2×sideSize).
          // Kèo cá nhân: slotsNeeded = số người lạ cần tìm (không tính chủ kèo và người đi cùng; BE cộng lại).
          if (hostTeamId == null) 'slotsNeeded': LfgRules.slotsToFind(format.totalSlots, companions.length),
          // Người đi cùng: chủ kèo trả hộ (PAYER) → vào kèo ngay, có vé QR (như Web).
          if (companions.isNotEmpty) ...{
            'friendIds': [for (final f in companions) f.id],
            'friendPayMode': 'PAYER',
          },
          if (hostTeamId != null) ...{'hostTeamId': hostTeamId, 'sideSize': sideSize},
          // Như Web: kèo vợt gửi số người mỗi phe (Đơn 1, Đôi 2) → người nhận suất chọn được phe A / B.
          if (hostTeamId == null && format != LfgFormat.teamVsTeam) 'sideSize': format.totalSlots ~/ 2,
          // Công tắc duyệt chỉ có khi sửa kèo (BE bỏ qua requireApproval lúc tạo) — như Web.
          'skillLevelTag': ?skillLevel?.apiValue,
          if (text.isNotEmpty) 'description': text,
        })) as Map<String, dynamic>;
    final match = matchFromApi(data, myId: me.id);
    if (match == null) throw const LfgException(LfgStrings.loadError);
    return match;
  }

  /// Hoàn theo bậc của Web (dưới 48 giờ: 0). BE chỉ ghi số tiền trong câu thông báo
  /// → tính từ chi tiết trước khi rời. Đang chờ duyệt / được mời thì chưa trả gì.
  @override
  Future<int> leaveMatch(String matchId, {String? reason}) async {
    final match = await getMatch(matchId);
    final note = reason?.trim();
    await _call(() => _api.post(leavePath(matchId), body: {if (note != null && note.isNotEmpty) 'reason': note}));
    return match.myStatus == null ? match.leaveRefund(DateTime.now()) : 0;
  }

  /// BE trả mảng chuỗi ("Bận việc đột xuất", …, "Lý do khác"); vẫn đọc được dạng [{code, label, isCustom}].
  /// "Lý do khác" mở ô tự nhập.
  @override
  Future<List<CancelReason>> getLeaveReasons() async {
    final list = await _call(() => _api.get(leaveReasonsPath)) as List? ?? const [];
    var i = 0;
    return [
      for (final r in list)
        if (r is Map<String, dynamic>)
          CancelReason(
            code: (r['code'] as num?)?.toInt() ?? ++i,
            label: r['label'] as String? ?? '',
            isCustom: r['isCustom'] == true,
          )
        else if (r is String)
          CancelReason(code: ++i, label: r, isCustom: r.trim().toLowerCase() == otherReasonLabel),
    ];
  }

  @override
  Future<LfgMatch> cancelMatch(String matchId) async {
    await _call(() => _api.post(cancelPath(matchId), body: const <String, dynamic>{}));
    return getMatch(matchId);
  }

  // ---------------- Chủ kèo: duyệt / từ chối / loại người, sửa kèo ----------------

  @override
  Future<LfgMatch> approveRequest(String matchId, String userId) async {
    await _call(() => _api.post(approvePath(matchId, userId)));
    return getMatch(matchId);
  }

  @override
  Future<LfgMatch> rejectRequest(String matchId, String userId) async {
    await _call(() => _api.post(rejectPath(matchId, userId)));
    return getMatch(matchId);
  }

  @override
  Future<LfgMatch> removeMember(String matchId, String userId) async {
    await _call(() => _api.delete(participantPath(matchId, userId)));
    return getMatch(matchId);
  }

  /// PUT /lfgs/{id} {totalSlots (số người cần tìm, không tính chủ kèo), skillLevelTag, description, requireApproval}.
  /// Giảm dưới số người đã vào / tắt duyệt khi còn người chờ: để BE chặn và hiện câu lỗi của BE.
  @override
  Future<LfgMatch> updateMatch(String matchId, LfgMatchUpdate update) async {
    await _call(
      () => _api.put(
        cardPath(matchId),
        body: {
          'totalSlots': ?update.slotsNeeded,
          'skillLevelTag': update.skillLevel?.apiValue,
          'description': update.note.trim(),
          'requireApproval': update.requireApproval,
        },
      ),
    );
    return getMatch(matchId);
  }

  @override
  Future<LfgMatch> acceptInvitation(String matchId) async {
    await _call(() => _api.post(acceptPath(matchId)));
    return getMatch(matchId);
  }

  @override
  Future<void> declineInvitation(String matchId) => _call(() => _api.post(declinePath(matchId)));

  /// Người vào kèo: vé LFG cố định. Host: vé của đơn đặt sân (đổi mã mỗi 30 giây).
  @override
  Future<String> getTicketCode(LfgMatch match, String userId) async {
    final bookingId = match.bookingId;
    final isHost = match.isHostedBy(userId);
    final data = await _call(
        () => _api.get(isHost && bookingId != null ? bookingTicketPath(bookingId) : ticketPath(match.id)));
    if (data is String && data.isNotEmpty) return data;
    if (data is Map && data['qrCode'] is String) return data['qrCode'] as String;
    throw const LfgException(LfgStrings.loadError);
  }

  // ---------------- Chuyển đổi dữ liệu BE ----------------

  /// Một kèo của BE (bảng tin / chi tiết / my-cards / joined) → [LfgMatch]; môn app chưa có thì `null`.
  ///
  /// Danh sách không có người tham gia: thành viên ngoài host là chỗ trống có tên rỗng (đủ để đếm số người);
  /// kèo mình đã vào (myStatus ACCEPTED) thì một chỗ trong đó là mình.
  static LfgMatch? matchFromApi(Map<String, dynamic> json, {required String myId}) {
    final sport = ApiFacilityRepository.sportFromName(json['sportName'] as String?);
    if (sport == null) return null;
    final start = DateTime.parse(json['startTime'] as String).toLocal();
    final end = DateTime.parse(json['endTime'] as String).toLocal();
    final createdAt = _time(json['createdAt']) ?? start;
    final players = ((json['totalSlots'] as num?)?.toInt() ?? 1) + 1; // + host
    final remaining = (json['remainingSlots'] as num?)?.toInt() ?? 0;
    final price = _money(json['pricePerPerson']);
    final sideSize = (json['sideSize'] as num?)?.toInt();
    final hostTeamId = json['hostTeamId']?.toString();
    final challengerTeamId = json['challengerTeamId']?.toString();
    final format = hostTeamId != null || sport == Sport.football || sport == Sport.basketball
        ? LfgFormat.teamVsTeam
        : players >= 4
            ? LfgFormat.doubles
            : LfgFormat.singles;
    final formatLabel = sideSize != null
        ? json['format'] as String? ?? '${sideSize}v$sideSize'
        : players == format.totalSlots
            ? null
            : LfgStrings.playersLabel(players);

    final host = LfgMember(
      userId: json['hostId']?.toString() ?? '',
      name: json['hostName'] as String? ?? '',
      fairPlayScore: _money(json['hostFairPlayScore']),
      joinedAt: createdAt,
      isHost: true,
      side: hostTeamId == null ? null : 'A',
    );
    final participants = (json['participants'] as List?)?.cast<Map<String, dynamic>>();
    final List<LfgMember> others;
    final pending = <LfgMember>[];
    final past = <LfgMember>[];
    var held = 0;
    if (participants != null) {
      others = [];
      for (final p in participants) {
        final raw = (p['status'] as String? ?? '').toUpperCase();
        if (raw == 'INVITED') {
          held++;
          continue;
        }
        final status = LfgMemberStatus.fromApi(raw);
        final userId = p['userId']?.toString() ?? '';
        if (status == null || userId.isEmpty || userId == json['hostId']?.toString()) continue;
        final member = LfgMember(
          userId: userId,
          name: p['fullName'] as String? ?? '',
          fairPlayScore: _money(p['fairPlayScore']),
          joinedAt: _time(p['joinedAt']) ?? createdAt,
          side: (p['side'] as String?)?.toUpperCase(),
          status: status,
        );
        switch (status) {
          case LfgMemberStatus.accepted:
            others.add(member);
          case LfgMemberStatus.pending:
            pending.add(member);
          case _:
            past.add(member);
        }
      }
    } else {
      final count = (players - 1 - remaining).clamp(0, players - 1);
      final meIn = (json['myStatus'] as String? ?? '').toUpperCase() == 'ACCEPTED';
      others = [
        for (var i = 0; i < count; i++)
          LfgMember(userId: meIn && i == 0 ? myId : '', name: '', fairPlayScore: 0, joinedAt: createdAt),
      ];
    }

    final myStatus = switch ((json['myStatus'] as String? ?? '').toUpperCase()) {
      'PENDING' => LfgMyStatus.pendingApproval,
      'INVITED' => LfgMyStatus.invited,
      _ => null,
    };
    return LfgMatch(
      id: json['id'].toString(),
      facilityId: json['facilityId']?.toString() ?? '',
      facilityName: json['facilityName'] as String? ?? '',
      city: '',
      district: json['facilityAddress'] as String? ?? '',
      location: _location(json),
      sport: sport,
      format: format,
      courtName: json['courtName'] as String?,
      start: start,
      end: end,
      courtPrice: json.containsKey('bookingTotalAmount') ? _money(json['bookingTotalAmount']) : price * players,
      members: [host, ...others],
      createdAt: createdAt,
      heldSlots: held,
      note: json['description'] as String? ?? '',
      cancelReason: (json['status'] as String? ?? '').toUpperCase() == 'CANCELLED' ? LfgCancelReason.cancelled : null,
      totalSlotsOverride: players,
      slotsLeftOverride: remaining,
      pricePerPersonOverride: price,
      formatLabelOverride: formatLabel,
      myStatus: myStatus,
      bookingId: json['bookingId']?.toString(),
      skillLevel: SkillLevel.fromApi(json['skillLevelTag']),
      hostCancelUntilOverride: _time(json['hostCancelUntil']),
      hostTeam: hostTeamId == null ? null : LfgTeamRef(id: hostTeamId, name: json['hostTeamName'] as String? ?? ''),
      challengerTeam: challengerTeamId == null
          ? null
          : LfgTeamRef(id: challengerTeamId, name: json['challengerTeamName'] as String? ?? ''),
      sideSize: sideSize,
      requireApproval: json['requireApproval'] == true,
      pendingMembers: pending,
      pastMembers: past,
      pendingCountOverride: (json['pendingCount'] as num?)?.toInt(),
    );
  }

  static List<Map<String, dynamic>> _items(Object? data) {
    final list = data is Map<String, dynamic> ? data['items'] : data;
    return list is List ? list.cast<Map<String, dynamic>>() : const [];
  }

  static GeoPoint _location(Map<String, dynamic> json) {
    final lat = (json['latitude'] as num?)?.toDouble();
    final lng = (json['longitude'] as num?)?.toDouble();
    return lat == null || lng == null ? Facility.noLocation : GeoPoint(lat, lng);
  }

  static DateTime? _time(Object? value) => value is String ? DateTime.parse(value).toLocal() : null;

  /// Tiền / điểm BE là decimal; app dùng số nguyên.
  static int _money(Object? value) => value is num ? value.round() : num.tryParse('$value')?.round() ?? 0;

  Future<String> _myId() async => (await SessionStore.readUser())?.id ?? '';

  /// Gọi BE; lỗi thành [LfgException] mang câu tiếng Việt của BE.
  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on ApiException catch (e) {
      throw LfgException.fromApi(e);
    }
  }
}
