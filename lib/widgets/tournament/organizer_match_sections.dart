import 'package:flutter/material.dart';

import '../../core/strings/match_strings.dart';
import '../../core/utils/formatters.dart';
import '../../data/app_repositories.dart';
import '../../data/repositories/tournament_repository.dart';
import '../../models/match_scoring.dart';
import '../../models/owner_court.dart';
import '../../models/organized_tournament.dart';
import '../../models/tournament_listing.dart';
import '../../screens/tournament/tournament_bracket_screen.dart';
import '../../theme/app_colors.dart';

// Các mục thi đấu của BTC (giải đấu đợt 4): lịch sân, xếp sân & trọng tài, bảng xếp hạng, khiếu nại kết quả.

void _toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? Colors.red : null));
}

const TextStyle _titleStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textMain);
const TextStyle _mutedStyle = TextStyle(fontSize: 12, color: AppColors.textSecondary);

Widget _card(List<Widget> children) => Container(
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

String _sideName(String name) => name == BracketMatch.unknownSide ? MatchStrings.tbd : name;

// ======================= Lịch sân & lịch thi đấu (chỉ xem) =======================

/// Khung lịch khi giải chưa thể có lịch (đang chờ duyệt): chỉ báo "Tạm thời chưa có lịch đấu".
Widget scheduleEmptyCard() => _card(const [
      Text(MatchStrings.scheduleTitle, style: _titleStyle),
      SizedBox(height: 8),
      Text(MatchStrings.scheduleEmpty, style: _mutedStyle),
    ]);

/// "Lịch sân & lịch thi đấu" theo ngày: sân đang giữ cho giải, trận nào đá sân nào lúc mấy giờ. Chỉ xem.
class CourtScheduleSection extends StatefulWidget {
  final OrganizedTournament tournament;

  /// Báo tên sân đang có ca giữ cho giải (để form giữ ca đánh dấu).
  final ValueChanged<Set<String>>? onHeldCourts;

  const CourtScheduleSection({super.key, required this.tournament, this.onHeldCourts});

  @override
  State<CourtScheduleSection> createState() => _CourtScheduleSectionState();
}

class _CourtScheduleSectionState extends State<CourtScheduleSection> {
  CourtSchedule? _schedule;
  List<BracketMatch> _matches = const [];
  String? _error;

  OrganizedTournament get _t => widget.tournament;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = AppRepositories.hostTournament;
    try {
      final schedule = await repo.getCourtSchedule(_t.id);
      var matches = const <BracketMatch>[];
      try {
        matches = await repo.getBracket(_t.id);
      } on TournamentException {
        // Chưa có sơ đồ: chỉ hiện ca đang giữ.
      }
      if (!mounted) return;
      widget.onHeldCourts?.call({for (final b in schedule.blocks) b.courtName});
      setState(() {
        _schedule = schedule;
        _matches = [for (final m in matches) if (m.id.isNotEmpty) m];
        _error = null;
      });
    } on TournamentException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final schedule = _schedule;
    if (schedule == null) {
      return _error == null ? const SizedBox.shrink() : _card([Text(_error!, style: const TextStyle(color: Colors.red))]);
    }
    return _card([
      const Text(MatchStrings.scheduleTitle, style: _titleStyle),
      const SizedBox(height: 4),
      const Text(MatchStrings.courtHint, style: _mutedStyle),
      const SizedBox(height: 8),
      ..._days(schedule),
    ]);
  }

  /// "Vòng 1: A vs B"; chưa có sơ đồ thì chỉ tên vòng, không có gì thì "Chờ xác định".
  static String _matchTitle(ScheduledMatch sm, BracketMatch? m) {
    final round = sm.roundName.isNotEmpty ? sm.roundName : (m?.roundName ?? '');
    final versus = m == null ? '' : MatchStrings.versus(_sideName(m.sideA), _sideName(m.sideB));
    if (round.isEmpty) return versus.isEmpty ? MatchStrings.tbd : versus;
    return versus.isEmpty ? round : '$round: $versus';
  }

  List<Widget> _days(CourtSchedule s) {
    DateTime key(DateTime d) => DateTime(d.year, d.month, d.day);
    final days = <DateTime>{for (final b in s.blocks) key(b.start), for (final m in s.matches) key(m.start)}.toList()
      ..sort();
    final byId = {for (final m in _matches) m.id: m};
    final facility = _t.facilityName.trim();
    return [
      // Chưa xếp trận nào: báo chưa có lịch đấu (ca đang giữ, nếu có, vẫn hiện bên dưới).
      if (s.matches.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(MatchStrings.scheduleEmpty, style: _mutedStyle),
        ),
      for (final day in days)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(Formatters.weekdayDayMonth(day), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(MatchStrings.heldCourts, style: _mutedStyle),
                  if (!s.blocks.any((b) => key(b.start) == day))
                    const Text(MatchStrings.none, style: _mutedStyle)
                  else
                    for (final b in s.blocks.where((b) => key(b.start) == day).toList()
                      ..sort((x, y) => x.start.compareTo(y.start)))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          MatchStrings.block(b.courtName, b.start, b.end, b.slotCount),
                          style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                        ),
                      ),
                ],
              ),
              const SizedBox(height: 6),
              if (s.matches.isNotEmpty && !s.matches.any((m) => key(m.start) == day))
                const Text(MatchStrings.noMatchesToday, style: _mutedStyle)
              else
                // Mỗi trận: ai gặp ai, rồi giờ • sân con • chi nhánh.
                for (final sm in s.matches.where((m) => key(m.start) == day).toList()
                  ..sort((x, y) => x.start.compareTo(y.start)))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _matchTitle(sm, byId[sm.matchId]),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          [
                            sm.end == null
                                ? Formatters.time(sm.start)
                                : '${Formatters.time(sm.start)} – ${Formatters.time(sm.end!)}',
                            sm.courtName,
                            if (facility.isNotEmpty) facility,
                            if (sm.isFinished) MatchStrings.done,
                          ].where((x) => x.trim().isNotEmpty).join(' • '),
                          style: _mutedStyle,
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
    ];
  }
}

