import 'package:flutter/material.dart';
import '../../data/app_repositories.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common/app_logo.dart';
import 'login_screen.dart';
import 'role_router.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    await Future.delayed(const Duration(seconds: 1)); // Short delay for splash
    var user = await AppRepositories.auth.getCurrentUser();
    if (user != null && !isRoleAllowedOnMobile(user.role)) {
      await AppRepositories.auth.logout(revoke: false);
      user = null;
    }

    if (!mounted) return;

    if (user != null) {
      goToHome(context, user);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Logo đã gồm chữ "SportNexus" nên không hiện thêm dòng tên.
            const AppLogo(size: 200),
            const SizedBox(height: 24),
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryGreen),
            ),
          ],
        ),
      ),
    );
  }
}
