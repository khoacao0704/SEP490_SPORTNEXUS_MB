import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_colors.dart';
import '../core/constants/vietnam_cities.dart';
import '../core/strings/home_recommend_strings.dart';
import '../core/strings/lfg_strings.dart';
import '../data/app_repositories.dart';
import '../data/preferred_city.dart';
import '../data/session_store.dart';
import '../models/app_user.dart';
import '../models/lfg_match.dart';
import '../widgets/home/home_extra_sections.dart';
import '../widgets/home/recommended_courts_section.dart';
import '../widgets/home/upcoming_booking_section.dart';
import '../widgets/common/app_logo.dart';
import '../widgets/common/section_header.dart';
import '../widgets/lfg/lfg_actions.dart';
import '../widgets/lfg/lfg_match_card.dart';
import '../widgets/main_drawer.dart';
import '../widgets/notification/notification_bell.dart';
import '../widgets/profile/user_avatar.dart';
import 'auth/login_screen.dart';
import 'facility/facility_search_screen.dart';
import 'lfg/lfg_match_detail_screen.dart';
import 'main/main_navigation_screen.dart';
import 'tournament/tournaments_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  AppUser? _user;
  bool _isLoggedIn = false;

  // Carousel Controller
  final PageController _bannerController = PageController();
  int _currentBannerIndex = 0;
  Timer? _bannerTimer;

  /// Banner giới thiệu chức năng (không hứa ưu đãi); bấm vào mở đúng chức năng.
  late final List<_Banner> _banners = [
    _Banner(
      'https://images.unsplash.com/photo-1554068865-24cecd4e34b8?auto=format&fit=crop&q=80&w=1000',
      HomeRecommendStrings.bannerBookTag,
      HomeRecommendStrings.bannerBookTitle,
      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FacilitySearchScreen())),
    ),
    _Banner(
      'https://images.unsplash.com/photo-1574629810360-7efbbe195018?auto=format&fit=crop&q=80&w=1000',
      HomeRecommendStrings.bannerLfgTag,
      HomeRecommendStrings.bannerLfgTitle,
      () => Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const MainNavigationScreen(initialIndex: 1)),
        (route) => false,
      ),
    ),
    _Banner(
      'https://images.unsplash.com/photo-1626224583764-f87db24ac4ea?auto=format&fit=crop&q=80&w=1000',
      HomeRecommendStrings.bannerTournamentTag,
      HomeRecommendStrings.bannerTournamentTitle,
      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TournamentsScreen())),
    ),
  ];

  // Gợi ý kèo LFG đang thiếu người (2 kèo sớm nhất trên bảng tin)
  City? _lfgCity;
  List<LfgMatch> _lfgSuggestions = [];
  String? _myUserId;

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _loadLfgSuggestions();
    _startBannerAutoScroll();
  }

  void _startBannerAutoScroll() {
    _bannerTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_bannerController.hasClients) {
        int nextIndex = (_currentBannerIndex + 1) % _banners.length;
        _bannerController.animateToPage(
          nextIndex,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  Future<void> _loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    final user = await SessionStore.readUser();
    if (!mounted) return;
    setState(() {
      _isLoggedIn = prefs.getBool(SessionStore.keyIsLoggedIn) ?? false;
      _user = user;
    });
  }

  void _openAccount() => Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(builder: (_) => const MainNavigationScreen(initialIndex: 4)),
    (route) => false,
  );

  Future<void> _loadLfgSuggestions() async {
    try {
      // Kèo ở thành phố gần vị trí trong khảo sát người chơi (không có thì TP.HCM), cùng mặc định với tab Ghép trận.
      final city = _lfgCity ??= await loadPreferredCity();
      final feed = await AppRepositories.lfg.getFeed(LfgFeedQuery(city: city.name));
      final user = await AppRepositories.auth.getCurrentUser();
      if (!mounted) return;
      setState(() {
        _myUserId = user?.id;
        _lfgSuggestions = feed.map((i) => i.match).where((m) => m.isClaimable(DateTime.now())).take(2).toList();
      });
    } catch (_) {
      // Mục gợi ý không bắt buộc: lỗi thì để trống.
    }
  }

  Future<void> _openLfgMatch(LfgMatch match) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LfgMatchDetailScreen(matchId: match.id, initial: match)),
    );
    _loadLfgSuggestions();
  }

  Future<void> _claimLfg(LfgMatch match) async {
    final joined = await flashClaimMatch(context, match);
    if (joined != null) _loadLfgSuggestions();
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildAppBar(context),
      drawer: const MainDrawer(selectedIndex: 0),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Image/Video Banner Carousel
            _buildBannerCarousel(),
            const SizedBox(height: 20),

            // Đơn chia tiền đang chờ góp (như Web); không có thì ẩn
            const PendingSplitBookingsSection(),

            // 2. Upcoming Match Widget (Trận LFG/Booking Sắp Diễn Ra)
            const UpcomingBookingSection(),

            // 3. Nearby Recommended LFGs (Gợi Ý LFG Gần Bạn)
            _buildNearbyLfgSection(context),
            const SizedBox(height: 24),

            // Kèo phù hợp với bạn (như Web)
            const RecommendedLfgSection(),

            // 4. Sân trống trong giờ rảnh (theo khảo sát người chơi); không có gợi ý thì ẩn
            const RecommendedCourtsSection(),

            // Giải đấu hợp với bạn (như Web)
            const RecommendedTournamentsSection(),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.background,
      elevation: 0,
      titleSpacing: 12,
      leading: Builder(
        builder: (context) {
          return IconButton(
            icon: const Icon(Icons.menu, color: AppColors.textMain),
            onPressed: () {
              Scaffold.of(context).openDrawer();
            },
          );
        }
      ),
      // Logo SportNexus như màn đăng nhập; chữ "SportNexus" chỉ hiện khi đủ chỗ (không bị cắt "...").
      title: LayoutBuilder(
        // FittedBox: máy rất hẹp + chữ to (nút bên phải chiếm gần hết thanh) thì logo thu nhỏ thay vì tràn.
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 40),
            // Logo 40 + khoảng 8 + chữ ~125 px ở cỡ chữ gốc; chữ phóng to thì cần rộng hơn tương ứng.
            if (constraints.maxWidth >= 48 + 125 * MediaQuery.textScalerOf(context).scale(1)) ...[
              const SizedBox(width: 8),
              const Text(
                'SportNexus',
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  color: AppColors.primaryGreen,
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
            ],
          ],
        ),
        ),
      ),
      actions: [
        if (_isLoggedIn) const NotificationBell(),
        Padding(
          padding: const EdgeInsets.only(right: 16.0),
          // Chỉ hiện ảnh đại diện, không hiện tên: tên dài không làm vỡ header. Bấm mở tab Tài khoản.
          child: _isLoggedIn
              ? Tooltip(
                  message: _user?.fullName ?? HomeRecommendStrings.openAccount,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _openAccount,
                    child: _user != null
                        ? UserAvatar(user: _user!, radius: 16)
                        : const CircleAvatar(
                            radius: 16,
                            backgroundColor: AppColors.primaryGreen,
                            child: Icon(Icons.person, size: 18, color: Colors.white),
                          ),
                  ),
                )
              : OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  },
                  icon: const Icon(Icons.login, size: 18),
                  label: const Text(HomeRecommendStrings.signIn),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryGreen,
                    side: const BorderSide(color: AppColors.primaryGreen),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildBannerCarousel() {
    return Column(
      children: [
        SizedBox(
          height: 150,
          child: PageView.builder(
            controller: _bannerController,
            onPageChanged: (index) {
              setState(() {
                _currentBannerIndex = index;
              });
            },
            itemCount: _banners.length,
            itemBuilder: (context, index) {
              final banner = _banners[index];
              return GestureDetector(
                onTap: banner.onTap,
                child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  image: DecorationImage(
                    image: NetworkImage(banner.image),
                    fit: BoxFit.cover,
                  ),
                  boxShadow: const [
                    BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3)),
                  ],
                ),
                child: Stack(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: LinearGradient(
                          colors: [Colors.black.withValues(alpha: 0.6), Colors.transparent],
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),
                      ),
                    ),
                    // right: chữ dài / chữ phóng to thì xuống dòng trong banner thay vì tràn ra ngoài.
                    Positioned(
                      bottom: 12,
                      left: 16,
                      right: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primaryGreen,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(banner.tag, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            banner.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),

        // Page Dots Indicator
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_banners.length, (index) {
            final bool isSelected = _currentBannerIndex == index;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: isSelected ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primaryGreen : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildNearbyLfgSection(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            icon: Icons.local_fire_department,
            iconColor: Colors.deepOrange,
            title: _lfgCity == null
                ? HomeRecommendStrings.lfgNeedPlayers
                : HomeRecommendStrings.lfgNeedPlayersIn(_lfgCity!.name),
            onSeeAll: () {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const MainNavigationScreen(initialIndex: 1)),
                (route) => false,
              );
            },
          ),
          const SizedBox(height: 12),

          if (_lfgSuggestions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(LfgStrings.noSuggestions, style: TextStyle(color: AppColors.textSecondary)),
            ),
          for (final match in _lfgSuggestions)
            LfgMatchCard(
              match: match,
              now: DateTime.now(),
              myUserId: _myUserId,
              onTap: () => _openLfgMatch(match),
              onClaim: () => _claimLfg(match),
            ),
        ],
      ),
    );
  }
}

class _Banner {
  final String image;
  final String tag;
  final String title;
  final VoidCallback onTap;

  const _Banner(this.image, this.tag, this.title, this.onTap);
}
