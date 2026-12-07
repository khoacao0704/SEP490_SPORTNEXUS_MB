import 'package:flutter/material.dart';

import '../../core/strings/auth_strings.dart';
import '../../models/app_user.dart';
import '../../models/user_role.dart';
import '../main/main_navigation_screen.dart';
import '../owner/owner_main_screen.dart';
import 'add_phone_screen.dart';
import 'onboarding_gate_screen.dart';

/// App mobile chỉ dành cho Player và Chủ sân; Admin dùng Web Portal.
bool isRoleAllowedOnMobile(UserRole role) => role != UserRole.admin;

/// Màn hình chính tương ứng với role sau khi đăng nhập.
/// Chỉ gọi khi [isRoleAllowedOnMobile] trả về true.
Widget homeScreenFor(AppUser user) {
  switch (user.role) {
    case UserRole.player:
      return const MainNavigationScreen();
    case UserRole.courtOwner:
      return OwnerMainScreen(user: user);
    case UserRole.admin:
      throw StateError('Admin không sử dụng app mobile');
  }
}

/// Xóa toàn bộ stack (login, OTP...) và vào màn hình chính theo role.
/// Người chơi chưa làm khảo sát phải làm trước ([OnboardingGateScreen]).
/// Tài khoản chưa có SĐT (Google / Facebook): chỉ NHẮC bổ sung (như Web, chốt 04/12/2026), không chặn vào app.
void goToHome(BuildContext context, AppUser user) {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  navigator.pushAndRemoveUntil(
    MaterialPageRoute(
      builder: (_) => user.role == UserRole.player
          ? OnboardingGateScreen(user: user)
          : homeScreenFor(user),
    ),
    (_) => false,
  );
  if (user.needsPhone && messenger != null) {
    // Đợi màn chính dựng xong (có Scaffold) rồi mới nhắc.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!messenger.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text(AuthStrings.addPhoneReminder),
            duration: const Duration(seconds: 8),
            action: SnackBarAction(
              label: AuthStrings.addPhoneAction,
              onPressed: () => navigator.push(
                MaterialPageRoute(builder: (_) => const AddPhoneScreen()),
              ),
            ),
          ),
        );
    });
  }
}
