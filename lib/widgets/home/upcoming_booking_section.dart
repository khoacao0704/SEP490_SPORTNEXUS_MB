import 'package:flutter/material.dart';

import '../../core/strings/home_recommend_strings.dart';
import '../../data/app_repositories.dart';
import '../../models/booking.dart';
import '../../screens/facility/facility_search_screen.dart';
import '../../screens/main/main_navigation_screen.dart';
import '../../theme/app_colors.dart';
import '../booking/booking_ticket_qr.dart';
import '../common/section_header.dart';

/// "Trận sắp diễn ra" ở Trang chủ: đơn đặt sân sắp tới gần nhất của mình (như Web "Trận đấu kế tiếp của bạn",
/// cùng nguồn với tab Lịch đặt). Đơn còn chờ góp tiền nằm ở khối "Đơn chia tiền đang chờ góp" nên không tính ở đây.
/// Lỗi tải thì ẩn khối.
class UpcomingBookingSection extends StatefulWidget {
  /// Đồng hồ (test truyền giờ cố định).
  final DateTime Function()? now;

  const UpcomingBookingSection({super.key, this.now});

  @override
  State<UpcomingBookingSection> createState() => _UpcomingBookingSectionState();
}

class _UpcomingBookingSectionState extends State<UpcomingBookingSection> {
  List<Booking>? _upcoming;
  bool _failed = false;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final now = _now();
      final all = await AppRepositories.booking.getMyBookings();
      final upcoming = all.where((b) => b.status(now) == BookingStatus.upcoming && !b.awaitingPayment).toList()
        ..sort((a, b) => a.start.compareTo(b.start));
      if (mounted) setState(() => _upcoming = upcoming);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _openSchedule() => Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(builder: (_) => const MainNavigationScreen(initialIndex: 3)),
    (route) => false,
  );

  String _countdown(Booking b, DateTime now) {
    if (!b.start.isAfter(now)) return HomeRecommendStrings.live;
    final minutes = (b.start.difference(now).inSeconds / 60).ceil();
    if (minutes < 60) return HomeRecommendStrings.startsInMinutes(minutes);
    if (minutes < 24 * 60) return HomeRecommendStrings.startsInHours(minutes ~/ 60);
    final days = DateTime(b.start.year, b.start.month, b.start.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    return HomeRecommendStrings.startsInDays(days);
  }

  String _when(Booking b, DateTime now) {
    String two(int v) => v.toString().padLeft(2, '0');
    final day = DateTime(b.start.year, b.start.month, b.start.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    final label = switch (day) {
      0 => HomeRecommendStrings.today,
      1 => HomeRecommendStrings.tomorrow,
      _ => '${two(b.start.day)}/${two(b.start.month)}',
    };
    return '$label • ${two(b.start.hour)}:${two(b.start.minute)} - ${two(b.end.hour)}:${two(b.end.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final list = _upcoming;
    if (_failed || list == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(icon: Icons.stars_rounded, title: HomeRecommendStrings.upcomingTitle, onSeeAll: _openSchedule),
          const SizedBox(height: 10),
          if (list.isEmpty) _empty() else _card(list.first, list.length - 1),
        ],
      ),
    );
  }

  Widget _empty() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.cardBorder),
    ),
    child: Column(
      children: [
        const Text(
          HomeRecommendStrings.noUpcoming,
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FacilitySearchScreen())),
          icon: const Icon(Icons.search, size: 18),
          label: const Text(HomeRecommendStrings.findCourt),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: Colors.white),
        ),
      ],
    ),
  );

  Widget _card(Booking b, int more) {
    final now = _now();
    final place = [if (b.courtName != null) b.courtName!, if (b.location.isNotEmpty) b.location].join(' • ');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1D5238), Color(0xFF0D7038)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: AppColors.primaryGreen.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Wrap: máy hẹp / chữ to thì tên sân xuống dòng thay vì tràn.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: Colors.amber.shade400, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.timer, size: 12, color: Colors.black87),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        _countdown(b, now),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                b.facilityName,
                style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            b.sportLabel,
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          ),
          if (place.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.location_on_outlined, color: Colors.white70, size: 14),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(place, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.access_time, color: Colors.amber, size: 14),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  _when(b, now),
                  style: const TextStyle(color: Colors.amber, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => showBookingTicket(context, b),
              icon: const Icon(Icons.qr_code_2, color: AppColors.primaryGreen, size: 18),
              label: const Text(
                HomeRecommendStrings.openTicket,
                style: TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.bold, fontSize: 12),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size.fromHeight(40),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          if (more > 0) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: _openSchedule,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: Text(HomeRecommendStrings.moreUpcoming(more)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
