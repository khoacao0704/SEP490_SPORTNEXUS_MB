import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/constants/booking_rules.dart';
import 'package:test1/core/constants/split_payment_rules.dart';
import 'package:test1/core/services/location_service.dart';
import 'package:test1/core/strings/booking_strings.dart';
import 'package:test1/core/strings/facility_strings.dart';
import 'package:test1/core/strings/home_recommend_strings.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/mock/mock_auth_repository.dart';
import 'package:test1/data/mock/mock_booking_repository.dart';
import 'package:test1/data/mock/mock_facility_data.dart';
import 'package:test1/data/mock/mock_facility_repository.dart';
import 'package:test1/data/mock/mock_lfg_repository.dart';
import 'package:test1/data/mock/mock_player_tournament_repository.dart';
import 'package:test1/data/mock/mock_split_payment_repository.dart';
import 'package:test1/data/mock/mock_team_repository.dart';
import 'package:test1/data/mock/mock_voucher_repository.dart';
import 'package:test1/data/mock/mock_wallet_repository.dart';
import 'package:test1/models/booking.dart';
import 'package:test1/models/facility_search.dart';
import 'package:test1/models/sport.dart';
import 'package:test1/models/time_slot.dart';
import 'package:test1/screens/booking/booking_checkout_screen.dart';
import 'package:test1/screens/facility/facility_search_screen.dart';
import 'package:test1/screens/tournament/tournament_detail_screen.dart';
import 'package:test1/widgets/facility/facility_tournaments_section.dart';
import 'package:test1/widgets/home/home_extra_sections.dart';

import '../helpers/layout_check.dart';

/// Vòng đối chiếu web 2 — đợt 2 (B1–B7), chốt 04/12/2026.
class _FakeLocationService extends LocationService {
  const _FakeLocationService();

  @override
  Future<LocationResult> getCurrentLocation() async =>
      const LocationResult(LocationStatus.denied);
}

