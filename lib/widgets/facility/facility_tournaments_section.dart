import 'package:flutter/material.dart';

import '../../core/strings/facility_strings.dart';
import '../../core/utils/formatters.dart';
import '../../data/app_repositories.dart';
import '../../models/tournament_listing.dart';
import '../../screens/tournament/tournament_detail_screen.dart';
import '../../theme/app_colors.dart';

/// Khối "Giải đấu tại sân này" ở chi tiết cơ sở (như Web): tối đa 5 giải, nút "Xem" mở chi tiết giải.
/// Lỗi hoặc không có giải thì ẩn.
class FacilityTournamentsSection extends StatefulWidget {
  final String facilityId;

  const FacilityTournamentsSection({super.key, required this.facilityId});

  static const int maxShown = 5;

  @override
  State<FacilityTournamentsSection> createState() =>
      _FacilityTournamentsSectionState();
}

class _FacilityTournamentsSectionState
    extends State<FacilityTournamentsSection> {
  List<TournamentListItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await AppRepositories.playerTournament
          .getFacilityTournaments(widget.facilityId);
      if (mounted) setState(() => _items = items);
    } catch (_) {
      // Lỗi thì ẩn khối (như Web).
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              FacilityStrings.tournamentsHere(_items.length),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textMain,
              ),
            ),
            const SizedBox(height: 6),
            for (final t in _items.take(FacilityTournamentsSection.maxShown))
              _row(t),
          ],
        ),
      ),
    );
  }

  Widget _row(TournamentListItem t) {
    final start = t.startDate;
    final sub = [
      if (t.sportName.isNotEmpty)
        t.sportName
      else if (t.sport != null)
        t.sport!.label,
      start == null ? '—' : Formatters.date(start),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          const Icon(Icons.emoji_events, color: Color(0xFFCA8A04)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  sub,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => TournamentDetailScreen(tournamentId: t.id),
              ),
            ),
            child: const Text(FacilityStrings.viewTournament),
          ),
        ],
      ),
    );
  }
}
