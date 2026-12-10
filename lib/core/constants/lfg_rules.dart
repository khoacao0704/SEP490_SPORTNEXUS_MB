/// Quy tắc ghép trận LFG đã chốt.
class LfgRules {
  LfgRules._();

  /// Kèo phải đủ người (chốt) trước giờ bắt đầu ít nhất chừng này; quá mốc mà thiếu người thì hủy và hoàn 100%.
  static const Duration fillDeadlineBeforeStart = Duration(hours: 48);

  // Rời / hủy kèo THEO WEB (lfgPolicy.js, user chốt 04/12/2026). Số thật luôn theo BE trả.

  /// Bậc hoàn theo thời gian còn lại tới giờ chơi (còn đúng mốc vẫn được bậc cao): áp cho người rời kèo và cho
  /// tiền sân của chủ kèo khi hủy kèo. Dưới 48 giờ: 0%. Phần người rời không được hoàn chuyển cho chủ kèo.
  static const List<(Duration, int)> refundTiers = [
    (Duration(days: 7), 100),
    (Duration(days: 3), 80),
    (Duration(hours: 48), 50),
  ];

  /// % hoàn khi còn [left] tới giờ chơi.
  static int refundPercent(Duration left) {
    for (final (min, percent) in refundTiers) {
      if (left >= min) return percent;
    }
    return 0;
  }

  /// Chủ kèo hủy kèo: bị trừ chừng này Fair Play; người tham gia được hoàn 100% và nhận mã giảm giá [hostCancelVoucherPercent]%.
  static const int hostCancelFairPlay = 10;
  static const int hostCancelVoucherPercent = 5;

  /// Rời kèo dưới 48 giờ trước giờ chơi: không hoàn (cọc chuyển cho chủ kèo) và bị trừ chừng này Fair Play.
  static const int lateLeaveFairPlay = 10;

  /// Chỉ được tạo kèo cho khung giờ bắt đầu trong vòng chừng này kể từ bây giờ.
  static const Duration maxCreateAhead = Duration(days: 5);

  /// Thời gian giữ chỗ khi Flash Claim / tạo kèo trong lúc thanh toán.
  static const Duration claimHold = Duration(minutes: 10);

  /// Khung giờ được phép tạo kèo: bắt đầu sau 48 giờ và trong vòng 5 ngày tới.
  static bool canCreateFor(DateTime start, DateTime now) =>
      !start.isBefore(now.add(fillDeadlineBeforeStart)) && !start.isAfter(now.add(maxCreateAhead));

  /// Cọc mỗi chỗ = giá sân chia đều số chỗ (ghép 4: 1/4, ghép 2 / team vs team: 1/2), làm tròn lên 1.000đ.
  static int depositPerSlot(int courtPrice, int totalSlots) => ((courtPrice / totalSlots) / 1000).ceil() * 1000;

  // Người đi cùng khi tạo kèo cá nhân (như Web 08/12/2026, BE friendIds + friendPayMode PAYER).

  /// Tối đa người đi cùng = tổng người của thể thức − 2: luôn còn ít nhất 1 suất tìm người lạ (Web).
  static int maxCompanions(int totalSlots) => totalSlots - 2 < 0 ? 0 : totalSlots - 2;

  /// Số suất cần tìm (người lạ) gửi BE = tổng người − chủ kèo − người đi cùng.
  static int slotsToFind(int totalSlots, int companions) => totalSlots - 1 - companions;

  /// Giá dự kiến mỗi người như BE: giá sân ÷ tổng người (chủ kèo + đi cùng + người lạ), làm tròn xuống.
  static int pricePerPerson(int courtPrice, int totalSlots) => totalSlots <= 0 ? courtPrice : courtPrice ~/ totalSlots;
}
