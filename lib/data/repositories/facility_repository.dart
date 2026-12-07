import '../../models/court_type.dart';
import '../../models/facility.dart';
import '../../models/facility_search.dart';
import '../../models/sport.dart';
import '../../models/time_slot.dart';

/// Lỗi nghiệp vụ khi tìm sân / giữ chỗ; [message] sẵn sàng để hiển thị.
class FacilityException implements Exception {
  final String message;

  const FacilityException(this.message);

  @override
  String toString() => 'FacilityException: $message';
}

abstract class FacilityRepository {
  /// false: không lọc được theo tỉnh/quận (UI ẩn bộ lọc khu vực, [getDistricts] trả rỗng).
  bool get supportsAreaFilter;

  /// false: không lọc / tạo kèo theo loại sân (sân 5/7/11, 3x3/5x5...) được — UI ẩn chọn loại sân ở LFG.
  /// Chi tiết cơ sở vẫn hiện chọn loại sân khi cơ sở có sân đã phân loại ([Facility.offerings]).
  bool get supportsCourtTypes;

  /// Tìm sân (trang đầu, tối đa vài chục cơ sở) — dùng cho các màn chọn nhanh như tạo kèo LFG.
  Future<List<FacilitySearchResult>> searchFacilities(FacilitySearchQuery query);

  /// Tìm sân theo trang [page] (bắt đầu từ 1) cho màn Tìm sân: kéo xuống cuối thì tải trang sau.
  Future<FacilitySearchPage> searchFacilitiesPage(FacilitySearchQuery query, {int page = 1});

  /// Danh mục tiện ích cho bộ lọc tìm sân.
  Future<List<Amenity>> getAmenities();

  /// Các quận/huyện trong [city] đang có cơ sở hoạt động (dùng cho bộ lọc).
  Future<List<String>> getDistricts(String city);

  Future<Facility> getFacility(String facilityId);

  /// Các khung giờ chủ sân đã cấu hình cho loại sân [courtType] của [sport] trong ngày [date],
  /// trên TỪNG sân con (sắp theo sân rồi theo giờ), kèm trạng thái còn trống.
  /// Bỏ trống [courtType] thì dùng loại sân rẻ nhất của môn.
  Future<List<TimeSlot>> getTimeSlots(String facilityId, Sport sport, DateTime date, {CourtType? courtType});

  /// Giữ đúng sân con của mỗi khung giờ trong [slots] để thanh toán.
  /// Giữ theo kiểu "tất cả hoặc không": chỉ cần 1 khung vừa có người đặt / đã bắt đầu
  /// thì không giữ khung nào và ném [FacilityException] nêu rõ khung đó.
  /// [reserve]: đặt sân (như Web) — khóa ca trên server ~5 phút (POST /bookings/hold), người khác không đặt được.
  /// Không [reserve] (tạo kèo LFG): chỉ kiểm tra và đếm giờ trên máy.
  Future<SlotHold> holdSlots(List<TimeSlot> slots, {bool reserve = false, bool isRecurring = false});

  /// Gửi lại lượt giữ khi đổi voucher / người chia tiền (BE tính lại số người giữ phải trả, gia hạn ~5 phút).
  /// Lượt giữ không khóa trên server thì trả lại nguyên [hold].
  Future<SlotHold> renewHold(
    SlotHold hold, {
    List<String> participantIds = const [],
    String? voucherId,
    bool isRecurring = false,
  });

  /// Nhả toàn bộ chỗ đang giữ của [holdId] (người dùng quay lại hoặc hết giờ).
  Future<void> releaseHold(String holdId);

  /// Chuyển chỗ đang giữ sang một lượt giữ mới tới [until] (vd. chờ nhóm chia Điểm 30 phút,
  /// hoặc giữ hẳn khi đặt thành công). Có [slotIds] thì chỉ chuyển các khung đó (mỗi khung một lượt đặt),
  /// các khung còn lại vẫn ở lượt giữ cũ. Các khung đã chuyển không bị ảnh hưởng khi nhả [holdId].
  Future<SlotHold> transferHold(String holdId, {required DateTime until, List<String>? slotIds});
}
