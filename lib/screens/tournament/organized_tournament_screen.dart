import 'package:flutter/material.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../core/strings/organizer_strings.dart';
import '../../core/strings/player_tournament_strings.dart';
import '../../core/utils/formatters.dart';
import '../../data/app_repositories.dart';
import '../../data/repositories/tournament_repository.dart';
import '../../models/organized_tournament.dart';
import '../../models/tournament_listing.dart';
import '../../theme/app_colors.dart';
import '../../widgets/tournament/organizer_match_sections.dart';
import '../../widgets/tournament/organizer_sections.dart';
import 'organized_tournaments_tab.dart';

/// Xem một giải tôi tổ chức (hoặc giải tại cơ sở của chủ sân). Mobile CHỈ XEM (chốt 04/12/2026):
/// tạo giải, sửa, hủy, mời, điểm danh, sinh sơ đồ, xếp sân, nhập tỉ số, xử lý khiếu nại… đều làm trên Web.
/// Ngoại lệ: chủ sân vẫn giữ / trả ca sân cho giải người khác tổ chức tại cơ sở mình.
class OrganizedTournamentScreen extends StatefulWidget {
  final String tournamentId;

  /// Chủ sân: thêm mục giữ / trả ca sân cho giải người khác tổ chức tại cơ sở mình.
  final bool ownerMode;

  const OrganizedTournamentScreen({super.key, required this.tournamentId, this.ownerMode = false});

  @override
  State<OrganizedTournamentScreen> createState() => _OrganizedTournamentScreenState();
}

class _OrganizedTournamentScreenState extends State<OrganizedTournamentScreen> {
  OrganizedTournament? _t;
  String? _error;

