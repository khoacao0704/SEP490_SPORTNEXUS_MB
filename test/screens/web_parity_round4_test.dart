import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/strings/identity_strings.dart';
import 'package:test1/core/strings/owner_dashboard_strings.dart';
import 'package:test1/core/strings/owner_facility_strings.dart';
import 'package:test1/core/strings/owner_finance_strings.dart';
import 'package:test1/core/strings/owner_review_strings.dart';
import 'package:test1/core/strings/owner_shop_strings.dart';
import 'package:test1/core/strings/owner_strings.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/mock/mock_auth_repository.dart';
import 'package:test1/data/mock/mock_identity_repository.dart';
import 'package:test1/data/mock/mock_owner_repository.dart';
import 'package:test1/data/mock/mock_wallet_repository.dart';
import 'package:test1/data/repositories/owner_repository.dart';
import 'package:test1/models/app_user.dart';
import 'package:test1/models/identity_verification.dart';
import 'package:test1/models/owner_complaint.dart';
import 'package:test1/models/owner_dashboard.dart';
import 'package:test1/models/owner_shop.dart';
import 'package:test1/screens/owner/owner_account_screen.dart';
import 'package:test1/screens/owner/owner_complaints_screen.dart';
import 'package:test1/screens/owner/owner_facilities_screen.dart';
import 'package:test1/screens/owner/owner_finance_screen.dart';
import 'package:test1/screens/owner/owner_main_screen.dart';
import 'package:test1/screens/owner/owner_overview_screen.dart';
import 'package:test1/screens/owner/owner_shop_screen.dart';

import '../helpers/layout_check.dart';

