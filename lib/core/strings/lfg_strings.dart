import '../../models/lfg_match.dart' show LfgMemberStatus;
import '../utils/formatters.dart';

/// Chuỗi hiển thị cho ghép trận LFG.
class LfgStrings {
  LfgStrings._();

  // Bảng tin
  static const String title = 'Ghép Trận LFG';
  static const String tabFeed = 'Bảng tin';
  static const String tabMine = 'Kèo của tôi';
  // 3 tab như Web.
  static const String tabFeedShort = 'Sàn';
  static const String tabHosted = 'Kèo tôi tạo';
  static const String tabJoined = 'Kèo tôi tham gia';
  static const String emptyHosted = 'Bạn chưa tạo kèo nào';
  static const String emptyJoined = 'Bạn chưa tham gia kèo nào';
  static const String createButton = 'Tạo Kèo';
  static const String allSports = 'Tất cả';
  // Gợi ý & bộ lọc mới
  static const String recommended = 'Gợi ý cho bạn';
  static const String recommendedEmpty = 'Chưa có kèo phù hợp với hồ sơ của bạn';
  static const String recommendedEmptyHint =
      'Gợi ý dựa trên môn, trình độ, lịch rảnh và khu vực trong Hồ sơ thể thao. Cập nhật hồ sơ hoặc xem Bảng tin.';
  static String matchScore(int score) => 'Phù hợp $score%';
  static const String filters = 'Bộ lọc';
  static String filtersCount(int n) => 'Bộ lọc ($n)';
  static const String filterSkill = 'Trình độ kèo';
  static const String filterTime = 'Khung giờ';
  static const String dayMorning = 'Sáng (06–12h)';
  static const String dayAfternoon = 'Chiều (12–17h)';
  static const String dayEvening = 'Tối (17–22h)';
  static const String filterDistance = 'Khoảng cách';
  static const String anyDistance = 'Mọi khoảng cách';
  static String withinKm(int km) => '< $km km';
  static const String fairPlay90 = 'Chỉ hiện Host có điểm Fair Play ≥ 90';
  static const String anySkill = 'Mọi trình độ';
  static const String applyFilters = 'ÁP DỤNG';
  static const String clearFilters = 'Xoá bộ lọc';
  static String skillTag(String level) => 'Trình độ: $level';
  static const String stepSkill = 'Trình độ kèo (không bắt buộc)';
  static const String stepSlotCount = 'Số ca liên tiếp';
  static String slotCountNote(int max) => 'Chơi dài hơn: gộp tối đa $max ca liền nhau cùng sân (giá sân cộng dồn).';
  static String slotCountLimited(int n) => 'Sân này chỉ còn $n ca liền nhau từ giờ bạn chọn.';
  static const String allFormats = 'Mọi hình thức';
  static const String allCourtTypes = 'Mọi loại sân';
  static const String allDistricts = 'Tất cả quận';
  static const String chooseCity = 'Chọn thành phố';
  static const String chooseDistrict = 'Chọn quận / huyện';
  static const String emptyFeed = 'Chưa có kèo nào phù hợp';
  static const String emptyFeedHint = 'Thử đổi bộ lọc hoặc tự tạo kèo mới.';
  static const String emptyMine = 'Bạn chưa tham gia kèo nào';
  static const String noSuggestions = 'Hiện chưa có kèo nào đang thiếu người.';
  static const String emptyMineHint = 'Flash Claim một kèo trên bảng tin hoặc tạo kèo của riêng bạn.';

  // Thẻ kèo
  static String slotsFilled(int filled, int total, bool isTeam) => '$filled/$total ${isTeam ? 'đội' : 'người'}';
  static const String depositPerSlot = 'CỌC / CHỖ';
  static const String flashClaim = 'FLASH CLAIM';
  static const String joined = 'Đã tham gia';
  static const String yourMatch = 'Kèo của bạn';
  static const String host = 'Host';
  static String fairPlay(int score) => 'Fair Play $score';
  static String fillDeadlineIn(String t) => 'Còn $t để đủ người';
  static String duration(Duration d) {
    if (d.inDays >= 1) return '${d.inDays} ngày ${d.inHours % 24} giờ';
    if (d.inHours >= 1) return '${d.inHours} giờ ${d.inMinutes % 60} phút';
    return '${d.inMinutes} phút';
  }

