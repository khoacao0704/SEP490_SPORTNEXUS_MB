import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/constants/lfg_rules.dart';
import '../../core/constants/vietnam_cities.dart';
import '../../core/strings/facility_strings.dart';
import '../../core/strings/lfg_strings.dart';
import '../../core/utils/formatters.dart';
import '../../data/app_repositories.dart';
import '../../data/preferred_city.dart';
import '../../data/session_store.dart';
import '../../data/repositories/facility_repository.dart';
import '../../models/booking.dart' show PlayerLookup;
import '../../models/court_type.dart';
import '../../models/facility.dart';
import '../../models/facility_search.dart';
import '../../models/lfg_match.dart';
import '../../models/player_survey.dart' show SkillLevel;
import '../../models/sport.dart';
import '../../models/team.dart';
import '../../models/time_slot.dart';
import '../../theme/app_colors.dart';
import '../../widgets/booking/invite_by_phone.dart';
import '../../widgets/facility/court_type_selector.dart';
import '../../widgets/facility/slot_picker.dart';
import '../../widgets/facility/sport_icon.dart';
import '../../widgets/lfg/lfg_actions.dart';
import '../../widgets/lfg/team_picker.dart';
import '../../widgets/review/fair_play_guard.dart';
import 'lfg_match_detail_screen.dart';
import 'lfg_payment_screen.dart';

/// Ca chọn sẵn khi mở màn tạo kèo từ chỗ khác (vd. trợ lý AI gợi ý ca để mở kèo).
class LfgCreatePreset {
  final Sport sport;
  final String facilityId;
  final String courtSlotId;
  final DateTime start;

  /// Số người cần tìm thêm (chọn hình thức có đúng số chỗ này nếu có).
  final int? slotsNeeded;

  const LfgCreatePreset({
    required this.sport,
    required this.facilityId,
    required this.courtSlotId,
    required this.start,
    this.slotsNeeded,
  });
}

/// Tạo kèo: chọn môn → hình thức → sân → khung giờ (48 giờ – 5 ngày tới) → thanh toán cọc host.
/// [preset]: chọn sẵn môn / sân / ca (người dùng vẫn xem lại, chọn trình độ, ghi chú rồi tự thanh toán).
class CreateLfgMatchScreen extends StatefulWidget {
  final LfgCreatePreset? preset;

  const CreateLfgMatchScreen({super.key, this.preset});

  @override
  State<CreateLfgMatchScreen> createState() => _CreateLfgMatchScreenState();
}

class _CreateLfgMatchScreenState extends State<CreateLfgMatchScreen> {
  Sport _sport = Sport.badminton;
  late LfgFormat _format = LfgFormat.forSport(_sport).last;
  late CourtType _courtType = _courtTypesFor(_sport).first;

  /// Hình thức chọn được (như Web, chốt 04/12/2026): môn vợt chỉ Đơn 1v1 / Đôi 2v2; bóng đá, bóng rổ bắt buộc
  /// Đội vs Đội.
  static List<LfgFormat> _formatsFor(Sport sport) => LfgFormat.forSport(sport);

  /// Kèo Đội vs Đội: chủ kèo chọn đội mình làm đội trưởng + số người mỗi đội.
  bool get _isTeamMatch => _format.isTeam && AppRepositories.lfg.supportsTeamMatch;

  /// Sân đã phân loại thì loại sân quyết định số người mỗi đội; chưa thì chủ kèo chọn.
  late int _sideSize = _defaultSideSize();
  int _defaultSideSize() =>
      _courtType.isStandard ? LfgFormat.teamSideSizes(_sport).first : _courtType.playersPerTeam;

  /// `null` khi chưa tải xong; [_teamsFailed] khi lỗi.
  List<Team>? _captainTeams;
  bool _teamsFailed = false;
  Team? _team;

  Future<void> _loadTeams() async {
    if (_captainTeams != null) return;
    if (_teamsFailed) setState(() => _teamsFailed = false);
    try {
      final teams = await loadCaptainTeams();
      if (mounted) setState(() => _captainTeams = teams);
    } catch (_) {
      if (mounted) setState(() => _teamsFailed = true);
    }
  }