/// Vòng đối chiếu web 2 — đợt 4 (B13–B20, phía Chủ sân), chốt 04/12/2026.
void main() {
  late AppUser owner;
  final today = DateTime.now();
  final fixedNow = DateTime(today.year, today.month, today.day, 15);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final auth = MockAuthRepository(latency: Duration.zero);
    AppRepositories.auth = auth;
    final wallet = MockWalletRepository(
      latency: Duration.zero,
      keyPrefix: MockOwnerRepository.ownerWalletPrefix,
      initialBalance: 3200000,
    );
    AppRepositories.ownerWallet = wallet;
    AppRepositories.owner = MockOwnerRepository(latency: Duration.zero, now: () => fixedNow, wallet: wallet);
    AppRepositories.identity = MockIdentityRepository(latency: Duration.zero);
    owner = await auth.login('owner@sportnexus.vn', 'Owner@123');
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1200, 12000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pumpAndSettle();
  }

  Widget overview() => OwnerOverviewScreen(
    ownerName: 'Chủ Sân Demo',
    facilityId: 'f-hcm-thientrieu',
    revision: 0,
    facilitySelector: const Text('Thiên Triều'),
    onChanged: () {},
    onOpenSchedule: () {},
    onOpenFacilities: () {},
  );

  group('B13–B14 hồ sơ Chủ sân, khóa tài khoản', () {
    testWidgets('chưa xác minh chủ sân: tạo cơ sở bị chặn, mở eKYC có Giấy phép kinh doanh', (tester) async {
      await pump(tester, OwnerFacilitiesScreen(onChanged: () {}));
      await tester.tap(find.text(OwnerFacilityStrings.addFacility));
      await tester.pumpAndSettle();
      expect(find.text(OwnerStrings.needVerifyTitle), findsOneWidget);
      expect(find.text(OwnerStrings.needVerifyMessage), findsOneWidget);
      await tester.tap(find.text(OwnerStrings.goVerify));
      await tester.pumpAndSettle();
      expect(find.text(IdentityStrings.ownerTitle), findsOneWidget);
      expect(find.textContaining(IdentityStrings.businessLicense), findsWidgets);
    });

    testWidgets('hồ sơ đang chờ duyệt: chỉ báo chờ, không có nút xác minh', (tester) async {
      AppRepositories.identity = MockIdentityRepository(
        latency: Duration.zero,
        initial: const IdentityVerification(status: IdentityStatus.pending, fullName: 'Chủ Sân Demo'),
      );
      await pump(tester, OwnerFacilitiesScreen(onChanged: () {}));
      await tester.tap(find.text(OwnerFacilityStrings.addFacility));
      await tester.pumpAndSettle();
      expect(find.text(OwnerStrings.needVerifyPending), findsOneWidget);
      expect(find.text(OwnerStrings.goVerify), findsNothing);
    });

    testWidgets('bị Admin khóa: không tạo được cơ sở, hồ sơ có nhãn khóa, thanh đỏ cảnh báo', (tester) async {
      await pump(tester, OwnerFacilitiesScreen(onChanged: () {}, locked: true));
      await tester.tap(find.text(OwnerFacilityStrings.addFacility));
      await tester.pump();
      expect(find.text(OwnerStrings.lockedCannotCreate), findsOneWidget);
      expect(find.text(OwnerStrings.needVerifyTitle), findsNothing);

      final locked = AppUser.fromJson({...owner.toJson(), 'isActive': false});
      expect(locked.isActive, isFalse);
      await pump(tester, OwnerAccountScreen(user: locked));
      expect(find.text(OwnerStrings.accountLocked), findsOneWidget);

      await pump(tester, const Scaffold(bottomNavigationBar: OwnerLockedBanner()));
      expect(find.text(OwnerStrings.lockedBanner), findsOneWidget);
    });
  });

  group('B17 tổng quan: KPI ví / shop + Lý do hủy sân', () {
    test('đọc đủ trường mới của /owner/dashboard; lý do hủy nhiều nhất trước', () {
      final d = OwnerDashboard.fromJson({
        'walletRevenue': 900000,
        'pendingSettlement': 100000,
        'platformFee': 50000,
        'tournamentRentRevenue': 0,
        'shopOrders': 3,
        'cancellationReasons': [
          {
            'reason': 'Sân bảo trì',
            'cancelledBy': 'Owner',
            'count': 1,
            'percent': 25,
            'refundedAmount': 100000,
            'penaltyAmount': 10000,
          },
          {'reason': 'Bận việc', 'cancelledBy': 'CUSTOMER', 'count': 3, 'percent': 75, 'refundedAmount': 240000},
        ],
      });
      expect(d.walletRevenue, 900000);
      expect(d.shopRevenue, isNull, reason: 'BE không trả shopRevenue thì Web ẩn thẻ Shop');
      expect(d.cancellationReasons.map((r) => r.reason), ['Bận việc', 'Sân bảo trì']);
      expect(d.cancellationReasons.last.cancelledBy, 'OWNER');
      expect(d.cancellationReasons.last.penaltyAmount, 10000);
    });

    testWidgets('màn tổng quan có thẻ Thực nhận về ví, Shop tại quầy và bảng Lý do hủy sân', (tester) async {
      await pump(tester, overview());
      expect(find.text(OwnerDashboardStrings.kpiRevenue(30)), findsOneWidget);
      expect(find.text(OwnerDashboardStrings.kpiWallet(30)), findsOneWidget);
      expect(find.text(OwnerDashboardStrings.kpiShop), findsOneWidget);
      expect(find.text(OwnerDashboardStrings.kpiTournamentRent), findsNothing);
      expect(find.text(OwnerDashboardStrings.cancelReasonsTitle), findsOneWidget);
      expect(find.text('Bận việc đột xuất'), findsOneWidget);
      expect(find.text(OwnerDashboardStrings.cancelledBy['CUSTOMER']!), findsWidgets);
    });
  });

  group('B19 hạn giải trình khiếu nại 48 giờ', () {
    OwnerComplaint complaint({ComplaintStatus status = ComplaintStatus.pending, DateTime? deadline, bool overdue = false}) =>
        OwnerComplaint(
          id: 'x',
          status: status,
          reporterName: 'Khách',
          facilityName: 'Sân',
          createdAt: DateTime(2026, 12, 1),
          ownerResponseDeadline: deadline,
          isOwnerResponseOverdue: overdue,
        );
    final now = DateTime(2026, 12, 4, 10);

    test('còn giờ làm tròn lên; quá hạn theo cờ BE; hết chờ / không có hạn thì không nhắc', () {
      expect(complaint(deadline: now.add(const Duration(hours: 20, minutes: 10))).deadlineAt(now), (false, 21));
      expect(complaint(overdue: true).deadlineAt(now), (true, 0));
      expect(complaint(deadline: now.subtract(const Duration(minutes: 1))).deadlineAt(now), isNull);
      expect(complaint().deadlineAt(now), isNull);
      expect(
        complaint(status: ComplaintStatus.ownerResponded, deadline: now.add(const Duration(hours: 5))).deadlineAt(now),
        isNull,
      );
      final parsed = OwnerComplaint.fromJson({
        'id': 'r1',
        'status': 'Pending',
        'createdAt': '2026-12-03T00:00:00Z',
        'ownerResponseDeadline': '2026-12-05T00:00:00Z',
        'isOwnerResponseOverdue': false,
      });
      expect(parsed.ownerResponseDeadline, isNotNull);
    });

    testWidgets('danh sách khiếu nại hiện "Còn N giờ để phản hồi" cho đơn chờ giải trình', (tester) async {
      AppRepositories.owner = MockOwnerRepository(latency: Duration.zero);
      await pump(tester, const OwnerComplaintsScreen());
      expect(find.textContaining('giờ để phản hồi'), findsNWidgets(2));
      await tester.tap(find.text(OwnerComplaintStrings.handle).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Hạn phản hồi:'), findsOneWidget);
    });
  });

  group('B20 shop: lý do hủy, expectedStock, giới hạn như BE', () {
    test('sửa sản phẩm khi tồn kho vừa đổi → conflict; giá / tên / tồn kho vượt giới hạn bị chặn', () async {
      final repo = AppRepositories.owner;
      final p = (await repo.getShopProducts('f-hcm-thientrieu')).first;
      await expectLater(
        repo.updateShopProduct(p.id, ShopProductInput(name: p.name, price: p.price, stock: 1, expectedStock: p.stock + 1)),
        throwsA(isA<OwnerException>().having((e) => e.conflict, 'conflict', isTrue)),
      );
      await repo.updateShopProduct(p.id, ShopProductInput(name: p.name, price: p.price, stock: 1, expectedStock: p.stock));
      expect((await repo.getShopProducts('f-hcm-thientrieu')).firstWhere((x) => x.id == p.id).stock, 1);

      Future<void> bad(ShopProductInput i, String msg) => expectLater(
        repo.createShopProduct('f-hcm-thientrieu', i),
        throwsA(isA<OwnerException>().having((e) => e.message, 'message', msg)),
      );
      await bad(const ShopProductInput(name: 'A', price: 0, stock: 1), OwnerShopStrings.errPrice);
      await bad(const ShopProductInput(name: 'A', price: 100000001, stock: 1), OwnerShopStrings.errPrice);
      await bad(const ShopProductInput(name: 'A', price: 1000, stock: 100001), OwnerShopStrings.errStock);
      await bad(ShopProductInput(name: 'A' * 101, price: 1000, stock: 1), OwnerShopStrings.errNameLength);
    });

    testWidgets('hủy đơn: hộp lý do tùy chọn tối đa 500 ký tự, "Giữ đơn" không hủy', (tester) async {
      await pump(tester, const OwnerShopScreen(initialFacilityId: 'f-hcm-thientrieu'));
      await tester.tap(find.text(OwnerShopStrings.cancelOrder).first);
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField).last);
      expect(field.maxLength, 500);
      await tester.tap(find.text(OwnerShopStrings.keepOrder));
      await tester.pumpAndSettle();
      expect(find.text(OwnerShopStrings.orderCancelled), findsNothing);
    });
  });

  testWidgets('bố cục đợt 4: tổng quan, doanh thu, hủy đơn shop, thanh khóa không tràn ở máy nhỏ / chữ to', (tester) async {
    Future<void> scrollAll(WidgetTester t) async {
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 12; i++) {
        await t.drag(list, const Offset(0, -500));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    final problems = [
      ...await collectLayoutProblems(tester, 'Tổng quan', overview, interact: scrollAll),
      ...await collectLayoutProblems(
        tester,
        'Doanh thu & Ví',
        () => OwnerFinanceScreen(now: () => fixedNow),
        interact: scrollAll,
      ),
      ...await collectLayoutProblems(
        tester,
        'Hủy đơn shop',
        () => const OwnerShopScreen(initialFacilityId: 'f-hcm-thientrieu'),
        interact: (t) async {
          await t.tap(find.text(OwnerShopStrings.cancelOrder).first);
          await t.pump(const Duration(milliseconds: 400));
        },
      ),
      ...await collectLayoutProblems(tester, 'Thanh khóa', () => const Scaffold(bottomNavigationBar: OwnerLockedBanner())),
      ...await collectLayoutProblems(tester, 'Khiếu nại (hạn 48 giờ)', () => const OwnerComplaintsScreen(), interact: scrollAll),
    ];
    expect(problems, isEmpty, reason: problems.join('\n'));
    expect(OwnerFinanceStrings.periodDays(7), '7 ngày');
  });
}