  // Trạng thái
  static const String statusOpen = 'Đang tìm người';
  static const String statusConfirmed = 'Đã chốt • đủ người';
  static const String statusCancelledNotEnough = 'Đã hủy • không đủ người, hoàn 100%';
  static const String statusCancelledMutual = 'Đã hủy • cả kèo đồng ý, hoàn 100%';
  static const String statusCancelledEveryoneLeft = 'Đã hủy • mọi người đã rời kèo';
  static const String statusCancelled = 'Đã hủy';
  static String playersLabel(int n) => 'Ghép $n người';
  static const String statusPendingApproval = 'Chờ chủ kèo duyệt';
  static const String statusInvited = 'Bạn được mời';
  static const String statusCompleted = 'Đã kết thúc';

  // Chi tiết kèo
  static const String detailTitle = 'Chi Tiết Kèo';
  static const String members = 'Thành viên';
  static const String emptySlot = 'Chỗ trống';
  static const String heldSlot = 'Đang có người giữ chỗ';
  static const String you = '(Bạn)';
  static const String unnamedMember = 'Người chơi đã vào kèo';
  static const String hostNote = 'Ghi chú của host';
  static const String courtPrice = 'Giá sân';
  static const String fillDeadline = 'Hạn đủ người';
  static const String yourTicket = 'Vé QR check-in của bạn';
  static const String ticketNote = 'Mỗi người có mã QR riêng. Xuất trình cho chủ sân khi check-in và check-out.';
  static const String rulesTitle = 'Quy định cọc & hủy';
  /// [hostPaysCourt]: chủ kèo trả trước cả giá sân, người vào trả phần của mình cho chủ kèo (cách BE làm).
  /// [hostCanLeave]: host rời kèo thì quyền host chuyển cho người khác (bản giả lập); không thì host chỉ hủy kèo.
  /// [lateLeave]: sau T−48h người tham gia vẫn tự rời được nhưng không hoàn (cách BE làm).
  static String rules(int deposit, bool isTeam,
          {bool hostPaysCourt = false, bool hostCanLeave = true, bool lateLeave = false}) =>
      [
        'Mỗi ${isTeam ? 'đội' : 'người'} vào kèo trả ${Formatters.vnd(deposit)} (chia đều giá sân).',
        if (isTeam) 'Team vs Team: người đại diện mỗi đội trả Điểm, nhận hoàn Điểm và chịu cộng/trừ Fair Play thay cả đội.',
        hostPaysCourt
            ? 'Host đã trả trước toàn bộ giá sân. Điểm của người vào kèo được tạm giữ; khi check-in hoặc sau giờ chơi, phần đó góp vào giá sân và host được hoàn lại đúng số đó.'
            : 'Điểm được giữ tới khi chủ sân check-out mới chuyển cho chủ sân.',
        'Kèo phải đủ người trước giờ chơi 48 giờ, nếu không sẽ tự hủy và hoàn 100% cho tất cả.',
        'Rời kèo được hoàn cọc theo thời gian còn lại tới giờ chơi: từ 7 ngày 100%, từ 3 ngày 80%, từ 48 giờ 50%. '
            'Phần không được hoàn chuyển cho chủ kèo.'
            '${hostCanLeave ? ' Host rời thì quyền host chuyển cho người vào sớm nhất.' : ''}',
        if (lateLeave)
          'Dưới 48 giờ trước giờ chơi: rời kèo không được hoàn Điểm (cọc chuyển cho chủ kèo) và bị trừ 10 điểm Fair Play.',
        'Được rời kèo tới trước giờ chơi; đã check-in thì không rời được.',
        if (!hostCanLeave)
          'Host không rời được, chỉ hủy kèo: người tham gia được hoàn 100% và nhận mã giảm giá 5%; host được hoàn tiền sân '
              'theo cùng bậc trên và bị trừ 10 điểm Fair Play.',
        'Vắng mặt hoặc trễ quá 15 phút sẽ mất Điểm và bị trừ 10 điểm Fair Play.',
      ].join('\n');
  static const String leave = 'Rời kèo';
  static const String cancelMatch = 'Hủy kèo';
  static const String confirmCancelTitle = 'Hủy kèo?';
  static const String confirmLeaveTitle = 'Rời kèo?';
  /// Rời kèo trước 48 giờ: hoàn [percent]% cọc ([refund]); phần còn lại ([lost]) chuyển cho chủ kèo.
  static String confirmLeaveMessage(int refund, {int percent = 100, int lost = 0, bool isHost = false, String? nextHost}) =>
      '${percent >= 100 ? 'Bạn được hoàn 100% Điểm cọc (${Formatters.vnd(refund)})' : 'Bạn được hoàn $percent% Điểm cọc (${Formatters.vnd(refund)}), ${Formatters.vnd(lost)} còn lại chuyển cho chủ kèo'}'
      ' và chỗ của bạn mở lại cho người khác.'
      '${!isHost ? '' : nextHost == null ? ' Bạn là người cuối cùng nên kèo sẽ bị hủy.' : ' Quyền host sẽ chuyển cho $nextHost.'}';
  static const String keep = 'Không';
  static String leftMessage(int refund) =>
      refund > 0 ? 'Đã rời kèo. ${Formatters.vnd(refund)} đã được hoàn vào Ví điểm.' : 'Đã rời kèo.';
  // Rời kèo dưới 48 giờ trước giờ chơi: không hoàn, cọc chuyển cho chủ kèo, −10 Fair Play.
  static const String lateLeaveTitle = 'Cảnh báo rời kèo sát giờ';
  static const String lateLeaveWarning =
      'Bạn đang rời kèo sát giờ thi đấu. Bạn sẽ KHÔNG ĐƯỢC HOÀN ĐIỂM và bị trừ 10 điểm Fair Play.';
  static String confirmLateLeaveMessage(int paid) =>
      'Điểm cọc ${Formatters.vnd(paid)} của bạn sẽ chuyển cho chủ kèo và chỗ của bạn không mở lại.';
  static const String lateLeaveConfirm = 'Vẫn rời kèo';
  static const String lateLeftMessage = 'Đã rời kèo. Điểm cọc đã chuyển cho chủ kèo và bạn bị trừ 10 điểm Fair Play.';
  static const String lateLeaveNote = 'Dưới 48 giờ trước giờ chơi: bạn vẫn rời được tới trước giờ chơi nhưng '
      'không được hoàn Điểm (chuyển cho chủ kèo) và bị trừ 10 điểm Fair Play.';
  static String lateLeaveFairPlayReason(String sport, String facility) =>
      'Rời kèo $sport • $facility trong 48 giờ trước giờ chơi';
  static const String reasonTitle = 'Lý do';
  static const String reasonHint = 'Nhập lý do';

