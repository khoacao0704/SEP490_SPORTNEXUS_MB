import 'package:flutter/material.dart';

import '../../core/strings/home_recommend_strings.dart';
import '../../core/utils/formatters.dart';
import '../../data/app_repositories.dart';
import '../../models/booking.dart';
import '../../models/lfg_match.dart';
import '../../models/tournament_listing.dart';
import '../../screens/booking/split_booking_screen.dart';
import '../../screens/lfg/lfg_match_detail_screen.dart';
import '../../screens/main/main_navigation_screen.dart';
import '../../screens/tournament/tournament_detail_screen.dart';
import '../../theme/app_colors.dart';
import '../common/section_header.dart';
import '../lfg/lfg_actions.dart';
import '../lfg/lfg_match_card.dart';

// Các khối Trang chủ như Web (chốt 04/12/2026). Mỗi khối tự ẩn khi lỗi hoặc không có dữ liệu.

Widget _block({required Widget header, required List<Widget> children}) =>
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [header, const SizedBox(height: 10), ...children],
      ),
    );

Widget _row({
  required IconData icon,
  required Color iconColor,
  required String title,
  required List<String> lines,
  required String action,
  required VoidCallback onTap,
  String? highlight,
}) => Container(
  margin: const EdgeInsets.only(bottom: 8),
  padding: const EdgeInsets.all(12),
  decoration: BoxDecoration(
    color: AppColors.white,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.cardBorder),
  ),
  child: Row(
    children: [
      Icon(icon, color: iconColor),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textMain,
              ),
            ),
            for (final line in lines.where((l) => l.isNotEmpty))
              Text(
                line,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            if (highlight != null && highlight.isNotEmpty)
              Text(
                highlight,
                style: const TextStyle(fontSize: 12, color: Color(0xFF15803D)),
              ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      OutlinedButton(onPressed: onTap, child: Text(action)),
    ],
  ),
);

/// "Đơn chia tiền đang chờ góp": đơn chia Điểm sắp tới của mình (đặt hoặc được mời) còn chờ góp.
class PendingSplitBookingsSection extends StatefulWidget {
  const PendingSplitBookingsSection({super.key});

  @override
  State<PendingSplitBookingsSection> createState() =>
      _PendingSplitBookingsSectionState();
}

class _PendingSplitBookingsSectionState
    extends State<PendingSplitBookingsSection> {
  List<Booking> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final now = DateTime.now();
      final all = await AppRepositories.booking.getMyBookings();
      if (!mounted) return;
      setState(
        () => _items = all
            .where(
              (b) =>
                  b.awaitingPayment && b.status(now) == BookingStatus.upcoming,
            )
            .toList(),
      );
    } catch (_) {
      // Ẩn khối khi lỗi.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    return _block(
      header: const SectionHeader(
        icon: Icons.group_outlined,
        title: HomeRecommendStrings.splitTitle,
      ),
      children: [
        for (final b in _items)
          _row(
            icon: Icons.payments_outlined,
            iconColor: AppColors.primaryGreen,
            title: b.facilityName,
            lines: [
              [
                b.courtName ?? '',
                b.schedule,
              ].where((s) => s.isNotEmpty).join(' • '),
            ],
            action: HomeRecommendStrings.openSplit,
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SplitBookingScreen(bookingId: b.id),
                ),
              );
              _load();
            },
          ),
      ],
    );
  }
}

/// "Kèo phù hợp với bạn": tối đa 3 kèo gợi ý; "Xem trên sàn ghép trận" mở tab Ghép trận.
class RecommendedLfgSection extends StatefulWidget {
  const RecommendedLfgSection({super.key});

  static const int maxShown = 3;

  @override
  State<RecommendedLfgSection> createState() => _RecommendedLfgSectionState();
}

class _RecommendedLfgSectionState extends State<RecommendedLfgSection> {
  List<LfgRecommendation> _items = const [];
  String? _myId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await AppRepositories.lfg.getRecommended(
        limit: RecommendedLfgSection.maxShown,
      );
      final user = await AppRepositories.auth.getCurrentUser();
      if (!mounted) return;
      setState(() {
        _items = items.take(RecommendedLfgSection.maxShown).toList();
        _myId = user?.id;
      });
    } catch (_) {
      // Ẩn khối khi lỗi.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    return _block(
      header: SectionHeader(
        icon: Icons.auto_awesome,
        title: HomeRecommendStrings.lfgTitle,
        onSeeAll: () => Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => const MainNavigationScreen(initialIndex: 1),
          ),
          (route) => false,
        ),
      ),
      children: [
        for (final rec in _items)
          LfgMatchCard(
            match: rec.match,
            now: now,
            myUserId: _myId,
            distanceKm: rec.distanceKm,
            matchScore: rec.score,
            reasons: rec.reasons,
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => LfgMatchDetailScreen(
                    matchId: rec.match.id,
                    initial: rec.match,
                  ),
                ),
              );
              _load();
            },
            onClaim: () async {
              if (await flashClaimMatch(context, rec.match) != null) _load();
            },
          ),
      ],
    );
  }
}

/// "Giải đấu hợp với bạn": tối đa 4 giải, nút "Xem giải".
class RecommendedTournamentsSection extends StatefulWidget {
  const RecommendedTournamentsSection({super.key});

  static const int limit = 4;

  @override
  State<RecommendedTournamentsSection> createState() =>
      _RecommendedTournamentsSectionState();
}

class _RecommendedTournamentsSectionState
    extends State<RecommendedTournamentsSection> {
  List<TournamentRecommendation> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await AppRepositories.playerTournament
          .getRecommendedTournaments(
            limit: RecommendedTournamentsSection.limit,
          );
      if (mounted) setState(() => _items = items);
    } catch (_) {
      // Ẩn khối khi lỗi.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    return _block(
      header: const SectionHeader(
        icon: Icons.emoji_events,
        iconColor: Color(0xFFCA8A04),
        title: HomeRecommendStrings.tournamentTitle,
      ),
      children: [
        for (final t in _items)
          _row(
            icon: Icons.emoji_events_outlined,
            iconColor: const Color(0xFFCA8A04),
            title: t.name,
            lines: [
              [
                t.sportName,
                t.facilityName,
                t.tier?.label ?? '',
                if (t.registrationDeadline case final d?)
                  HomeRecommendStrings.registrationDeadline(Formatters.date(d)),
              ].where((s) => s.isNotEmpty).join(' · '),
            ],
            highlight: t.reason,
            action: HomeRecommendStrings.viewTournament,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    TournamentDetailScreen(tournamentId: t.tournamentId),
              ),
            ),
          ),
      ],
    );
  }
}
