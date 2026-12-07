import '../core/constants/vietnam_cities.dart';
import '../core/utils/geo_utils.dart';
import '../models/geo_point.dart';
import 'app_repositories.dart';

/// Thành phố gần [point] nhất trong danh sách hỗ trợ.
City nearestCity(GeoPoint point) => VietnamCities.all.reduce(
  (a, b) =>
      GeoUtils.distanceKm(point, a.center) <=
          GeoUtils.distanceKm(point, b.center)
      ? a
      : b,
);

/// Thành phố mặc định để xem / tạo kèo: gần vị trí trong khảo sát người chơi nhất;
/// chưa có vị trí hoặc không tải được khảo sát thì dùng TP.HCM.
Future<City> loadPreferredCity() async {
  try {
    final survey = await AppRepositories.playerProfile.getSurvey();
    if (survey.hasLocation) {
      return nearestCity(GeoPoint(survey.latitude!, survey.longitude!));
    }
  } catch (_) {
    // Không bắt buộc: lỗi thì dùng mặc định.
  }
  return VietnamCities.hoChiMinh;
}