  void _selectFormat(LfgFormat f) {
    setState(() {
      _format = f;
      _trimCompanions();
    });
    if (_isTeamMatch) _loadTeams();
  }

  /// Sân chưa phân loại (dữ liệu BE) thì chỉ có sân tiêu chuẩn: ẩn bước chọn số người mỗi đội.
  static List<CourtType> _courtTypesFor(Sport sport) =>
      AppRepositories.lfgFacility.supportsCourtTypes ? CourtType.forSport(sport) : const [CourtType.standard];

  /// Địa chỉ ngắn của cơ sở: quận nếu có, không thì địa chỉ đầy đủ (dữ liệu BE không tách quận).
  static String _area(Facility f) => f.district.isEmpty ? f.address : f.district;
  String _city = VietnamCities.hoChiMinh.name;
  String? _district;
  List<String> _districts = [];

  List<Facility> _facilities = [];
  bool _loadingFacilities = false;
  Facility? _facility;

  /// Cơ sở đang tạm ngưng (có khiếu nại quá hạn): vẫn hiện để chọn xem, nhưng ca xám, không tạo kèo được.
  final Set<String> _suspendedIds = {};

  bool get _facilitySuspended => _suspendedIds.contains(_facility?.id);

  void _showSuspended() => showLfgError(context, FacilityStrings.suspendedMessage);

  /// Kết quả tìm kiếm có thể chưa kèm cờ tạm ngưng: đọc lại từ chi tiết cơ sở khi người dùng chọn sân.
  Future<void> _refreshSuspension(String facilityId) async {
    final Facility fresh;
    try {
      fresh = await AppRepositories.facility.getFacility(facilityId);
    } catch (_) {
      return; // giữ cờ đang có; bước giữ ca vẫn kiểm lại
    }
    if (!mounted) return;
    setState(() {
      if (fresh.isSuspended) {
        _suspendedIds.add(facilityId);
        if (_facility?.id == facilityId) _slot = null;
      } else {
        _suspendedIds.remove(facilityId);
      }
    });
  }

  late final List<DateTime> _dates = _eligibleDates(DateTime.now());
  late DateTime _date = _dates.first;
  /// Khung giờ hợp lệ (trong cửa sổ tạo kèo) của mọi sân con trong ngày.
  List<TimeSlot> _slots = [];
  String? _court;
  bool _loadingSlots = false;
  TimeSlot? _slot;

  final _noteController = TextEditingController();
  bool _isSubmitting = false;

  /// Trình độ kèo; `null` = mọi trình độ.
  SkillLevel? _skill;


  /// Số ca liên tiếp muốn gộp (từ ca đã chọn, cùng sân con).
  int _slotCount = 1;

  /// Các ca liên tiếp còn trống trên cùng sân con, bắt đầu từ ca đã chọn (tối đa [LfgRepository.maxSlotsPerMatch]).
  List<TimeSlot> get _chainAvailable {
    final first = _slot;
    if (first == null) return const [];
    final court = _slots.where((s) => s.courtName == first.courtName).toList()..sort((a, b) => a.start.compareTo(b.start));
    final chain = <TimeSlot>[first];
    for (final s in court) {
      if (chain.length >= AppRepositories.lfg.maxSlotsPerMatch) break;
      if (s.start.isAtSameMomentAs(chain.last.end) && s.isAvailable) chain.add(s);
    }
    return chain;
  }

  /// Các ca sẽ giữ chỗ + tạo kèo.
  List<TimeSlot> get _chain {
    final available = _chainAvailable;
    return available.take(_slotCount.clamp(1, available.isEmpty ? 1 : available.length)).toList();
  }

  int get _chainPrice => _chain.fold(0, (sum, s) => sum + s.price);

  @override
  void initState() {
    super.initState();
    final preset = widget.preset;
    if (preset != null) {
      _sport = preset.sport;
      final formats = LfgFormat.forSport(preset.sport);
      _format = formats.where((f) => f.totalSlots - 1 == preset.slotsNeeded).firstOrNull ?? formats.last;
      _courtType = _courtTypesFor(preset.sport).first;
      final day = DateTime(preset.start.year, preset.start.month, preset.start.day);
      if (_dates.contains(day)) _date = day;
    }
    _start();
    _loadMe();
    if (_isTeamMatch) _loadTeams();
  }