  static const String leaveTooLate = 'Kèo đã tới giờ chơi nên không rời được nữa.';
  static const String hostLateLeave = 'Chủ kèo không rời kèo được trong 48 giờ trước giờ chơi.';

  /// Chủ kèo hủy kèo (luật Web): người tham gia hoàn 100% + mã giảm 5%, host hoàn tiền sân theo bậc, −10 Fair Play.
  static String hostCancelMessage(int percent, int hostRefund, {required bool hasJoiners}) =>
      '${hasJoiners ? 'Người tham gia được hoàn 100% và nhận mã giảm giá 5%. ' : ''}'
      '${percent > 0 ? 'Bạn được hoàn $percent% tiền sân (${Formatters.vnd(hostRefund)}).' : 'Dưới 48 giờ trước giờ chơi nên bạn không được hoàn tiền sân.'}'
      ' Bạn sẽ bị trừ 10 điểm Fair Play vì hủy kèo.';
  static const String hostCancelledMessage = 'Đã hủy kèo. Người tham gia đã được hoàn Điểm.';
  static const String withdrawRequest = 'Rút yêu cầu';
  static const String pendingApprovalNote = 'Bạn đã xin vào kèo. Chủ kèo duyệt thì mới trừ Điểm và có vé.';
  static const String withdrawnMessage = 'Đã rút yêu cầu tham gia.';
  static const String invitedNote = 'Bạn được mời vào kèo này. Chấp nhận thì trả phần của mình và nhận vé QR.';
  static String acceptInvite(int amount) => 'Chấp nhận • ${Formatters.vnd(amount)}';
  static const String declineInvite = 'Từ chối';
  static const String declinedMessage = 'Đã từ chối lời mời.';
  static const String tooLateNote = 'Không rời kèo được nữa (đã tới giờ chơi). '
      'Vắng mặt hoặc trễ quá 15 phút sẽ mất cọc và bị trừ 10 điểm Fair Play.';
  static const String simulateJoin = 'Giả lập có người vào kèo';

