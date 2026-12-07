import 'facility.dart';
import 'geo_point.dart';
import 'sport.dart';

enum FacilitySort { distance, priceLowToHigh, priceHighToLow, rating, newest }

class FacilitySearchQuery {
  final String city;
  final String? district;
  final Sport? sport;
  final String keyword;
  final FacilitySort sort;

  /// Vị trí GPS thật của người dùng; `null` thì không tính khoảng cách.
  final GeoPoint? userLocation;

  /// Khoảng giá (giá mặc định một ca của sân con): cơ sở có ít nhất một sân con giá nằm trong khoảng.
  /// `null` = không giới hạn.
  final int? minPrice;
  final int? maxPrice;

  /// Số sao tối thiểu (1–5); `null` = không lọc.
  final double? minRating;

  /// Cơ sở phải có ĐỦ các tiện ích này ([Amenity.id]).
  final Set<String> amenityIds;

  /// Lọc cơ sở còn ca trống trong ngày [date], khung giờ [fromMinutes]–[toMinutes] (phút tính từ 0:00) — như Web.
  /// `null` = không lọc theo giờ (chỉ cần một trong hai mốc).
  final DateTime? date;
  final int? fromMinutes;
  final int? toMinutes;

  bool get hasTimeFilter => fromMinutes != null || toMinutes != null;

  const FacilitySearchQuery({
    required this.city,
    this.district,
    this.sport,
    this.keyword = '',
    this.sort = FacilitySort.distance,
    this.userLocation,
    this.minPrice,
    this.maxPrice,
    this.minRating,
    this.amenityIds = const {},
    this.date,
    this.fromMinutes,
    this.toMinutes,
  });
}

class FacilitySearchResult {
  final Facility facility;

  /// Khoảng cách từ vị trí người dùng (km); `null` khi không có GPS.
  final double? distanceKm;

  /// Số ca còn trống trong khung giờ đang lọc; `null` khi không lọc theo giờ.
  final int? availableSlotCount;

  const FacilitySearchResult({required this.facility, this.distanceKm, this.availableSlotCount});
}

/// Một trang kết quả tìm sân; [hasMore] = còn trang sau (kéo xuống cuối danh sách thì tải tiếp).
class FacilitySearchPage {
  final List<FacilitySearchResult> items;
  final bool hasMore;

  /// Tổng số cơ sở khớp bộ lọc (mọi trang).
  final int total;

  const FacilitySearchPage({required this.items, required this.hasMore, required this.total});
}
