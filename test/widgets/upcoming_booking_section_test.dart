import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test1/core/strings/booking_strings.dart';
import 'package:test1/core/strings/home_recommend_strings.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/repositories/booking_repository.dart';
import 'package:test1/models/booking.dart';
import 'package:test1/widgets/home/upcoming_booking_section.dart';

import '../helpers/layout_check.dart';

/// Chỉ trả danh sách đơn của mình; các hàm khác không dùng tới.
class _FakeBookings implements BookingRepository {
  final List<Booking> items;
  final bool fail;

  _FakeBookings(this.items, {this.fail = false});

  @override
  Future<List<Booking>> getMyBookings() async {
    if (fail) throw Exception('mạng lỗi');
    return items;
  }

  @override
  Future<String> getTicketCode(Booking booking) async => booking.ticketCode;

  @override
  Duration? get ticketRefreshInterval => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _now = DateTime(2026, 12, 4, 18, 45);

Booking _booking(String id, DateTime start, {bool cancelled = false, bool awaiting = false}) => Booking(
  id: id,
  bookerId: 'me',
  facilityName: 'Sân Cầu Lông Thiên Triều $id',
  location: 'Quận 7',
  sportLabel: 'Cầu lông',
  courtName: 'Sân 1',
  schedule: '',
  start: start,
  end: start.add(const Duration(hours: 1)),
  totalPrice: 120000,
  paymentType: BookingPaymentType.full,
  payments: const [],
  createdAt: DateTime(2026, 12, 1),
  cancelledAt: cancelled ? DateTime(2026, 12, 2) : null,
  awaitingPayment: awaiting,
);

void main() {
  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: UpcomingBookingSection(key: UniqueKey(), now: () => _now)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('hiện đơn sắp tới gần nhất (bỏ đơn hủy / chờ góp / đã qua), đếm ngược, mở vé QR', (tester) async {
    AppRepositories.booking = _FakeBookings([
      _booking('b3', DateTime(2026, 12, 6, 7)),
      _booking('b0', DateTime(2026, 12, 4, 7)), // đã qua
      _booking('bx', DateTime(2026, 12, 4, 19), cancelled: true),
      _booking('bw', DateTime(2026, 12, 4, 19), awaiting: true),
      _booking('b1', DateTime(2026, 12, 4, 19, 30)),
      _booking('b2', DateTime(2026, 12, 5, 8)),
    ]);
    await pump(tester);

    expect(find.text(HomeRecommendStrings.upcomingTitle), findsOneWidget);
    expect(find.text('Sân Cầu Lông Thiên Triều b1'), findsOneWidget);
    expect(find.text(HomeRecommendStrings.startsInMinutes(45)), findsOneWidget);
    expect(find.text('${HomeRecommendStrings.today} • 19:30 - 20:30'), findsOneWidget);
    expect(find.text('Sân 1 • Quận 7'), findsOneWidget);
    expect(find.text(HomeRecommendStrings.moreUpcoming(2)), findsOneWidget);

    await tester.tap(find.text(HomeRecommendStrings.openTicket));
    await tester.pumpAndSettle();
    expect(find.text(BookingStrings.ticketTitle), findsOneWidget);
  });

  testWidgets('đang diễn ra / ngày mai; không có đơn thì mời tìm sân; lỗi thì ẩn khối', (tester) async {
    AppRepositories.booking = _FakeBookings([_booking('b1', DateTime(2026, 12, 4, 18, 30))]);
    await pump(tester);
    expect(find.text(HomeRecommendStrings.live), findsOneWidget);

    AppRepositories.booking = _FakeBookings([_booking('b2', DateTime(2026, 12, 5, 20))]);
    await pump(tester);
    expect(find.text('${HomeRecommendStrings.tomorrow} • 20:00 - 21:00'), findsOneWidget);
    expect(find.text(HomeRecommendStrings.startsInDays(1)), findsOneWidget);

    AppRepositories.booking = _FakeBookings([_booking('b0', DateTime(2026, 12, 3, 8))]);
    await pump(tester);
    expect(find.text(HomeRecommendStrings.noUpcoming), findsOneWidget);
    expect(find.text(HomeRecommendStrings.findCourt), findsOneWidget);

    AppRepositories.booking = _FakeBookings(const [], fail: true);
    await pump(tester);
    expect(find.text(HomeRecommendStrings.upcomingTitle), findsNothing);
  });

  testWidgets('bố cục: thẻ trận sắp tới không tràn ở máy nhỏ / chữ to', (tester) async {
    AppRepositories.booking = _FakeBookings([
      _booking('với tên cơ sở rất dài để thử xuống dòng', DateTime(2026, 12, 4, 19, 30)),
      _booking('b2', DateTime(2026, 12, 5, 8)),
    ]);
    await expectNoOverflow(
      tester,
      'Trận sắp diễn ra',
      () => Scaffold(
        body: SingleChildScrollView(child: UpcomingBookingSection(now: () => _now)),
      ),
    );
  });
}