  // ---- Kèo cần duyệt người (B1) ----
  static const String approvalTitle = 'Chế độ duyệt người tham gia';
  static const String approvalOn =
      'BẬT: Người tham gia gửi yêu cầu, bạn có quyền Duyệt hoặc Từ chối. Điểm cọc của họ chỉ bị giữ khi bạn duyệt.';
  static const String approvalOff = 'TẮT: Người tham gia chọn suất là trừ Điểm và vào kèo ngay (kèo công khai trực tiếp).';
  static const String needsApproval = 'Cần duyệt người';
  static const String autoJoin = 'Tự động vào';
  static const String sendRequest = 'GỬI YÊU CẦU';
  static const String sendRequestLong = 'Gửi Yêu Cầu Vào Kèo';
  static const String requestDialogTitle = 'Kèo cần chủ kèo duyệt';
  static String requestDialogMessage(int deposit) =>
      'Bạn chỉ gửi yêu cầu tham gia tới chủ kèo, chưa bị trừ Điểm. Khi chủ kèo duyệt, '
      '${Formatters.vnd(deposit)} cọc sẽ được giữ từ Ví điểm của bạn và bạn có vé QR.';
  static const String requestSent = 'Đã gửi yêu cầu! Yêu cầu của bạn đã tới chủ kèo, Điểm cọc chỉ bị giữ khi chủ kèo duyệt.';
  static const String pendingSection = 'Chờ duyệt';
  static const String pastSection = 'Đã rời / bị loại / bị từ chối';
  static String pendingCountLabel(int n) => '$n người chờ duyệt';
  static const String approve = 'Duyệt';
  static const String reject = 'Từ chối';
  static const String remove = 'Loại';
  static String approvedMessage(String name) => 'Đã duyệt $name vào kèo. Điểm cọc của họ đã được tạm giữ.';
  static String rejectedMessage(String name) => 'Đã từ chối yêu cầu tham gia của $name.';
  static const String removeTitle = 'Loại khỏi kèo?';
  static String removeMessage(String name) =>
      'Xác nhận loại $name khỏi kèo? Hoàn 100% Điểm cho họ và mở lại 1 suất trống.';
  static String removedMessage(String name) =>
      'Đã loại $name khỏi kèo. Họ được hoàn 100% Điểm và kèo mở lại 1 suất trống.';
  static String memberStatus(LfgMemberStatus s) => switch (s) {
        LfgMemberStatus.accepted => 'Đã vào kèo',
        LfgMemberStatus.pending => 'Đang chờ duyệt',
        LfgMemberStatus.rejected => 'Bị từ chối',
        LfgMemberStatus.left => 'Đã rời kèo',
        LfgMemberStatus.removed => 'Bị chủ kèo loại',
        LfgMemberStatus.cancelled => 'Đã hủy',
      };
  static const String requestNotFound = 'Yêu cầu này không còn chờ duyệt.';
  static const String hostOnly = 'Chỉ chủ kèo mới làm được việc này.';

  // ---- Sửa kèo (B2) ----
  static const String editMatch = 'Sửa kèo';
  static const String editTitle = 'Chỉnh Sửa Kèo';
  static const String lockedInfo = 'Không đổi được sân, ca, thể thức và giá sau khi đã tạo kèo.';
  static const String stepSlotsNeeded = 'Số người cần tìm thêm (không tính bạn)';
  static String slotsNeededNote(int joined) =>
      joined == 0 ? 'Chưa có ai vào kèo.' : 'Đã có $joined người vào kèo nên không giảm thấp hơn số này.';
  static const String teamSlotsLocked = 'Kèo Đội vs Đội: không đổi được số người mỗi đội.';
  static const String saveEdit = 'LƯU THAY ĐỔI KÈO';
  static const String editSaved = 'Đã lưu thay đổi kèo.';
  static const String slotsBelowJoined = 'Số người cần tìm không được ít hơn số người đã vào kèo.';

