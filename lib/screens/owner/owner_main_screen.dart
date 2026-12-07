import 'package:flutter/material.dart';

import '../../core/strings/owner_strings.dart';
import '../../data/app_repositories.dart';
import '../../models/app_user.dart';
import '../../models/facility.dart';
import '../../theme/app_colors.dart';
import '../../widgets/notification/notification_bell.dart';
import '../../models/organized_tournament.dart';
import '../../widgets/owner/facility_selector.dart';
import '../../widgets/owner/owner_shell.dart';
import 'owner_account_screen.dart';
import 'owner_facilities_screen.dart';
import 'owner_notifications.dart';
import 'owner_overview_screen.dart';
import 'owner_scan_screen.dart';
import 'owner_schedule_screen.dart';
import 'owner_tournament_hub_screen.dart';

/// Khung chính của Chủ sân: Tổng quan · Lịch đặt · Quét QR · Cơ sở · Tài khoản, và menu trái (Giải đấu).
/// Nút "Quét QR" mở màn camera riêng (không giữ camera chạy nền trong tab).
class OwnerMainScreen extends StatefulWidget {
  final AppUser user;

  const OwnerMainScreen({super.key, required this.user});

  @override
  State<OwnerMainScreen> createState() => _OwnerMainScreenState();
}

class _OwnerMainScreenState extends State<OwnerMainScreen> {
  static final int _scanIndex = OwnerTab.scan.index;

  int _currentIndex = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  List<Facility> _facilities = [];
  bool _loading = true;
  String? _error;

  /// Cơ sở đang quản lý (như Web: luôn một cơ sở; `null` khi chưa có cơ sở nào được duyệt).
  String? _facilityId;

  /// Tăng sau mỗi lần đơn / ca thay đổi để các tab tải lại.
  int _revision = 0;

  /// Hồ sơ mới nhất từ /api/auth/me (biết tài khoản có bị Admin khóa không).
  late AppUser _user = widget.user;

  @override
  void initState() {
    super.initState();
    _loadFacilities();
    _loadUser();
  }

  Future<void> _loadUser() async {
    try {
      final fresh = await AppRepositories.auth.getProfile();
      if (mounted) setState(() => _user = fresh);
    } catch (_) {}
  }

  Future<void> _loadFacilities() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await AppRepositories.owner.getMyFacilities();
      if (mounted) {
        setState(() {
          _facilities = list;
          _facilityId ??= list.firstOrNull?.id;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = OwnerStrings.loadError;
        });
      }
    }
  }

  void _bump() => setState(() => _revision++);

  /// Tải lại cơ sở đã duyệt (cho bộ chọn) sau khi sửa ở tab Cơ sở, không hiện màn chờ.
  Future<void> _refreshFacilities() async {
    try {
      final list = await AppRepositories.owner.getMyFacilities();
      if (!mounted) return;
      setState(() {
        _facilities = list;
        // Cơ sở đang chọn không còn trong danh sách thì chọn cơ sở đầu tiên.
        if (!list.any((f) => f.id == _facilityId)) _facilityId = list.firstOrNull?.id;
      });
    } catch (_) {}
  }

  void _selectTab(OwnerTab tab) => setState(() => _currentIndex = tab.index);

  /// Giải đấu tại cơ sở đang quản lý (menu trái).
  void _openTournaments() {
    final f = _facilities.where((x) => x.id == _facilityId).firstOrNull ?? _facilities.firstOrNull;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OwnerTournamentHubScreen(
          facility: f == null ? null : FacilityOption(id: f.id, name: f.name, address: f.address),
        ),
      ),
    );
  }


  Future<void> _onTap(int index) async {
    if (index == _scanIndex) {
      if (_facilities.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bạn chưa có cơ sở để quét QR.'),
          ),
        );
        return;
      }

      final facility = _facilities.firstWhere((f) => f.id == _facilityId, orElse: () => _facilities.first);
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => OwnerScanScreen(facilityId: facility.id, facilityName: facility.name),
        ),
      );

      if (changed == true && mounted) {
        _bump();
      }
      return;
    }

    setState(() => _currentIndex = index);
  }


  @override
  Widget build(BuildContext context) {
    if (_loading || _error != null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: _loading
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, style: const TextStyle(color: AppColors.textSecondary)),
                    TextButton(onPressed: _loadFacilities, child: const Text(OwnerStrings.retry)),
                  ],
                ),
        ),
      );
    }

    final selector = FacilitySelector(
      facilities: _facilities,
      selectedId: _facilityId,
      onChanged: (id) => setState(() => _facilityId = id),
      allowAll: false,
    );

    final pages = [
      OwnerOverviewScreen(
        ownerName: _user.fullName,
        facilityId: _facilityId,
        revision: _revision,
        facilitySelector: selector,
        onChanged: _bump,
        onOpenSchedule: () => _selectTab(OwnerTab.schedule),
        onOpenScan: () => _onTap(_scanIndex),
        onOpenFacilities: () => _selectTab(OwnerTab.facilities),
        notificationBell: NotificationBell(screenBuilder: (_) => ownerNotificationsScreen()),
      ),
      OwnerScheduleScreen(facilityId: _facilityId, revision: _revision, facilitySelector: selector, onChanged: _bump),
      const SizedBox.shrink(), // Quét QR mở màn riêng
      OwnerFacilitiesScreen(onChanged: _refreshFacilities, locked: !_user.isActive),
      OwnerAccountScreen(
        user: _user,
        onSelectTab: _selectTab,
        onUserChanged: (u) => setState(() => _user = u),
      ),
    ];

    return Scaffold(
      key: _scaffoldKey,
      drawer: OwnerDrawer(onOpenTournaments: _openTournaments),
      body: OwnerShell(
        openDrawer: () => _scaffoldKey.currentState?.openDrawer(),
        child: IndexedStack(index: _currentIndex, children: pages),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Như Web: Owner bị Admin khóa → banner đỏ cố định.
          if (!_user.isActive) const OwnerLockedBanner(),
          Container(
        decoration: const BoxDecoration(
          boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, -2))],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: _onTap,
          type: BottomNavigationBarType.fixed,
          backgroundColor: AppColors.white,
          selectedItemColor: AppColors.primaryGreen,
          unselectedItemColor: AppColors.textSecondary,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12),
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_outlined),
              activeIcon: Icon(Icons.dashboard),
              label: OwnerStrings.navOverview,
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.calendar_today_outlined),
              activeIcon: Icon(Icons.calendar_today),
              label: OwnerStrings.navSchedule,
            ),
            BottomNavigationBarItem(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(color: AppColors.primaryGreen, shape: BoxShape.circle),
                child: const Icon(Icons.qr_code_scanner, color: Colors.white),
              ),
              label: OwnerStrings.navScan,
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.storefront_outlined),
              activeIcon: Icon(Icons.storefront),
              label: OwnerStrings.navFacilities,
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: OwnerStrings.navAccount,
            ),
          ],
        ),
      ),
        ],
      ),
    );
  }
}

/// Banner đỏ khi tài khoản Chủ sân bị Admin khóa (như Web).
class OwnerLockedBanner extends StatelessWidget {
  const OwnerLockedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFFEE2E2),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, color: Color(0xFFB91C1C), size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              OwnerStrings.lockedBanner,
              style: TextStyle(color: Color(0xFFB91C1C), fontSize: 12, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
