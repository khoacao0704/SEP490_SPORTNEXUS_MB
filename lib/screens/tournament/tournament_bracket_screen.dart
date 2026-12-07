import 'package:flutter/material.dart';
import '../../core/strings/player_tournament_strings.dart';
import '../../core/utils/formatters.dart';
import '../../models/tournament_listing.dart';
import '../../theme/app_colors.dart';

// Widget sơ đồ dùng chung cho màn xem giải tôi tạo. Màn sơ đồ riêng phía Player đã bỏ (như Web, chốt 04/12/2026).

/// Gom theo bảng (vòng bảng) hoặc tên vòng (loại trực tiếp), giữ thứ tự xuất hiện (BE trả mảng phẳng).
List<({String name, List<BracketMatch> matches})> groupBracketRounds(List<BracketMatch> matches) {
    final order = <String>[];
    final byRound = <String, List<BracketMatch>>{};
    for (final m in matches) {
      final key = m.stage == MatchStage.group && m.groupName.isNotEmpty
          ? PlayerTournamentStrings.groupHeading(m.groupName)
          : m.roundName;
      if (!byRound.containsKey(key)) order.add(key);
      byRound.putIfAbsent(key, () => []).add(m);
    }
    return [for (final name in order) (name: name, matches: byRound[name]!)];
}

/// Một trận trong sơ đồ: hai bên, tỉ số, người thắng, sân / giờ.
/// [absent]: tên các bên chưa điểm danh (màn BTC hiện chữ "chưa điểm danh").
class BracketMatchCard extends StatelessWidget {
  final BracketMatch match;
  final Set<String> absent;

  /// Bấm để nhập tỉ số (màn BTC); null = chỉ xem.
  final VoidCallback? onTap;

  const BracketMatchCard({super.key, required this.match, this.absent = const {}, this.onTap});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final start = m.start;
    final card = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: onTap != null ? AppColors.primaryGreen : AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _side(m.sideA, [for (final s in m.scores) s.a], m.isFinished && m.winner == m.sideA),
          const Divider(height: 12, color: AppColors.divider),
          _side(m.sideB, [for (final s in m.scores) s.b], m.isFinished && m.winner == m.sideB),
          if (m.resultType != MatchResultType.normal) ...[
            const SizedBox(height: 6),
            Text(
              m.resultType.label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.tagOrangeText),
            ),
          ],
          if (start != null || m.courtName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (start != null) '${Formatters.time(start)} ${Formatters.weekdayDayMonth(start)}',
                if (m.courtName.isNotEmpty) m.courtName,
              ].join(' • '),
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap, child: card),
      ),
    );
  }

  Widget _side(String name, List<int> scores, bool winner) {
    final unknown = name == BracketMatch.unknownSide;
    return Row(
      children: [
        if (winner) const Icon(Icons.emoji_events, size: 16, color: Colors.amber) else const SizedBox(width: 16),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            unknown
                ? 'Chưa xác định'
                : absent.contains(name) && match.winner == null
                ? '$name (chưa điểm danh)'
                : name,
            style: TextStyle(
              fontWeight: winner ? FontWeight.bold : FontWeight.w500,
              color: unknown ? AppColors.textSecondary : AppColors.textMain,
              fontStyle: unknown ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ),
        for (final s in scores)
          SizedBox(
            width: 28,
            child: Text(
              '$s',
              textAlign: TextAlign.end,
              style: TextStyle(fontWeight: winner ? FontWeight.bold : FontWeight.normal),
            ),
          ),
      ],
    );
  }
}

/// Bảng xếp hạng một bảng đấu: hạng, tên, số trận, thắng-hoà-thua, hiệu số, điểm.
/// Bảng xếp hạng một bảng (dùng ở màn sơ đồ và màn BTC).
class StandingTable extends StatelessWidget {
  final StandingGroup group;

  const StandingTable({super.key, required this.group});

  @override
  Widget build(BuildContext context) {
    const head = TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textSecondary);
    Widget cell(String text, {TextStyle? style, double width = 30}) =>
        SizedBox(width: width, child: Text(text, textAlign: TextAlign.center, style: style));
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (group.name.isNotEmpty) ...[
            Text(
              PlayerTournamentStrings.groupHeading(group.name),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              cell('#', style: head, width: 24),
              const Expanded(child: Text(PlayerTournamentStrings.standingName, style: head)),
              cell(PlayerTournamentStrings.standingPlayed, style: head),
              cell(PlayerTournamentStrings.standingRecord, style: head, width: 56),
              cell(PlayerTournamentStrings.standingDiff, style: head, width: 36),
              cell(PlayerTournamentStrings.standingPoints, style: head, width: 36),
            ],
          ),
          const Divider(height: 12, color: AppColors.divider),
          for (final r in group.rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  cell('${r.position}', width: 24),
                  Expanded(child: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  cell('${r.played}'),
                  cell('${r.won}-${r.drawn}-${r.lost}', width: 56),
                  cell(r.difference > 0 ? '+${r.difference}' : '${r.difference}', width: 36),
                  cell('${r.points}', width: 36, style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
