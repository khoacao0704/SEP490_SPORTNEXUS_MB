import 'package:flutter/material.dart';

import '../../core/strings/common_strings.dart';
import '../../core/strings/identity_strings.dart';
import '../../core/strings/owner_strings.dart';
import '../../core/strings/profile_strings.dart';
import '../../data/app_repositories.dart';
import '../../models/app_user.dart';
import '../../models/identity_verification.dart';
import '../../theme/app_colors.dart';
import '../../widgets/owner/owner_shell.dart';
import '../../widgets/profile/user_avatar.dart';
import '../auth/login_screen.dart';
import '../fair_play/fair_play_screen.dart';
import '../profile/change_password_screen.dart';
import '../profile/edit_profile_screen.dart';
import '../profile/identity_verification_screen.dart';
import 'owner_complaints_screen.dart';
import 'owner_finance_screen.dart';
import 'owner_notifications.dart';
import 'owner_promotions_screen.dart';
import 'owner_reviews_screen.dart';
import 'owner_shop_screen.dart';

/// Tài khoản Chủ sân (như Web /owner/profile): họ tên + ảnh (sửa được), tên đăng nhập / email chỉ xem,
/// Fair Play + lịch sử, nhãn "Tài khoản bị khóa", xác minh chủ sân (eKYC), đổi mật khẩu, đăng xuất.
/// Không có giới thiệu, môn / trình độ, khảo sát, đổi SĐT, xác thực email, xóa tài khoản.
class OwnerAccountScreen extends StatefulWidget {
  final AppUser user;

  /// Chuyển tab trong khung chính khi mở thông báo.
  final ValueChanged<OwnerTab>? onSelectTab;

  /// Báo khung chính khi hồ sơ vừa tải lại (đổi tên / ảnh / trạng thái khóa).
  final ValueChanged<AppUser>? onUserChanged;

  const OwnerAccountScreen({super.key, required this.user, this.onSelectTab, this.onUserChanged});

  @override
  State<OwnerAccountScreen> createState() => _OwnerAccountScreenState();
}

class _OwnerAccountScreenState extends State<OwnerAccountScreen> {
  late AppUser _user = widget.user;
  IdentityVerification? _identity;
  bool _identityLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadIdentity();
  }

  @override
  void didUpdateWidget(OwnerAccountScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _user = widget.user;
  }

  Future<void> _loadIdentity() async {
    try {
      final v = await AppRepositories.identity.getMyVerification();
      if (mounted) {
        setState(() {
          _identity = v;
          _identityLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _identityLoaded = true);
    }
  }

  Future<void> _reloadUser() async {
    try {
      final fresh = await AppRepositories.auth.getProfile();
      if (!mounted) return;
      setState(() => _user = fresh);
      widget.onUserChanged?.call(fresh);
    } catch (_) {}
  }

  Future<void> _open(Widget screen, {bool reloadUser = false, bool reloadIdentity = false}) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (!mounted) return;
    if (reloadUser) _reloadUser();
    if (reloadIdentity) _loadIdentity();
  }

  Future<void> _logout() async {
    await AppRepositories.auth.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  String? get _identityLabel {
    if (!_identityLoaded) return null;
    return switch (_identity?.status) {
      null => IdentityStrings.statusNone,
      IdentityStatus.pending => IdentityStrings.statusPending,
      IdentityStatus.approved => IdentityStrings.statusApproved,
      IdentityStatus.rejected => IdentityStrings.statusRejected,
    };
  }

  @override
  Widget build(BuildContext context) {
    final accountMenu = <(IconData, String, String?, VoidCallback)>[
      (
        Icons.edit_outlined,
        ProfileStrings.editProfile,
        null,
        () => _open(EditProfileScreen(user: _user, ownerMode: true), reloadUser: true),
      ),
      (
        Icons.verified_user_outlined,
        OwnerStrings.menuVerify,
        _identityLabel,
        () => _open(const IdentityVerificationScreen(forOwner: true), reloadIdentity: true),
      ),
      (Icons.shield_outlined, OwnerStrings.menuFairPlay, null, () => _open(const FairPlayScreen())),
      (
        Icons.lock_outline,
        _user.hasPassword ? ProfileStrings.changePassword : ProfileStrings.setPassword,
        null,
        () => _open(ChangePasswordScreen(hasPassword: _user.hasPassword), reloadUser: true),
      ),
    ];
    final manageMenu = <(IconData, String, String?, VoidCallback)>[
      (Icons.account_balance_wallet_outlined, OwnerStrings.menuRevenue, null, () => _open(const OwnerFinanceScreen())),
      (Icons.star_outline, OwnerStrings.menuReviews, null, () => _open(const OwnerReviewsScreen())),
      (Icons.report_outlined, OwnerStrings.menuComplaints, null, () => _open(const OwnerComplaintsScreen())),
      (Icons.campaign_outlined, OwnerStrings.menuPromotions, null, () => _open(const OwnerPromotionsScreen())),
      (Icons.storefront_outlined, OwnerStrings.menuShop, null, () => _open(const OwnerShopScreen())),
      (Icons.notifications_outlined, OwnerStrings.menuNotifications, null, () => _open(ownerNotificationsScreen())),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0.5,
        automaticallyImplyLeading: false,
        leading: const OwnerMenuButton(),
        title: const Text(
          OwnerStrings.accountTitle,
          style: TextStyle(color: AppColors.textMain, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([_reloadUser(), _loadIdentity()]);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _header(),
            const SizedBox(height: 16),
            _section(OwnerStrings.sectionAccount, accountMenu),
            const SizedBox(height: 16),
            _section(OwnerStrings.sectionManage, manageMenu),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _logout,
              icon: const Icon(Icons.logout, color: Colors.red),
              label: const Text(
                CommonStrings.logout,
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.red),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
    child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 12)),
  );

  Widget _header() {
    final user = _user;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(user: user, radius: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.fullName,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.textMain),
                ),
                if (user.username.isNotEmpty)
                  Text('@${user.username}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                if (user.email.isNotEmpty)
                  Text(user.email, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _chip(OwnerStrings.roleOwner, AppColors.lightGreen, AppColors.darkGreen),
                    _chip(OwnerStrings.fairPlayChip(user.fairPlayScore), AppColors.lightGreen, AppColors.darkGreen),
                    if (!user.isActive) _chip(OwnerStrings.accountLocked, const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String title, List<(IconData, String, String?, VoidCallback)> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textSecondary, fontSize: 13),
          ),
        ),
        Material(
          color: AppColors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.cardBorder),
          ),
          child: Column(
            children: [
              for (final (icon, label, subtitle, onTap) in items)
                ListTile(
                  leading: Icon(icon, color: AppColors.primaryGreen),
                  title: Text(label),
                  subtitle: subtitle == null ? null : Text(subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onTap,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
