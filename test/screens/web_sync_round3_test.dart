import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/strings/lfg_strings.dart';
import 'package:test1/core/strings/split_payment_strings.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/mock/mock_auth_repository.dart';
import 'package:test1/data/mock/mock_booking_repository.dart';
import 'package:test1/data/mock/mock_facility_repository.dart';
import 'package:test1/data/mock/mock_lfg_repository.dart';
import 'package:test1/data/mock/mock_player_profile_repository.dart';
import 'package:test1/data/mock/mock_review_repository.dart';
import 'package:test1/data/mock/mock_wallet_repository.dart';
import 'package:test1/data/repositories/booking_repository.dart';
import 'package:test1/models/booking.dart';
import 'package:test1/models/lfg_match.dart';
import 'package:test1/screens/lfg/create_lfg_match_screen.dart';
import 'package:test1/screens/lfg/lfg_match_detail_screen.dart';

import '../helpers/layout_check.dart';

/// Tra SĐT như BE (/api/accounts/lookup): 0901111111 = bạn, 0901234567 = chính tài khoản đang đăng nhập.
class _LookupBookings extends MockBookingRepository {
  _LookupBookings({required super.facility}) : super(latency: Duration.zero);

  @override
  Future<PlayerLookup> findPlayerByPhone(String phone) async => switch (phone) {
        '0901111111' => const PlayerLookup(id: 'u-a', fullName: 'Nguyễn An', phoneMasked: '******1111'),
        '0901234567' => const PlayerLookup(id: 'u-player-001', fullName: 'Khoa Cao', phoneMasked: '******4567'),
        _ => throw const BookingException(SplitPaymentStrings.playerNotFound),
      };
}

/// Vòng đối chiếu web 08/12/2026: người đi cùng khi tạo kèo + tìm cơ sở theo tên.
void main() {
  late MockLfgRepository lfg;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final wallet = MockWalletRepository(latency: Duration.zero);
    final review = MockReviewRepository(latency: Duration.zero);
    final facility = MockFacilityRepository(latency: Duration.zero);
    lfg = MockLfgRepository(latency: Duration.zero, wallet: wallet, review: review);
    AppRepositories.wallet = wallet;
    AppRepositories.paymentWallet = AppRepositories.bookingWallet = wallet;
    AppRepositories.review = review;
    AppRepositories.lfg = lfg;
    AppRepositories.playerProfile = MockPlayerProfileRepository();
    AppRepositories.auth = MockAuthRepository(latency: Duration.zero);
    AppRepositories.facility = AppRepositories.lfgFacility = facility;
    AppRepositories.booking = _LookupBookings(facility: facility);
    await MockAuthRepository(latency: Duration.zero).login('player@sportnexus.vn', 'Player@123');
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 6000); // cao để thấy cả lưới ca bên dưới mục người đi cùng
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: CreateLfgMatchScreen()));
    await tester.pumpAndSettle();
  }

  Finder phoneField() => find.widgetWithText(TextField, SplitPaymentStrings.invitePhoneHint);

  Future<void> addPhone(WidgetTester tester, String phone) async {
    await tester.enterText(phoneField(), phone);
    await tester.tap(find.text(SplitPaymentStrings.inviteAdd));
    await tester.pumpAndSettle();
  }

  testWidgets('người đi cùng: chặn chính mình / trùng, tóm tắt số suất, đổi thể thức nhỏ thì cắt bớt, tạo kèo có người đi cùng',
      (tester) async {
    await pump(tester);
    // Cầu lông mặc định Ghép 4.
    expect(find.text(LfgStrings.companionsTitle), findsOneWidget);
    expect(find.text(LfgStrings.companionsSummary(4, 1, 3)), findsOneWidget);

    await addPhone(tester, '0901234567');
    expect(find.text(LfgStrings.companionIsSelf), findsOneWidget);

    await addPhone(tester, '0901111111');
    expect(find.text('Nguyễn An · ******1111'), findsOneWidget);
    expect(find.text(LfgStrings.companionsSummary(4, 2, 2)), findsOneWidget);
    expect(find.text(LfgStrings.companionsPay(1)), findsOneWidget);

    await addPhone(tester, '0901111111');
    expect(find.text(LfgStrings.companionDuplicate), findsOneWidget);

    // Ghép 2: không mang người đi cùng được → danh sách bị cắt.
    await tester.tap(find.text(LfgFormat.singles.label));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn An · ******1111'), findsNothing);
    expect(find.text(LfgStrings.companionsSummary(2, 1, 1)), findsOneWidget);
    expect(find.text(LfgStrings.companionLimit(0)), findsOneWidget);
    expect(phoneField(), findsNothing);

    // Quay lại Ghép 4, thêm bạn, chọn sân + ca rồi tạo kèo.
    await tester.tap(find.text(LfgFormat.doubles.label));
    await tester.pumpAndSettle();
    await addPhone(tester, '0901111111');
    await tester.tap(find.text('Sân Cầu Lông Thiên Triều'));
    await tester.pumpAndSettle();
    final days = find.descendant(of: find.byType(ListView).at(1), matching: find.byType(GestureDetector));
    await tester.tap(days.last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(' - ').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Giá dự kiến mỗi người'), findsOneWidget);

    await tester.tap(find.text(LfgStrings.continueToPay));
    await tester.pumpAndSettle();
    await tester.tap(find.text(LfgStrings.confirmPay));
    await tester.pumpAndSettle();
    expect(find.byType(LfgMatchDetailScreen), findsOneWidget);

    final mine = await tester.runAsync(() => lfg.getMyMatches());
    final created = mine!.firstWhere((m) => m.facilityName == 'Sân Cầu Lông Thiên Triều' && m.members.any((p) => p.userId == 'u-a'));
    expect(created.members.length, 2); // chủ kèo + người đi cùng
    expect(created.slotsLeft, 2);
  });

  testWidgets('tìm cơ sở theo tên: lọc ngay, báo số cơ sở, không có thì báo không tìm thấy', (tester) async {
    await pump(tester);
    final search = find.widgetWithText(TextField, LfgStrings.facilitySearchHint);

    await tester.enterText(search, 'Thiên Triều');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Sân Cầu Lông Thiên Triều'), findsOneWidget);
    expect(find.textContaining('Tìm thấy'), findsOneWidget);
    expect(find.text(LfgStrings.allDistricts), findsNothing); // đang tìm thì bỏ bộ lọc khu vực

    await tester.enterText(search, 'zzzz');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text(LfgStrings.facilitySearchEmpty('zzzz')), findsOneWidget);
  });

  testWidgets('bố cục Tạo kèo có người đi cùng: không tràn chữ ở mọi cỡ màn', (tester) async {
    await expectNoOverflow(
      tester,
      'Tạo kèo + người đi cùng',
      () => const CreateLfgMatchScreen(),
      interact: (tester) async {
        await tester.enterText(phoneField(), '0901111111');
        await tester.tap(find.text(SplitPaymentStrings.inviteAdd));
        await tester.pumpAndSettle();
      },
    );
  });
}