void main() {
  late MockFacilityRepository facility;
  late MockBookingRepository booking;
  late MockWalletRepository wallet;
  final thienTrieu = MockFacilityData.facilities.firstWhere(
    (f) => f.id == 'f-hcm-thientrieu',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    wallet = MockWalletRepository(
      latency: Duration.zero,
      initialBalance: 5000000,
    );
    facility = MockFacilityRepository(latency: Duration.zero);
    booking = MockBookingRepository(
      facility: facility,
      latency: Duration.zero,
      wallet: wallet,
    );
    AppRepositories.wallet = AppRepositories.paymentWallet =
        AppRepositories.bookingWallet = wallet;
    AppRepositories.facility = facility;
    AppRepositories.booking = booking;
    AppRepositories.split = MockSplitPaymentRepository(
      facility: facility,
      latency: Duration.zero,
      wallet: wallet,
      bookings: booking,
    );
    AppRepositories.voucher = MockVoucherRepository();
    AppRepositories.lfg = MockLfgRepository(latency: Duration.zero);
    AppRepositories.playerTournament = MockPlayerTournamentRepository(
      teams: MockTeamRepository(latency: Duration.zero),
      latency: Duration.zero,
    );
    final auth = MockAuthRepository(latency: Duration.zero);
    AppRepositories.auth = auth;
    await auth.login('player@sportnexus.vn', 'Player@123');
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: screen)));
    await tester.pumpAndSettle();
  }

  /// Khung trống trên [courts] cùng một giờ (ngày kia).
  Future<List<TimeSlot>> freeSlots(
    WidgetTester tester,
    List<String> courts,
  ) async {
    final now = DateTime.now();
    final day = (await tester.runAsync(
      () => facility.getTimeSlots(
        thienTrieu.id,
        Sport.badminton,
        DateTime(now.year, now.month, now.day + 2),
      ),
    ))!;
    for (final s in day.where(
      (s) => s.courtName == courts.first && !s.isFull,
    )) {
      final same = [
        for (final c in courts)
          day
              .where((d) => d.courtName == c && d.start == s.start && !d.isFull)
              .firstOrNull,
      ];
      if (same.every((x) => x != null)) return same.cast<TimeSlot>();
    }
    throw StateError('không có giờ trống');
  }

  Widget checkout(SlotHold hold) => BookingCheckoutScreen(
    sport: 'Cầu Lông',
    courtName: thienTrieu.name,
    location: 'Q7',
    dateTime: 'Sân 2',
    totalAmount: hold.totalPrice,
    hold: hold,
  );

  test('B1/B3/B4: giữ chỗ đặt sân 5 phút; tối đa 24 ca mỗi lần đặt; chia tiền tối đa 7 bạn', () {
    expect(MockFacilityRepository.reserveDuration, const Duration(minutes: 5));
    expect(BookingLimits.maxSlotsPerBooking, 24);
    expect(BookingStrings.tooManySlots(30), contains('30 ca'));
    expect(SplitPaymentRules.maxInvitees, 7);
  });

  testWidgets(
    'B1: giữ chỗ đặt sân (reserve) hết hạn sau 5 phút; gia hạn thêm 5 phút',
    (tester) async {
      final slot = (await freeSlots(tester, ['Sân 1'])).single;
      final hold = (await tester.runAsync(
        () => facility.holdSlots([slot], reserve: true),
      ))!;
      expect(hold.secondsRemaining(DateTime.now()), closeTo(300, 5));
      final renewed = (await tester.runAsync(
        () => facility.renewHold(hold, voucherId: 'v1'),
      ))!;
      expect(renewed.holdId, hold.holdId);
      expect(renewed.secondsRemaining(DateTime.now()), closeTo(300, 5));
    },
  );

  testWidgets(
    'B2: trùng giờ với đơn đã có → hỏi "Trùng khung giờ"; Hủy thì không đặt, Tiếp tục đặt thì đặt',
    (tester) async {
      final slots = await freeSlots(tester, ['Sân 1', 'Sân 2']);
      // Đã có đơn Sân 1 cùng giờ.
      final first = (await tester.runAsync(
        () => facility.holdSlots([slots[0]]),
      ))!;
      await tester.runAsync(
        () => booking.createBooking(
          hold: first,
          paymentType: BookingPaymentType.full,
          facilityName: thienTrieu.name,
          sportLabel: 'Cầu Lông',
          location: 'Q7',
          schedule: 'Sân 1',
        ),
      );
      final second = (await tester.runAsync(
        () => facility.holdSlots([slots[1]], reserve: true),
      ))!;
      await pump(tester, checkout(second));

      Future<void> pay() async {
        final button = find.textContaining('Xác nhận thanh toán');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await pay();
      expect(find.text(BookingStrings.scheduleConflictTitle), findsOneWidget);
      expect(
        find.textContaining('Đơn đặt sân: ${thienTrieu.name} - Sân 1'),
        findsOneWidget,
      );
      await tester.tap(find.text(BookingStrings.scheduleConflictCancel));
      await tester.pumpAndSettle();
      expect(
        (await tester.runAsync(booking.getMyBookings))!
            .where((b) => b.start == slots[1].start),
        hasLength(1),
      );

      await pay();
      await tester.tap(find.text(BookingStrings.scheduleConflictContinue));
      await tester.pumpAndSettle();
      expect(find.text('Đặt sân thành công!'), findsOneWidget);
      expect(
        (await tester.runAsync(booking.getMyBookings))!
            .where((b) => b.start == slots[1].start),
        hasLength(2),
      );
    },
  );

  testWidgets('B2: không trùng thì đặt thẳng, không hỏi', (tester) async {
    final slot = (await freeSlots(tester, ['Sân 3'])).single;
    final hold = (await tester.runAsync(
      () => facility.holdSlots([slot], reserve: true),
    ))!;
    await pump(tester, checkout(hold));
    final button = find.textContaining('Xác nhận thanh toán');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(BookingStrings.scheduleConflictTitle), findsNothing);
    expect(find.text('Đặt sân thành công!'), findsOneWidget);
  });

  testWidgets(
    'B5: bảng lọc có Ngày + Khung giờ; chọn Tối 17–23 thì chỉ còn cơ sở có ca trống, kèm số ca trống',
    (tester) async {
      await pump(
        tester,
        const FacilitySearchScreen(locationService: _FakeLocationService()),
      );
      await tester.tap(find.text(FacilityStrings.filterTitle));
      await tester.pumpAndSettle();
      expect(find.text(FacilityStrings.dateTitle), findsOneWidget);
      expect(find.text('Hôm nay'), findsOneWidget);
      expect(find.text(FacilityStrings.timeRangeTitle), findsOneWidget);

      await tester.tap(find.text('Ngày mai'));
      await tester.tap(find.text(FacilityStrings.evening));
      await tester.pumpAndSettle();
      await tester.tap(find.text(FacilityStrings.applyFilter));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final expected = (await tester.runAsync(
        () => facility.searchFacilities(
          FacilitySearchQuery(
            city: 'Hồ Chí Minh',
            date: DateTime(now.year, now.month, now.day + 1),
            fromMinutes: 17 * 60,
            toMinutes: 23 * 60,
          ),
        ),
      ))!;
      expect(expected, isNotEmpty);
      expect(
        find.text(FacilityStrings.resultCount(expected.length)),
        findsOneWidget,
      );
      expect(
        find.text(
          FacilityStrings.freeSlots(expected.first.availableSlotCount!),
        ),
        findsWidgets,
      );
    },
  );

  testWidgets(
    'B6: chi tiết sân có khối "Giải đấu tại sân này", bấm Xem mở chi tiết giải',
    (tester) async {
      await pump(
        tester,
        SingleChildScrollView(
          child: FacilityTournamentsSection(facilityId: thienTrieu.id),
        ),
      );
      expect(find.text(FacilityStrings.tournamentsHere(1)), findsOneWidget);
      expect(find.text('Giải Cầu Lông Thiên Triều'), findsOneWidget);
      await tester.tap(find.text(FacilityStrings.viewTournament));
      await tester.pumpAndSettle();
      expect(find.byType(TournamentDetailScreen), findsOneWidget);
    },
  );

  testWidgets('B6: cơ sở không có giải thì ẩn khối', (tester) async {
    await pump(
      tester,
      const FacilityTournamentsSection(facilityId: 'khong-co'),
    );
    expect(find.textContaining('Giải đấu tại sân này'), findsNothing);
  });

  testWidgets(
    'B7: Trang chủ có "Kèo phù hợp với bạn" (tối đa 3) và "Giải đấu hợp với bạn"',
    (tester) async {
      await pump(
        tester,
        const SingleChildScrollView(
          child: Column(
            children: [
              PendingSplitBookingsSection(),
              RecommendedLfgSection(),
              RecommendedTournamentsSection(),
            ],
          ),
        ),
      );
      expect(find.text(HomeRecommendStrings.lfgTitle), findsOneWidget);
      expect(find.text(HomeRecommendStrings.tournamentTitle), findsOneWidget);
      expect(find.text(HomeRecommendStrings.viewTournament), findsWidgets);
      // Không có đơn chia tiền đang chờ thì ẩn khối.
      expect(find.text(HomeRecommendStrings.splitTitle), findsNothing);
    },
  );

  testWidgets(
    'bố cục: bảng lọc giờ và các khối mới không tràn ở máy nhỏ / chữ to',
    (tester) async {
      await expectNoOverflow(
        tester,
        'Bảng lọc tìm sân',
        () =>
            const FacilitySearchScreen(locationService: _FakeLocationService()),
        interact: (t) async {
          await t.tap(find.text(FacilityStrings.filterTitle));
          await settleFrames(t);
          await t.tap(find.text(FacilityStrings.evening));
          await settleFrames(t);
        },
      );
      await expectNoOverflow(
        tester,
        'Khối Trang chủ + Giải tại sân',
        () => Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const RecommendedLfgSection(),
                const RecommendedTournamentsSection(),
                FacilityTournamentsSection(facilityId: thienTrieu.id),
              ],
            ),
          ),
        ),
      );
    },
  );
}
