// Dò toàn app trên dữ liệu giả lập: vào từng tab của Người chơi và Chủ sân, bấm lần lượt mọi nút / dòng / biểu tượng
// bấm được (đi sâu 2 tầng), sau mỗi lần bấm quay về rồi bấm tiếp. Gom mọi lỗi văng / tràn chữ / lỗi bất đồng bộ.
// Bỏ qua lỗi chỉ có trong môi trường test: ảnh mạng, plugin máy (camera, GPS, chọn ảnh, mở link).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/strings/owner_strings.dart';
import 'package:test1/data/app_repositories.dart';
import 'package:test1/data/mock/mock_ai_chat_repository.dart';
import 'package:test1/data/mock/mock_auth_repository.dart';
import 'package:test1/data/mock/mock_booking_repository.dart';
import 'package:test1/data/mock/mock_community_repository.dart';
import 'package:test1/data/mock/mock_court_recommendation_repository.dart';
import 'package:test1/data/mock/mock_facility_repository.dart';
import 'package:test1/data/mock/mock_host_tournament_repository.dart';
import 'package:test1/data/mock/mock_identity_repository.dart';
import 'package:test1/data/mock/mock_lfg_repository.dart';
import 'package:test1/data/mock/mock_notification_repository.dart';
import 'package:test1/data/mock/mock_owner_repository.dart';
import 'package:test1/data/mock/mock_player_profile_repository.dart';
import 'package:test1/data/mock/mock_player_shop_repository.dart';
import 'package:test1/data/mock/mock_player_tournament_repository.dart';
import 'package:test1/data/mock/mock_rating_repository.dart';
import 'package:test1/data/mock/mock_report_repository.dart';
import 'package:test1/data/mock/mock_review_repository.dart';
import 'package:test1/data/mock/mock_split_payment_repository.dart';
import 'package:test1/data/mock/mock_team_repository.dart';
import 'package:test1/data/mock/mock_voucher_repository.dart';
import 'package:test1/data/mock/mock_wallet_repository.dart';
import 'package:test1/screens/main/main_navigation_screen.dart';
import 'package:test1/screens/owner/owner_main_screen.dart';

/// Không bấm: làm mất phiên đăng nhập (cả lượt dò phía sau sẽ sai).
final _skip = RegExp(r'Đăng xuất|Xóa tài khoản|Xoá tài khoản');

/// Lỗi chỉ có khi chạy test (không có mạng / không có plugin máy thật).
bool _envOnly(FlutterErrorDetails d) {
  final text = d.exceptionAsString();
  return d.library == 'image resource service' ||
      d.exception is MissingPluginException ||
      d.exception is PlatformException ||
      text.contains('MissingPluginException') ||
      text.contains('MobileScannerException') ||
      text.contains('HTTP request failed') ||
      text.contains('NetworkImageLoadException') ||
      text.contains('SocketException');
}

class _RouteCounter extends NavigatorObserver {
  int count = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => count++;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => count--;

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => count--;
}

/// Một chỗ bấm được: theo chữ hoặc theo biểu tượng.
class _Target {
  final String? text;
  final IconData? icon;

  const _Target.text(this.text) : icon = null;
  const _Target.icon(this.icon) : text = null;

  Finder get finder => (text != null ? find.text(text!) : find.byIcon(icon!)).hitTestable();

  @override
  String toString() => text != null ? '"$text"' : 'icon(0x${icon!.codePoint.toRadixString(16)})';
}

class _Crawler {
  final WidgetTester t;
  final Widget Function() home;
  final List<String> problems = [];
  final Set<String> uniqueProblems = {};
  int taps = 0;
  int envSkipped = 0;
  String where = '';
  var navKey = GlobalKey<NavigatorState>();
  late _RouteCounter routes;

  _Crawler(this.t, this.home);

