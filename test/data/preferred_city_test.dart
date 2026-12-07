import 'package:flutter_test/flutter_test.dart';
import 'package:test1/core/constants/vietnam_cities.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/preferred_city.dart';
import 'package:test1/data/repositories/player_profile_repository.dart';
import 'package:test1/models/player_survey.dart';

class _FakeProfile implements PlayerProfileRepository {
  final PlayerSurvey? survey;

  _FakeProfile(this.survey);

  @override
  Future<PlayerSurvey> getSurvey() async {
    final s = survey;
    if (s == null) throw Exception('mạng lỗi');
    return s;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('thành phố mặc định: gần vị trí khảo sát nhất; không có vị trí / lỗi thì TP.HCM', () async {
    AppRepositories.playerProfile = _FakeProfile(
      const PlayerSurvey(latitude: 21.03, longitude: 105.80),
    );
    expect((await loadPreferredCity()).name, 'Hà Nội');

    AppRepositories.playerProfile = _FakeProfile(
      const PlayerSurvey(latitude: 16.07, longitude: 108.22),
    );
    expect((await loadPreferredCity()).name, 'Đà Nẵng');

    AppRepositories.playerProfile = _FakeProfile(const PlayerSurvey());
    expect(await loadPreferredCity(), VietnamCities.hoChiMinh);

    AppRepositories.playerProfile = _FakeProfile(null);
    expect(await loadPreferredCity(), VietnamCities.hoChiMinh);
  });
}
