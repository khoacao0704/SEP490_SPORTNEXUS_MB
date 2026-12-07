import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/mock/mock_auth_repository.dart';
import 'package:test1/main.dart'; // Ensure package name matches your pubspec
import 'package:test1/widgets/common/app_logo.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    // Không gọi server thật trong test.
    AppRepositories.auth = MockAuthRepository(latency: Duration.zero);

    // Build our app and trigger a frame.
    await tester.pumpWidget(const SportNexusApp());

    // Màn mở app hiện logo SportNexus (ảnh đã gồm chữ).
    expect(find.byType(AppLogo), findsOneWidget);

    // Cho SplashScreen chạy hết thời gian chờ để không còn Timer treo khi test kết thúc.
    await tester.pump(const Duration(seconds: 1));
  });
}
