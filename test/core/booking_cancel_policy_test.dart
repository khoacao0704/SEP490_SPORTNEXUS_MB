import 'package:flutter_test/flutter_test.dart';
import 'package:test1/core/constants/booking_rules.dart';

/// Luật hoàn khi hủy đặt sân theo Web (chốt 04/12/2026): còn từ 48 giờ hoàn 100%, dưới 48 giờ 0%.
void main() {
  group('bậc hoàn theo thời gian còn lại', () {
    test('từ 48 giờ 100% (đúng mốc vẫn được), dưới 48 giờ 0%', () {
      int p(Duration d) => BookingCancelPolicy.refundPercent(d);
      expect(p(const Duration(days: 10)), 100);
      expect(p(const Duration(days: 3)), 100);
      expect(p(const Duration(hours: 48)), 100);
      expect(p(const Duration(hours: 47, minutes: 59)), 0);
      expect(p(Duration.zero), 0);
    });

    test('bậc đang áp kèm hạn: hủy trước mốc 48 giờ được 100%; dưới 48 giờ thì không còn bậc', () {
      final start = DateTime(2030, 1, 20, 18);
      final t1 = BookingCancelPolicy.currentTier(start, DateTime(2030, 1, 10))!;
      expect((t1.percent, t1.until), (100, DateTime(2030, 1, 18, 18)));
      final t2 = BookingCancelPolicy.currentTier(start, DateTime(2030, 1, 18, 18))!;
      expect((t2.percent, t2.until), (100, DateTime(2030, 1, 18, 18)));
      expect(BookingCancelPolicy.currentTier(start, DateTime(2030, 1, 19)), isNull);
    });
  });

  group('số tiền hoàn', () {
    test('làm tròn tới Điểm như .NET Math.Round (.5 về số chẵn)', () {
      expect(BookingCancelPolicy.refund(168000, 80), 134400);
      expect(BookingCancelPolicy.refund(100001, 50), 50000); // 50000.5 → 50000 (chẵn)
      expect(BookingCancelPolicy.refund(100003, 50), 50002); // 50001.5 → 50002 (chẵn)
      expect(BookingCancelPolicy.refund(99999, 80), 79999); // 79999.2
      expect(BookingCancelPolicy.refund(120000, 100), 120000);
      expect(BookingCancelPolicy.refund(120000, 0), 0);
    });

    test('chia tiền đã đủ góp: chia theo tỷ lệ phần đã góp, người cuối nhận phần còn lại', () {
      expect(BookingCancelPolicy.split(80000, [50000, 50000]), [40000, 40000]);
      final shares = BookingCancelPolicy.split(10001, [1, 1, 1]);
      expect(shares.reduce((a, b) => a + b), 10001);
      expect(shares, [3334, 3334, 3333]);
      expect(BookingCancelPolicy.split(0, [50000, 50000]), [0, 0]);
    });
  });
}