  /// Tăng sau khi chủ sân giữ / trả ca để lịch sân tải lại.
  int _scheduleRevision = 0;
  Set<String> _heldCourts = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final t = await AppRepositories.hostTournament.getDetail(widget.tournamentId);
      if (mounted) setState(() => _t = t);
    } on TournamentException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0.5,
        iconTheme: const IconThemeData(color: AppColors.textMain),
        title: const Text(
          OrganizerStrings.manageTitle,
          style: TextStyle(color: AppColors.textMain, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: t == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!, style: const TextStyle(color: AppColors.textSecondary)),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                children: _content(t),
              ),
            ),
    );
  }

  List<Widget> _content(OrganizedTournament t) {
    return [
      Text(
        t.name,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textMain),
      ),
      const SizedBox(height: 6),
      OrganizedStatusChip(tournament: t),
      if (t.isPendingApproval)
        _banner(OrganizerStrings.pendingBanner, const Color(0xFFFEF3C7), const Color(0xFF92400E)),
      if (t.isRejected)
        _banner(OrganizerStrings.rejectedBanner(t.approvalNote), const Color(0xFFFEE2E2), const Color(0xFF991B1B)),
      if (t.isCancelled)
        _banner(
          OrganizerStrings.cancelledBanner(t.cancellationReason),
          const Color(0xFFFEE2E2),
          const Color(0xFF991B1B),
        ),
      if (t.purpose == TournamentPurpose.internal)
        _banner(OrganizerStrings.internalBanner, const Color(0xFFF5F3FF), const Color(0xFF5B21B6)),
      const SizedBox(height: 12),
      _card([
        _row(PlayerTournamentStrings.venue, [t.facilityName, t.facilityAddress].where((s) => s.isNotEmpty).join(' • ')),
        if (t.sportName.isNotEmpty) _row(OrganizerStrings.sport, t.sportName),
        _row(PlayerTournamentStrings.playTime, PlayerTournamentStrings.dateRange(t.start, t.end)),
        if (t.deadline != null) _row(PlayerTournamentStrings.regDeadline, Formatters.date(t.deadline!)),
        if (t.tier != null) _row(PlayerTournamentStrings.tierTitle, t.tier!.label),
        if (t.purpose != null) _row(PlayerTournamentStrings.purposeTitle, t.purpose!.label),
        _row(OrganizerStrings.type, t.type.label),
        _row(OrganizerStrings.participants, '${t.registeredCount}/${t.maxParticipants}'),
        if (t.format != null) _row(PlayerTournamentStrings.formatTitle, t.format!.label),
        _row(PlayerTournamentStrings.entryFee, PlayerTournamentStrings.fee(t.entryFee)),
        if (t.tier != null && t.tier != TournamentTier.amateur)
          _row(
            PlayerTournamentStrings.eloTitle,
            PlayerTournamentStrings.eloCondition(t.minRating, t.maxRating, t.minRatedMatches),
          ),
        _row(
          OrganizerStrings.prizes,
          t.prizes.isEmpty
              ? OrganizerStrings.noPrizes
              : '${t.prizes.map((p) => '${p.position} ${Formatters.vnd(p.amount)}').join(' • ')} ${OrganizerStrings.prizeTotal(t.prizeTotal)}',
        ),
      ]),
      if (t.description.isNotEmpty) ...[
        const SizedBox(height: 12),
        _card([
          Text(PlayerTournamentStrings.introTitle, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(t.description, style: const TextStyle(fontSize: 13, color: AppColors.textMain)),
        ]),
      ],
      if (t.requestedSchedule.isNotEmpty) ...[
        const SizedBox(height: 12),
        _card([
          const Text(OrganizerStrings.requestedSchedule, style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          for (final r in t.requestedSchedule)
            Text(
              '${r.date == null ? '' : Formatters.date(r.date!)} • '
              '${r.startTime != null && r.endTime != null ? '${r.startTime}–${r.endTime}' : r.session.label} • '
              '${r.courtCount} ${OrganizerStrings.courtCount.toLowerCase()}',
              style: const TextStyle(fontSize: 13),
            ),
        ]),
      ],
      const SizedBox(height: 12),
      _card([
        const Text(OrganizerStrings.sentDocuments, style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        if (t.documents.isEmpty)
          const Text(OrganizerStrings.noDocuments, style: TextStyle(fontSize: 13, color: AppColors.textSecondary))
        else
          for (final d in t.documents)
            TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
              onPressed: () => launchUrl(Uri.parse(d.url), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18, color: Colors.red),
              label: Text(d.name),
            ),
      ]),
      if (!t.isOrganizer)
        _banner(
          OrganizerStrings.atFacilityNote(t.organizerName.isEmpty ? OrganizerStrings.someoneElse : t.organizerName),
          const Color(0xFFEFF6FF),
          const Color(0xFF1E3A8A),
        ),
      OrganizerOverviewPanel(tournament: t),
      if (widget.ownerMode && !t.isOrganizer && !t.isClosed && !t.isPendingApproval && !t.isRejected && t.facilityId.isNotEmpty)
        CourtBlockSection(
          tournament: t,
          heldCourtNames: _heldCourts,
          onChanged: () => setState(() => _scheduleRevision++),
        ),
      if (!t.isPendingApproval && !t.isRejected)
        CourtScheduleSection(
          key: ValueKey('schedule-${t.status}-$_scheduleRevision'),
          tournament: t,
          onHeldCourts: (names) {
            if (mounted && names.length != _heldCourts.length) setState(() => _heldCourts = names);
          },
        )
      else if (t.isPendingApproval)
        scheduleEmptyCard(),
      if (!t.isOpen && !t.isPendingApproval && !t.isRejected)
        TournamentStandingsSection(key: ValueKey('standings-${t.status}'), tournamentId: t.id),
      if (t.isOrganizer)
        _banner(OrganizerStrings.manageOnWeb, const Color(0xFFF1F5F9), AppColors.textSecondary),
    ];
  }

  Widget _banner(String text, Color bg, Color fg) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg),
    ),
  );

  Widget _card(List<Widget> children) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.cardBorder),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMain),
          ),
        ),
      ],
    ),
  );
}
