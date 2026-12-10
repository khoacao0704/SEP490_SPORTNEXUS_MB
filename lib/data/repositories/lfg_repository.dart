import '../../core/constants/lfg_rules.dart';
import '../../models/booking.dart' show CancelReason, PlayerLookup;
import '../../models/facility.dart';
import '../../models/lfg_match.dart';
import '../../models/player_survey.dart' show SkillLevel;
import '../../models/time_slot.dart';
import '../api/api_error_codes.dart';

/// Lỗi nghiệp vụ LFG; [message] sẵn sàng để hiển thị.
class LfgException implements Exception, CodedError {
  @override
  final String message;

  /// Mã lỗi của BE (xem [ApiErrorCodes]); lỗi của mock không có.
  @override
  final String? code;

  @override
  final Map<String, dynamic>? detail;

  const LfgException(this.message, {this.code, this.detail});

  /// Giữ nguyên câu và mã lỗi của BE.
  LfgException.fromApi(CodedError e) : this(e.message, code: e.code, detail: e.detail);

  @override
  String toString() => 'LfgException: $message';
}

abstract class LfgRepository {
  /// Kèo còn nhận người theo bộ lọc, giờ bắt đầu sớm nhất trước.
  Future<List<LfgFeedItem>> getFeed(LfgFeedQuery query);

  Future<LfgMatch> getMatch(String matchId);

  /// Kèo người dùng đang/đã tham gia (kể cả đã hủy): sắp diễn ra trước, đã qua sau.
  Future<List<LfgMatch>> getMyMatches();

  /// Flash Claim: giữ 1 chỗ trong 10 phút để thanh toán cọc. Ai bấm trước được trước.
  /// Ném [LfgException] nếu hết chỗ, đã qua T−48h, đã ở trong kèo, hoặc Fair Play dưới 30.
  Future<LfgClaim> claimSlot(String matchId);

  /// Trừ cọc từ ví và đưa người dùng vào kèo (cùng một giao dịch phía BE).
  /// Kèo Đội vs Đội: [teamId] là đội của người nhận (phải là đội trưởng); BE giữ tiền của từng thành viên
  /// cả 2 đội cùng lúc (một người thiếu Điểm / bị chặn thì không ai bị giữ).
  /// [side]: phe chọn ở kèo đối kháng cá nhân ("A" / "B"; `null` = để hệ thống tự xếp) — như Web.
  Future<LfgMatch> confirmClaim(String claimId, {String? teamId, String? side});

  Future<void> releaseClaim(String claimId);

