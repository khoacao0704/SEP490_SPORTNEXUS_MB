import '../../models/tournament_listing.dart';
import '../utils/formatters.dart';

/// Chuỗi hiển thị cho giải đấu phía người chơi (dữ liệu BE).
class PlayerTournamentStrings {
  PlayerTournamentStrings._();

  // Danh sách
  static const String title = 'Giải Đấu';
  static const String tabExplore = 'Khám phá';
  static const String tabMine = 'Giải của tôi';
  static const String tabMatches = 'Lịch thi đấu';
  static const String searchHint = 'Tìm theo tên giải';
  static const String allSports = 'Tất cả môn';
  static const String registrationOpenOnly = 'Đang nhận đăng ký';
  static const String sortTooltip = 'Sắp xếp';
  static const String empty = 'Chưa có giải đấu nào phù hợp';
  static const String emptyHint = 'Thử đổi từ khoá, môn hoặc bộ lọc.';
  static const String emptyMine = 'Bạn chưa đăng ký giải nào';
  static const String emptyMatches = 'Chưa có trận đấu nào';
  static const String emptyMatchesHint = 'Lịch thi đấu hiện khi ban tổ chức bốc thăm và xếp lịch.';
  static const String promoted = 'Nổi bật';
  static const String registrationOpen = 'Đang nhận đăng ký';
  static String divisionCount(int n) => '$n nội dung';
  static const String myTeams = 'Đội của tôi';

  static String dateRange(DateTime? start, DateTime? end) {
    if (start == null) return 'Chưa có lịch';
    if (end == null || Formatters.dayMonth(start) == Formatters.dayMonth(end)) return _date(start);
    return '${Formatters.dayMonth(start)} – ${_date(end)}';
  }

  static String deadline(DateTime d) => 'Hạn đăng ký: ${Formatters.time(d)} ${_date(d)}';
  static String _date(DateTime d) => '${Formatters.dayMonth(d)}/${d.year}';

  // Chi tiết
  static const String divisions = 'Nội dung thi đấu';
  static const String prizes = 'Giải thưởng';
  static const String rules = 'Điều lệ';
  static const String sportRules = 'Luật thi đấu';
  static const String participants = 'Danh sách tham gia';
  static const String noParticipants = 'Chưa có ai đăng ký';
  static const String noDivisions = 'Giải chưa có nội dung đăng ký';
  static String prizePosition(int position) => position == 1 ? 'Vô địch' : 'Hạng $position';
  static String fee(int amount) => amount == 0 ? 'Miễn phí' : Formatters.vnd(amount);
  /// Khoảng số người mỗi đội: "5", "5–7", "từ 5", "tối đa 7"; `null` khi BE không gửi số nào.
  static String? _teamRange(int? min, int? max) {
    if (min == null && max == null) return null;
    if (min == null) return 'tối đa $max';
    if (max == null) return 'từ $min';
    return min == max ? '$min' : '$min–$max';
  }

  static String teamSize(int? min, int? max) {
    final range = _teamRange(min, max);
    return range == null ? 'Số người / đội theo ban tổ chức' : '$range người / đội';
  }
  static String entries(int count, int max, DivisionType type) =>
      '$count/$max ${type.needsTeam ? 'đội' : 'người'}';
  static const String register = 'Đăng ký';
  static const String registered = 'Đã đăng ký';
  static const String registrationClosed = 'Đã đóng đăng ký';
  static const String full = 'Đã đủ người';

  // ---- Chi tiết giải 1 tầng (luồng 26/11, như Web) ----
  static const String infoTitle = 'Thông tin giải';
  static const String organizer = 'Ban tổ chức';
  static const String venue = 'Cơ sở thi đấu';
  static const String playTime = 'Thời gian thi đấu';
  static const String regDeadline = 'Hạn đăng ký';
  static const String tierTitle = 'Cấp giải';
  static const String purposeTitle = 'Mục đích';
  static const String registrationType = 'Hình thức đăng ký';
  static String teamRange(int? min, int? max) {
    final range = _teamRange(min, max);
    return range == null ? 'số người mỗi đội theo ban tổ chức' : 'đội $range người';
  }
  static const String playersTitle = 'Số người tham gia';
  static String playersCount(int registered, int capacity) =>
      capacity > 0 ? '$registered/$capacity đã đăng ký' : '$registered đã đăng ký';
  static const String formatTitle = 'Thể thức thi đấu';
  static String formatLabel(String code) => switch (code.toUpperCase().replaceAll('-', '_')) {
        'SINGLE_ELIMINATION' || 'KNOCKOUT' => 'Loại trực tiếp',
        'ROUND_ROBIN' => 'Vòng tròn',
        'GROUP_STAGE_KNOCKOUT' || 'GROUP_KNOCKOUT' || 'GROUP_STAGE' => 'Vòng bảng + loại trực tiếp',
        '' => '—',
        _ => code,
      };
  static const String eloTitle = 'Điều kiện Elo';
  static String eloCondition(int? min, int? max, int? matches) => [
        if (min != null) 'từ $min',
        if (max != null) 'đến $max',
        if (matches != null) 'ít nhất $matches trận giải',
      ].join(', ');
  static const String notAnnounced = 'Chưa công bố';
  static const String prizesNote = '(Ban tổ chức tự trao ngoài hệ thống)';
  static const String noPrizes = 'Không có giải thưởng.';
  static const String introTitle = 'Giới thiệu giải';
  static const String scheduleTitle = 'Lịch các trận';
  static const String noSchedule = 'Chưa có trận nào được xếp sân.';
  static const String registerSection = 'Đăng ký tham gia';
  static const String attended = 'Đã điểm danh';
  static const String bracket = 'Sơ đồ thi đấu';
  static const String bracketEmpty = 'Chưa bốc thăm. Sơ đồ sẽ hiện khi ban tổ chức xếp cặp.';
  static const String matchesTab = 'Các trận';
  static const String standingsTab = 'Bảng xếp hạng';
  static String groupHeading(String group) => group.toLowerCase().startsWith('bảng') ? group : 'Bảng $group';
  static const String standingName = 'Đội / VĐV';
  static const String standingPlayed = 'Tr';
  static const String standingRecord = 'T-H-B';
  static const String standingDiff = 'HS';
  static const String standingPoints = 'Đ';

