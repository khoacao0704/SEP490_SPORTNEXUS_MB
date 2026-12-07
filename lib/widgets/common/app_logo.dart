import 'package:flutter/material.dart';

/// Logo SportNexus (ảnh nền trắng, đã gồm chữ "SportNexus"), dùng ở màn mở app, đăng nhập, thanh trên, menu.
class AppLogo extends StatelessWidget {
  final double size;

  const AppLogo({super.key, this.size = 40});

  static const String assetPath = 'assets/icon/sportnexus_logo_zoom.png';

  @override
  Widget build(BuildContext context) {
    // Bo góc nhẹ để nền trắng của ảnh thành ô gọn khi đặt trên nền không trắng.
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.18),
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'SportNexus',
      ),
    );
  }
}