  void _record(String message) {
    final key = message.split('\n').first;
    if (uniqueProblems.add('$where|$key')) problems.add('$where: $key');
  }

  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    final e = t.takeException();
    if (e != null) _record('$e');
  }

  Future<void> build(Future<void> Function()? selectTab) async {
    routes = _RouteCounter();
    navKey = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(key: UniqueKey(), navigatorKey: navKey, navigatorObservers: [routes], home: home()));
    await settle();
    if (selectTab != null) await selectTab();
  }

  bool _tappable(Element e) {
    var ok = false;
    e.visitAncestorElements((a) {
      final w = a.widget;
      if ((w is InkWell && (w.onTap != null || w.onLongPress != null)) || (w is GestureDetector && w.onTap != null)) {
        ok = true;
        return false;
      }
      return w is! Scaffold && w is! Route;
    });
    return ok;
  }

  /// Mọi chỗ bấm được đang hiện (không tính màn bên dưới bị che).
  List<_Target> targets() {
    final seen = <String>{};
    final out = <_Target>[];
    for (final e in find.byType(Text).hitTestable().evaluate()) {
      final w = e.widget as Text;
      final s = w.data ?? w.textSpan?.toPlainText();
      if (s == null || s.trim().isEmpty || _skip.hasMatch(s) || !_tappable(e)) continue;
      if (seen.add('t:$s')) out.add(_Target.text(s));
    }
    for (final e in find.byType(Icon).hitTestable().evaluate()) {
      final icon = (e.widget as Icon).icon;
      if (icon == null || icon == Icons.logout || !_tappable(e)) continue;
      if (seen.add('i:${icon.codePoint}')) out.add(_Target.icon(icon));
    }
    return out;
  }

  /// Bấm [target]; trả true nếu bấm được.
  Future<bool> tap(_Target target) async {
    final f = target.finder;
    if (f.evaluate().isEmpty) return false;
    await t.tap(f.first, warnIfMissed: false);
    taps++;
    await settle();
    return true;
  }

  Future<void> popTo(int depth) async {
    while (routes.count > depth && navKey.currentState != null) {
      navKey.currentState!.pop();
      await settle();
    }
  }

  /// Dò một tab: bấm từng chỗ ở tầng 1; mở ra màn / hộp mới thì bấm tiếp từng chỗ của màn đó (tầng 2).
  Future<void> crawlTab(String name, Future<void> Function()? selectTab, {int max1 = 70, int max2 = 45}) async {
    await build(selectTab);
    final level1 = targets().take(max1).toList();
    // ignore: avoid_print
    print('[$name] tầng 1: ${level1.length} chỗ: ${level1.take(30).join(", ")}');
    for (final a in level1) {
      where = '$name › $a';
      await build(selectTab);
      final okTap = await tap(a);
      if (!okTap) continue;
      if (routes.count <= 1) continue; // không mở màn / hộp mới
      final opened = routes.count;
      final level2 = targets().take(max2).toList();
      for (final b in level2) {
        where = '$name › $a › $b';
        if (routes.count < opened) {
          // Lần bấm trước đã đóng / thay màn: mở lại.
          await build(selectTab);
          if (!await tap(a) || routes.count < opened) break;
        }
        await tap(b);
        await popTo(opened);
      }
    }
    where = '';
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final wallet = MockWalletRepository(latency: Duration.zero);
    final facility = MockFacilityRepository(latency: Duration.zero);
    final review = MockReviewRepository(latency: Duration.zero);
    final teams = MockTeamRepository(latency: Duration.zero);
    final bookings = MockBookingRepository(facility: facility, latency: Duration.zero, wallet: wallet);
    final lfg = MockLfgRepository(latency: Duration.zero, wallet: wallet, review: review);
    final shop = MockPlayerShopRepository(latency: Duration.zero);
    final ownerWallet = MockWalletRepository(
      latency: Duration.zero,
      keyPrefix: MockOwnerRepository.ownerWalletPrefix,
      initialBalance: 3200000,
    );
    AppRepositories.auth = MockAuthRepository(latency: Duration.zero);
    AppRepositories.wallet = AppRepositories.paymentWallet = AppRepositories.bookingWallet = wallet;
    AppRepositories.lfgWallet = wallet;
    AppRepositories.facility = AppRepositories.lfgFacility = facility;
    AppRepositories.booking = bookings;
    AppRepositories.split = MockSplitPaymentRepository(
      facility: facility,
      latency: Duration.zero,
      wallet: wallet,
      bookings: bookings,
    );
    AppRepositories.review = review;
    AppRepositories.team = teams;
    AppRepositories.lfg = lfg;
    AppRepositories.notification = MockNotificationRepository(latency: Duration.zero);
    AppRepositories.aiChat = MockAiChatRepository(facility: facility, latency: Duration.zero);
    AppRepositories.rating = MockRatingRepository();
    AppRepositories.playerProfile = MockPlayerProfileRepository();
    AppRepositories.playerTournament = MockPlayerTournamentRepository(teams: teams, latency: Duration.zero);
    AppRepositories.hostTournament = MockHostTournamentRepository(latency: Duration.zero);
    AppRepositories.identity = MockIdentityRepository(latency: Duration.zero);
    AppRepositories.report = MockReportRepository(latency: Duration.zero);
    AppRepositories.playerShop = shop;
    AppRepositories.checkInHistory = shop;
    AppRepositories.community = MockCommunityRepository(latency: Duration.zero, lfg: () => lfg);
    AppRepositories.courtRecommendation = MockCourtRecommendationRepository(facility: facility);
    AppRepositories.voucher = MockVoucherRepository();
    AppRepositories.ownerWallet = ownerWallet;
    AppRepositories.owner = MockOwnerRepository(latency: Duration.zero, wallet: ownerWallet);
    AppRepositories.sportOfCategory = AppRepositories.mockSportOfCategory;
  });

  Future<void> run(WidgetTester tester, Future<void> Function(_Crawler c) body, Widget Function() home) async {
    tester.view.physicalSize = const Size(412 * 3, 1600 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final crawler = _Crawler(tester, home);
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      if (_envOnly(d)) {
        crawler.envSkipped++;
        return;
      }
      final source = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(d.toString())?.group(0) ?? '';
      crawler._record('${d.exceptionAsString().split('\n').first} $source');
    };
    try {
      try {
        await body(crawler);
      } catch (e, s) {
        // Lỗi làm dừng cả lượt dò: ghi lại để biết dừng ở đâu.
        final source = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch('$s')?.group(0) ?? '';
        crawler._record('[DỪNG] $e $source');
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 10));
    } finally {
      FlutterError.onError = previous;
    }
    // ignore: avoid_print
    print('Đã bấm ${crawler.taps} lần; bỏ qua ${crawler.envSkipped} lỗi chỉ có khi test (ảnh mạng / plugin).');
    expect(crawler.problems, isEmpty, reason: crawler.problems.join('\n'));
  }

  testWidgets('Người chơi: dò 5 tab, bấm mọi chỗ 2 tầng', (tester) async {
    await MockAuthRepository(latency: Duration.zero).login('player@sportnexus.vn', 'Player@123');
    var tab = 0;
    await run(tester, (c) async {
      for (final (i, name) in [(0, 'Trang chủ'), (1, 'Ghép trận'), (2, 'AI Chat'), (3, 'Lịch đặt'), (4, 'Tài khoản')]) {
        tab = i;
        await c.crawlTab(name, null);
      }
    }, () => MainNavigationScreen(initialIndex: tab));
  }, timeout: const Timeout(Duration(minutes: 30)));

  testWidgets('Chủ sân: dò 5 tab, bấm mọi chỗ 2 tầng', (tester) async {
    final owner = await MockAuthRepository(latency: Duration.zero).login('owner@sportnexus.vn', 'Owner@123');
    await run(tester, (c) async {
      for (final label in [
        OwnerStrings.navOverview,
        OwnerStrings.navSchedule,
        OwnerStrings.navScan,
        OwnerStrings.navFacilities,
        OwnerStrings.navAccount,
      ]) {
        await c.crawlTab(label, () async {
          await tester.tap(find.text(label).last, warnIfMissed: false);
          await c.settle();
        });
      }
    }, () => OwnerMainScreen(user: owner));
  }, timeout: const Timeout(Duration(minutes: 30)));
}
