/// Chuỗi cho khối "Sân trống trong giờ rảnh của bạn" ở Trang chủ (theo Web).
class HomeRecommendStrings {
  HomeRecommendStrings._();

  static const String title = 'Sân trống trong giờ rảnh của bạn';
  static const String findOther = 'Tìm sân khác';
  static const String book = 'Đặt ca';
  static const String sportUnsupported = 'Môn này chưa đặt được trên app.';
  static const String holdError = 'Không giữ được ca này. Vui lòng thử lại.';

  // Đơn chia tiền đang chờ góp (như Web).
  static const String splitTitle = 'Đơn chia tiền đang chờ góp';
  static const String openSplit = 'Xem / góp';

  // Kèo phù hợp với bạn (GET /lfgs/recommended, tối đa 3 kèo); "Tất cả" mở tab Ghép trận.
  static const String lfgTitle = 'Kèo phù hợp với bạn';

  // Giải đấu hợp với bạn (GET /recommendations/tournaments, tối đa 4 giải).
  static const String tournamentTitle = 'Giải đấu hợp với bạn';
  static const String viewTournament = 'Xem giải';
  static String registrationDeadline(String date) => 'Hạn đăng ký $date';

  // Trận sắp diễn ra: đơn đặt sân sắp tới gần nhất của mình (như Web: GET /bookings/upcoming).
  static const String upcomingTitle = 'Trận sắp diễn ra';
  static const String noUpcoming = 'Bạn chưa có trận nào sắp tới.';
  static const String findCourt = 'Tìm sân';
  static const String openTicket = 'MỞ VÉ QR CHECK-IN';
  static const String live = 'Đang diễn ra';
  static String startsInMinutes(int m) => 'Bắt đầu sau $m phút';
  static String startsInHours(int h) => 'Bắt đầu sau $h giờ';
  static String startsInDays(int d) => 'Còn $d ngày';
  static const String today = 'Hôm nay';
  static const String tomorrow = 'Ngày mai';
  static String moreUpcoming(int n) => '+$n trận sắp tới khác';

  // Banner giới thiệu (không hứa ưu đãi: khuyến mãi thật nằm ở Voucher / khuyến mãi của sân)
  static const String bannerBookTag = 'ĐẶT SÂN';
  static const String bannerBookTitle = 'Tìm sân trống gần bạn, đặt trong vài bước';
  static const String bannerLfgTag = 'GHÉP TRẬN';
  static const String bannerLfgTitle = 'Thiếu người? Vào kèo hoặc tạo kèo mới';
  static const String bannerTournamentTag = 'GIẢI ĐẤU';
  static const String bannerTournamentTitle = 'Tham gia giải phong trào, leo hạng Elo';

  static const String signIn = 'Đăng nhập';
  static const String openAccount = 'Tài khoản';
  static const String lfgNeedPlayers = 'Kèo đang thiếu người';
  static String lfgNeedPlayersIn(String city) => 'Kèo đang thiếu người • $city';
}