// ======================= Bảng xếp hạng =======================

/// Bảng xếp hạng vòng bảng / vòng tròn (ẩn khi không có).
class TournamentStandingsSection extends StatefulWidget {
  final String tournamentId;

  const TournamentStandingsSection({super.key, required this.tournamentId});

  @override
  State<TournamentStandingsSection> createState() => _TournamentStandingsSectionState();
}

class _TournamentStandingsSectionState extends State<TournamentStandingsSection> {
  List<StandingGroup> _groups = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final groups = await AppRepositories.playerTournament.getStandings(widget.tournamentId);
      if (mounted) setState(() => _groups = [for (final g in groups) if (g.rows.isNotEmpty) g]);
    } catch (_) {
      // Không có bảng xếp hạng (loại trực tiếp) hoặc lỗi tải: ẩn mục.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_groups.isEmpty) return const SizedBox.shrink();
    return _card([
      const Text(MatchStrings.standingsTitle, style: _titleStyle),
      const SizedBox(height: 8),
      for (final g in _groups) StandingTable(group: g),
    ]);
  }
}

/// Khung "Nhà vô địch" khi giải đã kết thúc: người thắng trận cuối cùng.
Widget? championBanner(OrganizedTournament t, List<BracketMatch> bracket) {
  if (!t.isFinished || bracket.isEmpty) return null;
  final last = groupBracketRounds(bracket).last.matches.first;
  final winner = last.winner;
  if (winner == null || winner.isEmpty || winner == BracketMatch.unknownSide) return null;
  return Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFB45309)]),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        const Icon(Icons.emoji_events, color: Colors.white, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            MatchStrings.champion(winner),
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
}


// ======================= Chủ sân giữ / trả ca cho giải =======================

/// Chủ sân chọn sân, ngày, giờ → Giữ sân cho giải (ca đã có khách bị bỏ qua, hiện trong danh sách xung đột);
/// Trả ca: bỏ trống sân và giờ = trả mọi ca chưa tới giờ của giải (như CourtBlockForm của Web).
class CourtBlockSection extends StatefulWidget {
  final OrganizedTournament tournament;

  /// Gọi sau khi giữ / trả để tải lại lịch sân.
  final VoidCallback onChanged;

  /// Tên sân đang có ca giữ cho giải (đánh dấu "✓ đã giữ").
  final Set<String> heldCourtNames;

  const CourtBlockSection({
    super.key,
    required this.tournament,
    required this.onChanged,
    this.heldCourtNames = const {},
  });

  @override
  State<CourtBlockSection> createState() => _CourtBlockSectionState();
}

class _CourtBlockSectionState extends State<CourtBlockSection> {
  List<OwnerCourt>? _courts;
  final Set<String> _picked = {};
  late DateTime _from;
  late DateTime _to;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  String? _busy;
  List<CourtBlockConflict> _conflicts = const [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = widget.tournament.start;
    final end = widget.tournament.end;
    // Mặc định các ngày thi đấu của giải (không lùi về trước hôm nay).
    _from = start != null && start.isAfter(today) ? DateTime(start.year, start.month, start.day) : today;
    _to = end != null && end.isAfter(_from) ? DateTime(end.year, end.month, end.day) : _from;
    _loadCourts();
  }

