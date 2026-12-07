import 'package:flutter/material.dart';

import '../../core/strings/organizer_strings.dart';
import '../../core/strings/owner_strings.dart';
import '../../screens/owner/owner_complaints_screen.dart';
import '../../screens/owner/owner_promotions_screen.dart';
import '../../screens/owner/owner_reviews_screen.dart';
import '../../screens/owner/owner_shop_screen.dart';
import '../../theme/app_colors.dart';

/// Cho các tab của Chủ sân mở menu trái của khung chính (mỗi tab có Scaffold / AppBar riêng).
class OwnerShell extends InheritedWidget {
  final VoidCallback openDrawer;

  const OwnerShell({super.key, required this.openDrawer, required super.child});

  static OwnerShell? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<OwnerShell>();

  @override
  bool updateShouldNotify(OwnerShell oldWidget) => false;
}

/// Nút ☰ đặt ở `leading` AppBar của từng tab Chủ sân; ngoài khung chính (chưa có menu) thì không hiện gì.
class OwnerMenuButton extends StatelessWidget {
  const OwnerMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = OwnerShell.maybeOf(context);
    if (shell == null) return const SizedBox.shrink();
    return IconButton(
      tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
      icon: const Icon(Icons.menu, color: AppColors.textMain),
      onPressed: shell.openDrawer,
    );
  }
}

/// Menu trái của Chủ sân: đường tắt tới các chức năng không nằm ở thanh tab dưới
/// (Quảng bá, Shop, Đánh giá, Khiếu nại vẫn có ở tab Tài khoản).
class OwnerDrawer extends StatelessWidget {
  final VoidCallback onOpenTournaments;

  const OwnerDrawer({super.key, required this.onOpenTournaments});

  static const _sectionStyle =
      TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2);

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) {
      final navigator = Navigator.of(context);
      navigator.pop(); // đóng menu
      navigator.push(MaterialPageRoute(builder: (_) => screen));
    }

    return Drawer(
      backgroundColor: AppColors.white,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          children: [
            const Text(OrganizerStrings.menuTitle, style: _sectionStyle),
            const SizedBox(height: 16),
            _section(OwnerStrings.drawerBusiness),
            _item(Icons.campaign_outlined, OwnerStrings.menuPromotions, () => open(const OwnerPromotionsScreen())),
            _item(Icons.storefront_outlined, OwnerStrings.menuShop, () => open(const OwnerShopScreen())),
            _section(OwnerStrings.drawerCustomers),
            _item(Icons.star_outline, OwnerStrings.menuReviews, () => open(const OwnerReviewsScreen())),
            _item(Icons.report_outlined, OwnerStrings.menuComplaints, () => open(const OwnerComplaintsScreen())),
            _section(OwnerStrings.drawerOther),
            _item(Icons.emoji_events_outlined, OrganizerStrings.ownerTitle, () {
              Navigator.pop(context);
              onOpenTournaments();
            }),
          ],
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(title, style: _sectionStyle.copyWith(fontSize: 11)),
      );

  Widget _item(IconData icon, String label, VoidCallback onTap) => ListTile(
        leading: Icon(icon, color: AppColors.primaryGreen),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: onTap,
      );
}