  /// Chọn sẵn sân + ca của [CreateLfgMatchScreen.preset]; ca không còn hợp lệ (ngoài 48 giờ – 5 ngày, đã có người đặt)
  /// thì báo để người dùng tự chọn ca khác.
  Future<void> _applyPreset() async {
    final preset = widget.preset;
    if (preset == null || !mounted) return;
    var facility = _facilities.where((f) => f.id == preset.facilityId).firstOrNull;
    if (facility == null) {
      try {
        facility = await AppRepositories.facility.getFacility(preset.facilityId);
      } catch (_) {
        facility = null;
      }
      if (facility == null || !mounted) return;
      setState(() => _facilities = [facility!, ..._facilities]);
    }
    setState(() => _facility = facility);
    await Future.wait([_loadSlots(), _refreshSuspension(facility.id)]);
    if (!mounted) return;
    // Sân AI / màn khác gợi ý đang tạm ngưng: vẫn mở sân đó nhưng không chọn sẵn ca.
    if (_facilitySuspended) return _showSuspended();
    final slot = _slots.where((s) => s.id == preset.courtSlotId && s.isAvailable).firstOrNull;
    if (slot == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(LfgStrings.presetSlotUnavailable)));
      return;
    }
    setState(() {
      _court = slot.courtName;
      _slot = slot;
      _slotCount = 1;
    });
  }

  @override
  void dispose() {
    _noteController.dispose();
    _facilitySearch.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  // ---- Tìm cơ sở theo tên (như Web): gõ tới đâu lọc tới đó, đang tìm thì bỏ giới hạn khu vực ----
  final _facilitySearch = TextEditingController();
  Timer? _searchDebounce;
  String get _facilityQuery => _facilitySearch.text.trim();

  void _onFacilitySearchChanged(String _) {
    setState(() {}); // nút xóa + ẩn / hiện bộ lọc khu vực
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _loadFacilities();
    });
  }

  // ---- Người đi cùng (kèo cá nhân, khi tạo mới; chủ kèo trả hộ như Web) ----
  final List<PlayerLookup> _companions = [];
  String? _myId;

  int get _maxCompanions => _isTeamMatch ? 0 : LfgRules.maxCompanions(_format.totalSlots);

  /// Đổi sang thể thức nhỏ hơn thì cắt bớt danh sách đi cùng (như Web).
  void _trimCompanions() {
    final max = _maxCompanions;
    if (_companions.length > max) _companions.removeRange(max, _companions.length);
  }

  Future<void> _loadMe() async {
    final me = await SessionStore.readUser();
    if (mounted) setState(() => _myId = me?.id);
  }

  /// Các ngày có thể có khung giờ hợp lệ: từ ngày chứa mốc +48 giờ tới ngày chứa mốc +5 ngày.
  static List<DateTime> _eligibleDates(DateTime now) {
    final first = now.add(LfgRules.fillDeadlineBeforeStart);
    final last = now.add(LfgRules.maxCreateAhead);
    final dates = <DateTime>[];
    for (var d = DateTime(first.year, first.month, first.day); !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1)) {
      dates.add(d);
    }
    return dates;
  }

  /// Thành phố mặc định theo vị trí trong khảo sát người chơi (không có thì TP.HCM), rồi mới tải sân.
  Future<void> _start() async {
    final city = await loadPreferredCity();
    if (!mounted) return;
    if (city.name != _city) setState(() => _city = city.name);
    _loadDistricts();
    await _loadFacilities();
    _applyPreset();
  }

  /// Lỗi tải danh sách quận: bỏ trống bộ lọc quận, vẫn chọn sân bình thường.
  Future<void> _loadDistricts() async {
    List<String> districts;
    try {
      districts = await AppRepositories.lfgFacility.getDistricts(_city);
    } on FacilityException {
      districts = const [];
    }
    if (mounted) setState(() => _districts = districts);
  }

  Future<void> _loadFacilities() async {
    setState(() {
      _loadingFacilities = true;
      _facility = null;
      _slots = [];
      _slot = null;
    });
    final keyword = _facilityQuery;
    try {
      // Đang tìm theo tên: bỏ giới hạn tỉnh / quận (như Web).
      final results = await AppRepositories.facility.searchFacilities(FacilitySearchQuery(
        city: keyword.isEmpty ? _city : '',
        district: keyword.isEmpty ? _district : null,
        keyword: keyword,
        sport: _sport,
        sort: FacilitySort.rating,
      ));
      // Kết quả cũ về sau khi người dùng đã gõ tiếp: bỏ.
      if (!mounted || keyword != _facilityQuery) return;
      setState(() {
        // Team vs Team: chỉ những cơ sở có loại sân đúng số người mỗi đội.
        _facilities = results
            .map((r) => r.facility)
            .where((f) => f.offeringFor(_sport, courtType: _courtType) != null)
            .toList();
        _suspendedIds.addAll(_facilities.where((f) => f.isSuspended).map((f) => f.id));
        _loadingFacilities = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingFacilities = false);
    }
  }

  Future<void> _loadSlots() async {
    final facility = _facility;
    if (facility == null) return;
    setState(() {
      _loadingSlots = true;
      _slot = null;
    });
    try {
      final slots = await AppRepositories.lfgFacility.getTimeSlots(facility.id, _sport, _date, courtType: _courtType);
      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        _slots = slots.where((s) => LfgRules.canCreateFor(s.start, now)).toList();
        _loadingSlots = false;
        final courts = courtsOf(_slots);
        if (!courts.contains(_court)) {
          final free = freeSlotsByCourt(_slots, now);
          _court = courts.where((c) => (free[c] ?? 0) > 0).firstOrNull ?? courts.firstOrNull;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loadingSlots = false);
    }
  }

  void _selectSport(Sport sport) {
    setState(() {
      _sport = sport;
      _format = LfgFormat.forSport(sport).last;
      _courtType = _courtTypesFor(sport).first;
      _sideSize = _defaultSideSize();
      _team = null;
      _trimCompanions();
    });
    if (_isTeamMatch) _loadTeams();
    _loadFacilities();
  }

  Future<void> _pickCity() async {
    final city = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text(LfgStrings.chooseCity, style: TextStyle(fontWeight: FontWeight.bold))),
            for (final c in VietnamCities.all)
              ListTile(
                title: Text(c.name),
                trailing: c.name == _city ? const Icon(Icons.check, color: AppColors.primaryGreen) : null,
                onTap: () => Navigator.pop(sheetContext, c.name),
              ),
          ],
        ),
      ),
    );
    if (city == null || city == _city) return;
    setState(() {
      _city = city;
      _district = null;
      _districts = [];
    });
    _loadDistricts();
    _loadFacilities();
  }

  Future<void> _submit() async {
    final facility = _facility;
    final slot = _slot;
    if (facility == null || slot == null) return;
    if (_facilitySuspended) return _showSuspended();
    final team = _team;
    if (_isTeamMatch && (team == null || teamIneligibleReason(team, _sport, _sideSize) != null)) {
      showLfgError(context, LfgStrings.teamRequired);
      return;
    }
    final chain = _chain;
    final price = _chainPrice;
    // Chặn sớm lần nữa: điểm có thể đã đổi trong lúc đang ở màn này.
    if (!await ensureCanJoinLfg(context) || !mounted) return;

    setState(() => _isSubmitting = true);
    final SlotHold hold;
    try {
      hold = await AppRepositories.lfgFacility.holdSlots(chain);
    } on FacilityException catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        showLfgError(context, e.message);
        _loadSlots();
      }
      return;
    }
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final created = await Navigator.push<LfgMatch>(
      context,
      MaterialPageRoute(
        builder: (_) => LfgPaymentScreen(
          summary: LfgPaymentSummary(
            heading: LfgStrings.createTitle,
            sport: _sport,
            format: _format,
            courtType: slot.courtType,
            facilityName: '${facility.name} • ${slot.courtName}',
            district: _area(facility),
            start: slot.start,
            end: chain.last.end,
          ),
          amount: _createAmount(price),
          amountLabel: AppRepositories.lfg.hostPaysCourt ? LfgStrings.amountToPayCourt : LfgStrings.amountToPay,
          expiresAt: hold.expiresAt,
          onConfirm: () => AppRepositories.lfg.createMatch(
            hold: hold,
            facility: facility,
            format: _format,
            note: _noteController.text,
            skillLevel: _skill,
            hostTeamId: _isTeamMatch ? team?.id : null,
            sideSize: _isTeamMatch ? _sideSize : null,
            friends: _isTeamMatch ? const [] : List.of(_companions),
          ),
          onRelease: () => AppRepositories.lfgFacility.releaseHold(hold.holdId),
        ),
      ),
    );
    if (created == null || !mounted) {
      _loadSlots();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(LfgStrings.createSuccess), backgroundColor: AppColors.primaryGreen),
    );
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => LfgMatchDetailScreen(matchId: created.id, initial: created)),
    );
  }

  /// Số người mỗi đội (khi sân chưa phân loại) + dropdown chọn đội đại diện.
  List<Widget> _buildTeamSection() {
    final teams = _captainTeams;
    return [
      if (_courtType.isStandard) ...[
        const SizedBox(height: 18),
        _title(LfgStrings.stepSideSize),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final n in LfgFormat.teamSideSizes(_sport))
              _chip(label: LfgStrings.sideSizeLabel(n), selected: n == _sideSize, onTap: () => setState(() => _sideSize = n)),
          ],
        ),
      ],
      const SizedBox(height: 18),
      _title(LfgStrings.pickTeamTitle),
      if (teams != null)
        CaptainTeamDropdown(
          teams: teams,
          sport: _sport,
          sideSize: _sideSize,
          selectedId: _team?.id,
          onChanged: (t) => setState(() => _team = t),
        )
      else if (_teamsFailed)
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(LfgStrings.teamsLoadError, style: TextStyle(fontSize: 12, color: Colors.red)),
            TextButton(onPressed: _loadTeams, child: const Text(LfgStrings.retry)),
          ],
        )
      else
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryGreen)),
        ),
      const SizedBox(height: 6),
      Text(LfgStrings.teamMatchNote(_sideSize), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final slot = _slot;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textMain),
        title: const Text(
          LfgStrings.createTitle,
          style: TextStyle(color: AppColors.textMain, fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _title(LfgStrings.stepSport),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in Sport.values)
                _chip(
                  label: s.label,
                  icon: sportIcon(s),
                  selected: s == _sport,
                  onTap: () => _selectSport(s),
                ),
            ],
          ),
          const SizedBox(height: 18),
          _title(LfgStrings.stepFormat),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in _formatsFor(_sport))
                _chip(label: f.label, selected: f == _format, onTap: () => _selectFormat(f)),
            ],
          ),
          if (_isTeamMatch) ..._buildTeamSection(),
          const SizedBox(height: 6),
          Text(
            AppRepositories.lfg.hostPaysCourt
                ? LfgStrings.hostPaysCourtNote
                : LfgStrings.depositExplain(_format.label, _format.totalSlots, _format.isTeam),
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          if (!_isTeamMatch) ..._buildCompanions(slot),
          if (!_courtType.isStandard) ...[
            const SizedBox(height: 18),
            _title(LfgStrings.stepTeamSize),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in _courtTypesFor(_sport))
                  CourtTypeChip(
                    type: t,
                    selected: t == _courtType,
                    onTap: () {
                      if (t == _courtType) return;
                      setState(() {
                        _courtType = t;
                        _sideSize = _defaultSideSize();
                      });
                      _loadFacilities();
                    },
                  ),
              ],
            ),
            if (!_isTeamMatch) ...[
              const SizedBox(height: 6),
              const Text(LfgStrings.teamRepresentativeNote, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ],
          ],
          const SizedBox(height: 18),
          _title(LfgStrings.stepFacility),
          TextField(
            controller: _facilitySearch,
            onChanged: _onFacilitySearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: LfgStrings.facilitySearchHint,
              isDense: true,
              filled: true,
              fillColor: AppColors.white,
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _facilityQuery.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _facilitySearch.clear();
                        _searchDebounce?.cancel();
                        _loadFacilities();
                      },
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 10),
          // Đang tìm theo tên thì bỏ giới hạn khu vực (như Web) nên ẩn bộ lọc tỉnh / quận.
          if (AppRepositories.lfgFacility.supportsAreaFilter && _facilityQuery.isEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip(label: _city, icon: Icons.location_on, selected: true, onTap: _pickCity),
                const SizedBox(width: 8),
                _chip(
                  label: LfgStrings.allDistricts,
                  selected: _district == null,
                  onTap: () {
                    setState(() => _district = null);
                    _loadFacilities();
                  },
                ),
                for (final d in _districts) ...[
                  const SizedBox(width: 8),
                  _chip(
                    label: d,
                    selected: d == _district,
                    onTap: () {
                      setState(() => _district = d);
                      _loadFacilities();
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          _buildFacilities(),
          if (_facility != null) ...[
            const SizedBox(height: 18),
            _title(LfgStrings.stepTime),
            const Text(LfgStrings.timeWindowNote, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            DateSelectorBar(
              dates: _dates,
              selected: _date,
              markedDates: {if (slot != null) slot.start},
              onSelected: (d) {
                setState(() => _date = d);
                _loadSlots();
              },
            ),
            const SizedBox(height: 12),
            if (_loadingSlots)
              const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
            else if (_slots.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: Text(LfgStrings.noSlots, style: TextStyle(color: AppColors.textSecondary))),
              )
            else ...[
              const Text(
                FacilityStrings.chooseCourt,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textMain),
              ),
              const SizedBox(height: 8),
              CourtSelector(
                courts: courtsOf(_slots),
                selected: _court,
                freeSlots: freeSlotsByCourt(_slots, DateTime.now()),
                onSelected: (c) => setState(() => _court = c),
              ),
              const SizedBox(height: 12),
              if (_facilitySuspended) const SuspendedNotice(),
              TimeSlotGrid(
                slots: _slots.where((s) => s.courtName == _court).toList(),
                selectedSlotIds: {for (final s in _chain) s.id},
                now: DateTime.now(),
                onSelected: (s) => setState(() {
                  _slot = s;
                  _slotCount = 1;
                }),
                onSuspendedTap: _facilitySuspended ? _showSuspended : null,
              ),
              if (slot != null && AppRepositories.lfg.maxSlotsPerMatch > 1) ...[
                const SizedBox(height: 14),
                _title(LfgStrings.stepSlotCount),
                _buildSlotCount(),
              ],
            ],
            const SizedBox(height: 18),
            _title(LfgStrings.stepSkill),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip(label: LfgStrings.anySkill, selected: _skill == null, onTap: () => setState(() => _skill = null)),
                for (final l in SkillLevel.values)
                  _chip(label: l.label, selected: _skill == l, onTap: () => setState(() => _skill = l)),
              ],
            ),
            const SizedBox(height: 18),
            _title(LfgStrings.stepNote),
            TextField(
              controller: _noteController,
              maxLength: 200,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: LfgStrings.noteHint,
                filled: true,
                fillColor: AppColors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: slot == null ? null : _buildBottomBar(slot),
    );
  }

  Widget _buildFacilities() {
    if (_loadingFacilities) {
      return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
    }
    final query = _facilityQuery;
    if (_facilities.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          query.isEmpty ? LfgStrings.noFacilities : LfgStrings.facilitySearchEmpty(query),
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (query.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              LfgStrings.facilitySearchCount(_facilities.length),
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
        for (final f in _facilities)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  setState(() => _facility = f);
                  _loadSlots();
                  _refreshSuspension(f.id);
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: f.id == _facility?.id ? AppColors.primaryGreen : AppColors.cardBorder,
                      width: f.id == _facility?.id ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(f.name, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textMain)),
                            Text(
                              '${_area(f)} • ★ ${f.rating}',
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                            if (_suspendedIds.contains(f.id))
                              const Text(
                                FacilityStrings.suspendedBar,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.tagOrangeText,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        Formatters.vnd(f.offeringFor(_sport, courtType: _courtType)?.priceFrom ?? f.priceFrom),
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryGreen),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Số Điểm chủ kèo trả khi tạo. Chủ kèo trả toàn bộ giá sân (BE) thì không đổi theo người đi cùng;
  /// cách cọc (giả lập) thì cộng thêm phần cọc của từng người đi cùng (chủ kèo trả hộ).
  int _createAmount(int courtPrice) {
    final repo = AppRepositories.lfg;
    final base = repo.createCost(courtPrice, _format);
    if (repo.hostPaysCourt || _isTeamMatch) return base;
    return base + LfgRules.depositPerSlot(courtPrice, _format.totalSlots) * _companions.length;
  }

  /// Người đi cùng (như Web): nhập SĐT tài khoản SportNexus → Thêm; tối đa tổng người − 2; dòng tóm tắt số suất
  /// và giá dự kiến mỗi người (giá sân ÷ tổng người, như BE).
  List<Widget> _buildCompanions(TimeSlot? slot) {
    final total = _format.totalSlots;
    final max = _maxCompanions;
    final have = 1 + _companions.length;
    return [
      const SizedBox(height: 18),
      _title(LfgStrings.companionsTitle),
      if (max <= 0)
        Text(LfgStrings.companionLimit(max), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary))
      else if (_companions.length < max)
        InviteByPhoneField(
          excludeIds: {for (final c in _companions) c.id},
          duplicateMessage: LfgStrings.companionDuplicate,
          selfId: _myId,
          selfMessage: LfgStrings.companionIsSelf,
          onFound: (p) => setState(() {
            if (_companions.length < _maxCompanions) _companions.add(p);
          }),
        )
      else
        Text(LfgStrings.companionLimit(max), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      if (_companions.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final c in _companions)
              InputChip(
                label: Text(
                  [c.fullName, c.phoneMasked].where((s) => s.isNotEmpty).join(' · '),
                  overflow: TextOverflow.ellipsis,
                ),
                onDeleted: () => setState(() => _companions.remove(c)),
                backgroundColor: AppColors.lightGreen,
                side: BorderSide.none,
              ),
          ],
        ),
      ],
      const SizedBox(height: 6),
      Text(
        LfgStrings.companionsSummary(total, have, LfgRules.slotsToFind(total, _companions.length)),
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMain),
      ),
      if (_companions.isNotEmpty)
        Text(LfgStrings.companionsPay(_companions.length), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      if (slot != null)
        Text(
          LfgStrings.pricePerPersonEstimate(LfgRules.pricePerPerson(_chainPrice, total), total),
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
    ];
  }

  Widget _buildSlotCount() {
    final available = _chainAvailable.length;
    final max = AppRepositories.lfg.maxSlotsPerMatch;
    final chain = _chain;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton.outlined(
              onPressed: _slotCount > 1 ? () => setState(() => _slotCount--) : null,
              icon: const Icon(Icons.remove),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('$_slotCount', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            IconButton.outlined(
              onPressed: _slotCount < available ? () => setState(() => _slotCount++) : null,
              icon: const Icon(Icons.add),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                Formatters.slotLabel(chain.first.start, chain.last.end),
                style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryGreen),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          available < max ? LfgStrings.slotCountLimited(available) : LfgStrings.slotCountNote(max),
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    );
  }

  Widget _buildBottomBar(TimeSlot slot) {
    final deposit = _createAmount(_chainPrice);
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: const BoxDecoration(color: AppColors.white, border: Border(top: BorderSide(color: AppColors.divider))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${LfgStrings.courtPrice} ${Formatters.vnd(_chainPrice)}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      Formatters.vnd(deposit),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primaryGreen),
                    ),
                  ),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: _isSubmitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: _isSubmitting
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(
                      AppRepositories.lfg.hostPaysCourt ? LfgStrings.continueToPayCourt : LfgStrings.continueToPay,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textMain)),
      );

  static Widget _chip({required String label, required bool selected, required VoidCallback onTap, IconData? icon}) {
    return ChoiceChip(
      showCheckmark: false,
      avatar: icon == null ? null : Icon(icon, size: 16, color: selected ? Colors.white : AppColors.primaryGreen),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.primaryGreen,
      backgroundColor: AppColors.white,
      labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: selected ? Colors.white : AppColors.textMain),
      side: BorderSide(color: selected ? AppColors.primaryGreen : AppColors.cardBorder),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }
}