  // Cấp độ / mục đích / lời mời giải nội bộ
  static const String inviteOnlyNote = 'Giải nội bộ: chỉ tham gia được qua lời mời của Ban tổ chức.';
  static const String invitationsTitle = 'Lời mời tham gia giải';
  static String invitationsBanner(int n) => 'Bạn có $n lời mời tham gia giải';
  static const String noInvitations = 'Chưa có lời mời nào';
  static String invitedBy(String name) => 'Ban tổ chức: $name';
  static String invitedTeam(String team) => 'Mời đội: $team';
  static String entryFeeLabel(String fee) => 'Lệ phí: $fee';
  static const String free = 'Miễn phí';
  static const String acceptInvite = 'Nhận lời';
  static const String declineInvite = 'Từ chối';
  static const String confirmAcceptTitle = 'Nhận lời tham gia giải?';
  static String confirmAcceptMessage(String fee) => 'Nhận lời là đăng ký chính thức. Lệ phí $fee sẽ được tạm giữ trong ví của bạn.';
  static const String acceptedInvite = 'Đã nhận lời, bạn đã được đăng ký vào giải';

  // Nhận xét trình độ sau trận giải
  static const String feedbackButton = 'Nhận xét trình độ';
  static const String feedbackTitle = 'Nhận Xét Trình Độ';
  static const String feedbackNote =
      'Trình độ thực tế so với Elo hiện tại của từng người (trong 72 giờ sau trận, không bắt buộc). '
      '3 người cùng nhận xét lệch một phía thì Elo người đó được điều chỉnh.';
  static const String feedbackNoPlayers = 'Không tìm thấy người cùng trận để nhận xét.';
  static const String teammate = 'Đồng đội';
  static const String feedbackSend = 'GỬI NHẬN XÉT';
  static const String feedbackSent = 'Đã gửi nhận xét trình độ';
  static const String declinedInvite = 'Đã từ chối lời mời';
  static const String ticket = 'Vé QR';
  static const String withdraw = 'Rút đăng ký';
  static const String checkedIn = 'Đã check-in';

  // Đăng ký
  static const String registerTitle = 'Đăng Ký Giải';
  static const String entryFee = 'Lệ phí';
  static const String walletBalance = 'Số dư ví';
  static const String feeNote = 'Lệ phí được tạm giữ trong ví cho tới khi giải kết thúc. '
      'Rút trước hạn đăng ký được hoàn 100%, sau hạn không hoàn.';
  static const String randomDoublesNote = 'Bạn đăng ký cá nhân, ban tổ chức sẽ ghép đôi sau khi hết hạn đăng ký.';
  static const String chooseTeam = 'Chọn đội';
  static String teamSizeRequired(int? min, int? max) {
    final range = _teamRange(min, max);
    return range == null
        ? 'Ban tổ chức chưa ghi số người mỗi đội; hệ thống sẽ kiểm tra khi bạn đăng ký.'
        : 'Đội cần $range thành viên đã nhận lời mời.';
  }
  static const String noEligibleTeam = 'Bạn chưa có đội phù hợp.';
  static const String createTeam = 'Tạo đội mới';
  static String teamSizeInvalid(int count) => '$count thành viên (không đủ điều kiện)';
  static const String confirmRegister = 'XÁC NHẬN ĐĂNG KÝ';
  static const String notEnoughBalance = 'Số dư không đủ để trả lệ phí.';
  static const String topUp = 'Nạp Điểm';
  static const String registerSuccess = 'Đăng ký thành công!';

  // Rút
  static const String withdrawTitle = 'Rút đăng ký?';
  static String withdrawRefund(int amount) =>
      'Lệ phí ${Formatters.vnd(amount)} được hoàn 100% về Ví điểm của người đã trả. Giải đội: cả đội sẽ bị rút.';
  static const String withdrawNoRefund = 'Đã quá hạn đăng ký nên lệ phí KHÔNG được hoàn. Giải đội: cả đội sẽ bị rút.';
  static const String withdrawConfirm = 'Rút';
  static const String back = 'Quay lại';
  static const String withdrawn = 'Đã rút đăng ký';

  // Vé
  static const String ticketTitle = 'Vé Check-in Giải';
  static const String ticketHint = 'Đưa mã này cho chủ sân quét khi đến thi đấu. Mỗi thành viên có một mã riêng.';

  // Lịch đấu
  static String versus(String a, String b) => '$a  vs  $b';
  static String winner(String name) => 'Thắng: $name';

  static const String loadError = 'Không tải được dữ liệu. Vui lòng thử lại.';
  static const String retry = 'Thử lại';
}
