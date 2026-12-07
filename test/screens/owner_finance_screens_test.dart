import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/strings/owner_finance_strings.dart';
import 'package:test1/core/strings/owner_strings.dart';
import 'package:test1/core/utils/formatters.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/mock/mock_auth_repository.dart';
import 'package:test1/data/mock/mock_owner_repository.dart';
import 'package:test1/data/mock/mock_wallet_repository.dart';
import 'package:test1/models/app_user.dart';
import 'package:test1/screens/owner/owner_account_screen.dart';
import 'package:test1/screens/owner/owner_finance_screen.dart';

void main() {
  late AppUser owner;
  late MockWalletRepository wallet;

  // Dữ liệu cố định ở 15/10/2026: phí tháng 9 (hạn 07/10) chưa trả -> quá hạn.
  final fixedNow = DateTime(2026, 10, 15, 15, 0);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final auth = MockAuthRepository(latency: Duration.zero);
    AppRepositories.auth = auth;
    wallet = MockWalletRepository(
      latency: Duration.zero,
      keyPrefix: MockOwnerRepository.ownerWalletPrefix,
      initialBalance: 3200000,
    );
    AppRepositories.ownerWallet = wallet;
    AppRepositories.owner = MockOwnerRepository(latency: Duration.zero, now: () => fixedNow, wallet: wallet);
    owner = await auth.login('owner@sportnexus.vn', 'Owner@123');
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1600, 4000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pumpAndSettle();
  }

  testWidgets('Doanh thu & Ví như Web: số dư, thu nhập trong kỳ 7/30/90 ngày, theo cơ sở (không có phí duy trì)', (tester) async {
    await pump(tester, OwnerFinanceScreen(now: () => fixedNow));
    expect(find.text(OwnerFinanceStrings.walletBalance), findsOneWidget);
    expect(find.text(OwnerFinanceStrings.pendingBooking), findsOneWidget);
    expect(find.text(OwnerFinanceStrings.netIncome(30)), findsOneWidget);
    expect(find.text(OwnerFinanceStrings.platformFees(30)), findsOneWidget);
    expect(find.text(OwnerFinanceStrings.breakdownTitle), findsOneWidget);
    expect(find.text(OwnerFinanceStrings.byFacilityTitle), findsOneWidget);
    expect(find.text(OwnerFinanceStrings.estimatedFee), findsNothing);

    final today = DateTime(fixedNow.year, fixedNow.month, fixedNow.day);
    final e30 = (await tester.runAsync(
        () => AppRepositories.owner.getEarnings(from: today.subtract(const Duration(days: 29)), to: today)))!;
    expect(e30.netIncome, greaterThan(0));
    expect(find.text(Formatters.vnd(e30.netIncome)), findsWidgets);
    for (final f in e30.byFacility) {
      expect(find.text(f.facilityName), findsOneWidget);
    }

    await tester.tap(find.text(OwnerFinanceStrings.periodDays(90)));
    await tester.pumpAndSettle();
    expect(find.text(OwnerFinanceStrings.netIncome(90)), findsOneWidget);
    final e90 = (await tester.runAsync(
        () => AppRepositories.owner.getEarnings(from: today.subtract(const Duration(days: 89)), to: today)))!;
    expect(e90.netIncome, greaterThanOrEqualTo(e30.netIncome));
    expect(find.text(Formatters.vnd(e90.netIncome)), findsWidgets);
  });

  testWidgets('không có phí duy trì: không cảnh báo nợ phí, rút tiền không bị chặn vì phí', (tester) async {
    await pump(tester, const OwnerFinanceScreen());
    expect(find.textContaining('quá hạn'), findsNothing);
    await tester.tap(find.text(OwnerFinanceStrings.withdraw));
    await tester.pumpAndSettle();
    expect(find.text(OwnerFinanceStrings.withdrawBlocked), findsNothing);
  });

  testWidgets('tab Tài khoản mở được Doanh thu & Ví, không còn mục Phí duy trì', (tester) async {
    await pump(tester, OwnerAccountScreen(user: owner));
    await tester.tap(find.text(OwnerStrings.menuRevenue));
    await tester.pumpAndSettle();
    expect(find.text(OwnerFinanceStrings.title), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(OwnerStrings.menuListingFee), findsNothing);
  });
}