  /// Tạo kèo từ khung giờ đã giữ chỗ: trừ cọc của host từ ví, đăng kèo lên bảng tin.
  /// Khung giờ phải bắt đầu sau 48 giờ và trong vòng 5 ngày. [hold] có thể gồm nhiều ca liên tiếp cùng sân con
  /// (tối đa [maxSlotsPerMatch]). [skillLevel]: trình độ kèo, `null` = mọi trình độ.
  /// [friends]: người đi cùng (chỉ kèo cá nhân, tối đa [LfgRules.maxCompanions]); chủ kèo trả hộ (PAYER),
  /// họ vào kèo ngay và có vé QR; số suất cần tìm giảm tương ứng.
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
  });

  // ---------- Chủ kèo quản lý người / sửa kèo (khi [LfgMatch.canManage]) ----------

  /// Duyệt người đang chờ: BE giữ Điểm của họ lúc này và đưa họ vào kèo (hết chỗ / thiếu Điểm thì BE báo lỗi).
  Future<LfgMatch> approveRequest(String matchId, String userId);

  /// Từ chối người đang chờ (họ chưa bị trừ Điểm).
  Future<LfgMatch> rejectRequest(String matchId, String userId);

  /// Loại người đã vào kèo: hoàn 100% cho họ, mở lại 1 suất.
  Future<LfgMatch> removeMember(String matchId, String userId);

  /// Sửa số người cần tìm, trình độ, ghi chú, chế độ duyệt (BE kiểm tra lại).
  Future<LfgMatch> updateMatch(String matchId, LfgMatchUpdate update);

  /// true: tạo / nhận kèo Đội vs Đội được ([createMatch] với [hostTeamId] + [sideSize], [confirmClaim] với teamId).
  /// Đội phải có đúng [sideSize] thành viên, đúng môn, không bị khóa, người gọi là đội trưởng (BE kiểm tra).
  bool get supportsTeamMatch;

  /// Kèo gợi ý theo hồ sơ thể thao (môn, trình độ, lịch rảnh, khu vực), điểm cao trước.
  /// Chưa làm khảo sát người chơi thì rỗng.
  Future<List<LfgRecommendation>> getRecommended({int limit = 20});

  /// Rời kèo trước T−48h: hoàn 100% cọc, chỗ mở lại, kèo vẫn ở lại để ghép tiếp.
  /// Host rời thì quyền host chuyển cho người vào sớm nhất; host là người cuối cùng thì kèo bị hủy.
  /// Sau T−48h: xem [lateLeaveAllowed]. [reason] lấy từ [getLeaveReasons] (BE bắt buộc khi đã vào kèo).
  /// Đang chờ chủ kèo duyệt ([LfgMyStatus.pendingApproval]) thì là rút yêu cầu (chưa trả gì, trả về 0).
  /// Trả về số tiền được hoàn.
  Future<int> leaveMatch(String matchId, {String? reason});

  /// Lý do rời kèo chọn sẵn (có thể rỗng: UI không hỏi lý do).
  Future<List<CancelReason>> getLeaveReasons();

  // ---------- Khác biệt giữa bản giả lập và BE thật ----------

  /// false: không lọc bảng tin theo tỉnh/quận (UI ẩn chọn khu vực).
  bool get supportsAreaFilter;

  /// Số ca liên tiếp tối đa của một kèo (1 = chỉ một ca).
  int get maxSlotsPerMatch;

  /// true: lọc bảng tin theo trình độ / giá mỗi người được.
  bool get supportsExtraFilters;

  /// true: host rời kèo thì chuyển quyền host ([leaveMatch]); false: host chỉ hủy kèo ([cancelMatch]).
  bool get hostCanLeave;

  /// true: người tham gia (không phải host) vẫn tự rời được sau T−48h tới giờ chơi nhưng không được hoàn
  /// (tiền chuyển cho host để đền bù, chỗ không mở lại, bị trừ 10 Fair Play) — cách BE làm.
  /// false: sau T−48h không tự rời được.
  bool get lateLeaveAllowed;

  /// true: host trả trước cả giá sân khi tạo kèo, người vào trả phần của mình cho host (BE);
  /// false: host chỉ cọc phần của mình như mọi người.
  bool get hostPaysCourt;

  /// Số tiền host trả khi tạo kèo.
  int createCost(int courtPrice, LfgFormat format) =>
      hostPaysCourt ? courtPrice : LfgRules.depositPerSlot(courtPrice, format.totalSlots);

  /// Host hủy kèo (được tới giờ chơi, chưa check-in) — luật Web: người vào kèo hoàn 100% + mã giảm 5%, host được hoàn
  /// tiền sân theo bậc [LfgMatch.hostCancelRefundPercent] và bị −10 Fair Play. Số thật theo BE.
  Future<LfgMatch> cancelMatch(String matchId);

  /// Chấp nhận lời mời vào kèo: trả phần của mình từ ví, nhận vé.
  Future<LfgMatch> acceptInvitation(String matchId);

  /// Từ chối lời mời; chỗ mở lại cho người khác.
  Future<void> declineInvitation(String matchId);

  /// Chuỗi vẽ mã QR vé của [userId] trong kèo [match].
  Future<String> getTicketCode(LfgMatch match, String userId);
}

/// Chỉ bản giả lập cài đặt: các nút giả lập hành động của người chơi khác khi demo.
abstract class SandboxLfgSimulator {
  Future<LfgMatch> simulatePlayerJoined(String matchId);
}