  Future<void> _loadCourts() async {
    try {
      final courts = await AppRepositories.owner.getCourts(widget.tournament.facilityId);
      if (mounted) setState(() => _courts = courts);
    } catch (_) {
      if (mounted) setState(() => _courts = const []);
    }
  }

  static String? _hhmm(TimeOfDay? t) =>
      t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickDate(bool from) async {
    final initial = from ? _from : _to;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.subtract(const Duration(days: 365)),
      lastDate: initial.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() => from ? _from = picked : _to = picked);
  }

  Future<void> _pickTime(bool start) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: (start ? _startTime : _endTime) ?? TimeOfDay(hour: start ? 8 : 22, minute: 0),
    );
    if (picked != null) setState(() => start ? _startTime = picked : _endTime = picked);
  }

  Future<void> _run(bool block) async {
    if (_to.isBefore(_from)) {
      _toast(context, MatchStrings.dateOrder, error: true);
      return;
    }
    if (block && _picked.isEmpty) {
      _toast(context, MatchStrings.pickCourt, error: true);
      return;
    }
    final request = CourtBlockRequest(
      courtIds: _picked.toList(),
      dateFrom: _from,
      dateTo: _to,
      startTime: _hhmm(_startTime),
      endTime: _hhmm(_endTime),
    );
    setState(() => _busy = block ? 'block' : 'release');
    try {
      final repo = AppRepositories.hostTournament;
      final r = block
          ? await repo.blockCourts(widget.tournament.id, request)
          : await repo.releaseCourts(widget.tournament.id, request);
      if (!mounted) return;
      setState(() => _conflicts = r.conflicts);
      _toast(context, block ? MatchStrings.blocked(r.slots, r.alreadyBlocked) : MatchStrings.released(r.slots));
      widget.onChanged();
    } on TournamentException catch (e) {
      if (mounted) _toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final courts = _courts;
    Widget pickButton(String label, String value, VoidCallback onTap, {VoidCallback? onClear}) => Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        OutlinedButton(onPressed: onTap, child: Text(value)),
        if (onClear != null)
          IconButton(icon: const Icon(Icons.close, size: 18), tooltip: MatchStrings.anyTime, onPressed: onClear),
      ],
    );
    return _card([
      const Text(MatchStrings.blockTitle, style: _titleStyle),
      const SizedBox(height: 8),
      if (courts == null)
        const Center(child: CircularProgressIndicator())
      else if (courts.isEmpty)
        const Text(MatchStrings.noCourts, style: _mutedStyle)
      else
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final c in courts)
              FilterChip(
                label: Text('${c.name}${widget.heldCourtNames.contains(c.name) ? MatchStrings.heldMark : ''}'),
                selected: _picked.contains(c.id),
                onSelected: (on) => setState(() => on ? _picked.add(c.id) : _picked.remove(c.id)),
              ),
          ],
        ),
      const SizedBox(height: 8),
      pickButton(MatchStrings.fromDate, Formatters.date(_from), () => _pickDate(true)),
      pickButton(MatchStrings.toDate, Formatters.date(_to), () => _pickDate(false)),
      pickButton(
        MatchStrings.fromTime,
        _hhmm(_startTime) ?? MatchStrings.anyTime,
        () => _pickTime(true),
        onClear: _startTime == null ? null : () => setState(() => _startTime = null),
      ),
      pickButton(
        MatchStrings.toTime,
        _hhmm(_endTime) ?? MatchStrings.anyTime,
        () => _pickTime(false),
        onClear: _endTime == null ? null : () => setState(() => _endTime = null),
      ),
      const SizedBox(height: 6),
      const Text(MatchStrings.releaseHint, style: _mutedStyle),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        children: [
          OutlinedButton(onPressed: _busy != null ? null : () => _run(false), child: const Text(MatchStrings.release)),
          ElevatedButton(
            onPressed: _busy != null ? null : () => _run(true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: AppColors.white),
            child: const Text(MatchStrings.blockAction),
          ),
        ],
      ),
      if (_conflicts.isNotEmpty)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(10)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                MatchStrings.conflictsTitle(_conflicts.length),
                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFB91C1C)),
              ),
              for (final c in _conflicts.take(8))
                Text(
                  [
                    c.courtName,
                    if (c.start != null) Formatters.dateTime(c.start!),
                    if (c.reason.isNotEmpty) c.reason,
                  ].join(' • '),
                  style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C)),
                ),
            ],
          ),
        ),
    ]);
  }
}
