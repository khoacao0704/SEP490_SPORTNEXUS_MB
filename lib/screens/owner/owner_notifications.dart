import 'package:flutter/material.dart';

import '../../models/app_notification.dart';
import '../notification/notifications_screen.dart';

/// Tab của khung Chủ sân (Tổng quan, Lịch, Quét QR, Cơ sở, Tài khoản).
enum OwnerTab { overview, schedule, scan, facilities, account }

/// Hộp thư thông báo của Chủ sân: chỉ các nhóm của Chủ sân. Như Web (chốt 04/12/2026): bấm vào chỉ đánh dấu
/// đã đọc, không chuyển trang.
Widget ownerNotificationsScreen() => NotificationsScreen(
  categories: NotificationCategory.ownerCategories,
  onOpen: (_, _) async {},
);
