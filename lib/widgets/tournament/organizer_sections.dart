import 'package:flutter/material.dart';

import '../../core/strings/organizer_strings.dart';
import '../../data/app_repositories.dart';
import '../../data/repositories/tournament_repository.dart';
import '../../models/organized_tournament.dart';
import '../../models/tournament_listing.dart';
import '../../models/tournament_management.dart';
import '../../screens/tournament/tournament_bracket_screen.dart';
import '../../theme/app_colors.dart';
import 'organizer_match_sections.dart';

// Giải tôi tổ chức trên mobile CHỈ XEM (chốt 04/12/2026): tạo giải và mọi thao tác quản lý chỉ làm trên Web.

class _Card extends StatelessWidget {
  final List<Widget> children;

  const _Card({required this.children});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.cardBorder),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );
}

const TextStyle _titleStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textMain);
const TextStyle _mutedStyle = TextStyle(fontSize: 12, color: AppColors.textSecondary);

/// Người / đội tham gia (có nhãn đã điểm danh), sơ đồ thi đấu và nhà vô địch — chỉ xem.
class OrganizerOverviewPanel extends StatefulWidget {
  final OrganizedTournament tournament;

  const OrganizerOverviewPanel({super.key, required this.tournament});

  @override
  State<OrganizerOverviewPanel> createState() => _OrganizerOverviewPanelState();
}

class _OrganizerOverviewPanelState extends State<OrganizerOverviewPanel> {
  List<OrganizerParticipant>? _participants;
  List<BracketMatch> _bracket = const [];
  String? _error;

  OrganizedTournament get _t => widget.tournament;
  bool get _team => _t.type == DivisionType.premadeTeams;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(OrganizerOverviewPanel old) {
    super.didUpdateWidget(old);
    if (old.tournament.status != _t.status) _load();
  }

  Future<void> _load() async {
    final repo = AppRepositories.hostTournament;
    try {
      final participants = await repo.getParticipants(_t.id);
      var bracket = const <BracketMatch>[];
      if (!_t.isOpen) {
        try {
          bracket = await repo.getBracket(_t.id);
        } on TournamentException {
          // Chưa có sơ đồ.
        }
      }
      if (!mounted) return;
      setState(() {
        _participants = participants;
        _bracket = bracket;
        _error = null;
      });
    } on TournamentException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final participants = _participants;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Card(
          children: [
            Text(
              OrganizerStrings.participantsTitle(_team, participants?.length ?? _t.registeredCount, _t.maxParticipants),
              style: _titleStyle,
            ),
            const SizedBox(height: 8),
            if (_error != null && participants == null)
              Text(_error!, style: const TextStyle(color: Colors.red))
            else if (participants == null)
              const Center(
                child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()),
              )
            else if (participants.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: Text(OrganizerStrings.noParticipants, style: _mutedStyle)),
              )
            else
              for (final p in participants) _participantRow(p),
          ],
        ),
        ?championBanner(_t, _bracket),
        if (!_t.isOpen && !_t.isPendingApproval && !_t.isRejected) _bracketCard(participants ?? const []),
      ],
    );
  }

  Widget _participantRow(OrganizerParticipant p) {
    final sub = [
      if (p.teamName != null && p.members.isNotEmpty)
        p.members.join(', ')
      else if (p.username.isNotEmpty)
        '@${p.username}',
      if (p.paymentLabel.isNotEmpty) p.paymentLabel,
    ].join(' • ');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: p.isCheckedIn ? const Color(0xFFF0FDF4) : AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.cardBorder,
            child: Text(
              p.displayName.isEmpty ? '?' : p.displayName.characters.first,
              style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.displayName, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                if (sub.isNotEmpty) Text(sub, style: _mutedStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
                if (p.isCheckedIn)
                  const Text(
                    OrganizerStrings.checkedIn,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF15803D)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bracketCard(List<OrganizerParticipant> participants) {
    final absent = {
      for (final p in participants)
        if (!p.isCheckedIn) p.displayName,
    };
    return _Card(
      children: [
        const Text(OrganizerStrings.bracketTitle, style: _titleStyle),
        const SizedBox(height: 4),
        if (_bracket.isEmpty)
          const Text(OrganizerStrings.bracketEmpty, style: _mutedStyle)
        else
          for (final round in groupBracketRounds(_bracket)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Text(round.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            ),
            for (final m in round.matches) BracketMatchCard(match: m, absent: absent),
          ],
      ],
    );
  }
}