  // Thanh toán cọc
  static const String paymentTitle = 'Thanh Toán Cọc';
  static String holdBanner(String t) => 'Đang giữ chỗ cho bạn • còn $t';
  static const String holdExpiredTitle = 'Hết thời gian giữ chỗ';
  static const String holdExpiredMessage = 'Chỗ đã được nhả cho người khác. Vui lòng thử lại.';
  static const String understood = 'Đã hiểu';
  static const String paymentMethod = 'Phương thức thanh toán';
  static const String payWallet = 'Đổi Điểm';
  static String balance(int amount) => 'Số dư: ${Formatters.vnd(amount)}';
  static const String payVietQr = 'Chuyển khoản VietQR';
  static const String payVietQrHint = 'Quét mã bằng app ngân hàng';
  static const String insufficient = 'Không đủ Điểm. Hãy chọn VietQR hoặc nạp thêm Điểm.';
  static const String amountToPay = 'Cọc cần trả';
  static const String confirmPay = 'XÁC NHẬN THANH TOÁN';
  static const String joinSuccess = 'Bạn đã vào kèo! Vé QR có trong chi tiết kèo.';
  static const String createSuccess = 'Đã đăng kèo lên bảng tin!';

  // Tạo kèo
  static const String createTitle = 'Tạo Kèo Mới';
  static const String stepSport = 'Môn thể thao';
  static const String stepFormat = 'Hình thức ghép';
  static const String stepTeamSize = 'Số người mỗi đội (loại sân)';
  static const String teamRepresentativeNote =
      'Bạn là người đại diện đội: cọc, hoàn Điểm và cộng/trừ Fair Play của cả đội đều tính cho bạn.';
  static const String stepFacility = 'Chọn sân';
  static const String stepTime = 'Chọn khung giờ';
  static const String stepNote = 'Ghi chú (không bắt buộc)';
  static const String noteHint = 'Trình độ, yêu cầu trang phục, ...';
  static const String timeWindowNote =
      'Chỉ chọn được khung giờ bắt đầu sau 48 giờ và trong vòng 5 ngày tới, để kèo kịp đủ người trước hạn chốt.';
  static const String noFacilities = 'Không có sân nào cho môn này ở khu vực đã chọn.';

  // Tìm cơ sở theo tên (như Web 08/12/2026: lọc ngay, bỏ giới hạn khu vực khi đang tìm).
  static const String facilitySearchHint = 'Tìm theo tên cơ sở';
  static String facilitySearchCount(int n) => 'Tìm thấy $n cơ sở';
  static String facilitySearchEmpty(String q) => 'Không tìm thấy cơ sở nào có tên chứa "$q".';

  // Người đi cùng khi tạo kèo cá nhân (như Web 08/12/2026; chủ kèo trả hộ).
  static const String companionsTitle = 'Người đi cùng bạn (tài khoản SportNexus, không bắt buộc):';
  static const String companionIsSelf = 'Đây là tài khoản của bạn, bạn đã được tính là chủ kèo.';
  static const String companionDuplicate = 'Người này đã có trong danh sách đi cùng.';
  static String companionLimit(int max) =>
      max <= 0 ? 'Thể thức này không mang theo người đi cùng được.' : 'Chỉ mang theo tối đa $max người đi cùng để còn ít nhất 1 suất tìm người.';
  static String companionsSummary(int total, int have, int toFind) =>
      'Thể thức cần $total người · bạn đã có $have (gồm bạn) · cần tìm thêm $toFind suất';
  static String companionsPay(int n) =>
      'Phần tiền của $n người đi cùng do bạn trả (các bạn tự thanh toán với nhau ngoài app). Họ vào kèo ngay và có vé QR riêng.';
  static String pricePerPersonEstimate(int price, int people) =>
      'Giá dự kiến mỗi người: ${Formatters.vnd(price)} (giá sân chia $people người)';
  static const String noSlots = 'Không còn khung giờ phù hợp trong ngày này.';
  static String depositExplain(String formatLabel, int slots, bool isTeam) =>
      '$formatLabel: giá sân chia đều $slots ${isTeam ? 'đội' : 'người'}, bạn cọc phần của mình.';
  static const String continueToPay = 'TIẾP TỤC THANH TOÁN CỌC';
  static const String continueToPayCourt = 'TIẾP TỤC THANH TOÁN GIÁ SÂN';
  static String hostPaysCourtExplain(int courtPrice, int perPerson) =>
      'Bạn trả trước toàn bộ giá sân ${Formatters.vnd(courtPrice)}. Mỗi người vào kèo trả lại cho bạn '
      '${Formatters.vnd(perPerson)} khi check-in hoặc sau giờ chơi.';
  static const String amountToPayCourt = 'Giá sân cần trả';
  static const String hostPaysCourtNote =
      'Bạn trả trước toàn bộ giá sân; mỗi người vào kèo trả lại phần chia đều cho bạn khi check-in hoặc sau giờ chơi.';

  // Lỗi
  static const String loginRequired = 'Vui lòng đăng nhập để ghép trận.';
  static const String notFound = 'Không tìm thấy kèo.';
  static const String alreadyJoined = 'Bạn đã ở trong kèo này rồi.';
  static const String full = 'Kèo vừa hết chỗ. Hãy thử kèo khác.';
  static const String closed = 'Kèo đã qua hạn chốt (48 giờ trước giờ chơi) hoặc không còn nhận người.';
  static const String claimExpired = 'Đã hết thời gian giữ chỗ. Vui lòng Flash Claim lại.';
  static const String blocked = 'Điểm Fair Play dưới 30, tạm thời không thể ghép LFG.';
  static const String createWindow = 'Khung giờ phải bắt đầu sau 48 giờ và trong vòng 5 ngày tới.';
  static const String singleSlotOnly = 'Mỗi kèo chỉ chọn một khung giờ.';
  static const String slotsNotConsecutive = 'Các ca của một kèo phải liên tiếp nhau trên cùng một sân.';
  static const String presetSlotUnavailable =
      'Ca được gợi ý không còn trống hoặc không nằm trong khung 48 giờ – 5 ngày tới. Vui lòng chọn ca khác.';
  static const String invalidFormat = 'Hình thức ghép không phù hợp với môn này.';
  static const String cannotLeaveConfirmed = 'Kèo đã đủ người nên không thể rời.';
  static const String notMember = 'Bạn không ở trong kèo này.';
  static const String alreadyEnded = 'Kèo đã kết thúc hoặc đã bị hủy.';
  static const String loadError = 'Không tải được dữ liệu kèo. Vui lòng thử lại.';
  static const String retry = 'Thử lại';

  // ---- Kèo Đội vs Đội ----
  static const String stepSideSize = 'Số người mỗi đội';
  static String sideSizeLabel(int n) => '${n}v$n';
  static const String pickTeamTitle = 'Chọn Đội đại diện thi đấu';
  static const String pickTeamHint = 'Chọn đội bạn làm đội trưởng';
  static String teamMembers(int n) => '$n thành viên';
  static String teamWrongSize(int need, int has) => 'Cần đúng $need người, đội đang có $has';
  static const String teamWrongSport = 'Đội thuộc môn khác';
  static const String teamLocked = 'Đội đang bị khóa';
  static const String noCaptainTeam = 'Bạn cần là đội trưởng của một đội đúng môn và đủ người để tạo / nhận kèo đội.';
  static const String openMyTeams = 'Mở Đội của tôi';
  static const String teamsLoadError = 'Không tải được danh sách đội.';
  static const String teamRequired = 'Chọn đội đại diện thi đấu';
  static String teamMatchNote(int side) =>
      'Kèo Đội vs Đội ${side}v$side: chỉ đội trưởng nhận kèo thay cả đội. Mỗi thành viên 2 đội (trừ chủ kèo) '
      'tự bị giữ phần Điểm của mình; ai thiếu Điểm thì cả đội chưa vào được.';
  static const String claimTeamTitle = 'Nhận kèo bằng đội';
  static const String claimTeamAction = 'Tiếp tục';
  static const String cancel = 'Hủy';
  static String teamVs(String a, String b) => '$a vs $b';
  static const String waitingTeam = 'Đang chờ đội nhận kèo';
  static const String sideA = 'Phe A';
  static const String sideB = 'Phe B';

  // Chọn phe khi nhận suất kèo đối kháng cá nhân (như Web).
  static const String pickSideTitle = 'Chọn phe';
  static const String sideAuto = 'Để hệ thống tự xếp';
  static String sideLabel(String side, int taken, int size) => 'Phe $side ($taken/$size người)';
  static const String sideFull = 'Đã đủ người';
}
