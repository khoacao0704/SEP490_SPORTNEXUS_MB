import 'package:flutter/material.dart';
import '../../core/constants/vietnam_cities.dart';
import '../../core/strings/lfg_strings.dart';
import '../../data/app_repositories.dart';
import '../../data/preferred_city.dart';
import '../../models/court_type.dart';
import '../../models/lfg_match.dart';
import '../../models/player_survey.dart' show SkillLevel;
import '../../models/sport.dart';
import '../../theme/app_colors.dart';
import '../../widgets/facility/sport_icon.dart';
import '../../widgets/lfg/lfg_actions.dart';
import '../../widgets/lfg/lfg_match_card.dart';
import '../../widgets/main_drawer.dart';
import '../../widgets/review/fair_play_guard.dart';
import 'create_lfg_match_screen.dart';
import 'lfg_match_detail_screen.dart';

/// Tab "Ghép Trận LFG": bảng tin kèo đang tìm người + kèo của tôi.
class LfgScreen extends StatefulWidget {
  final int initialTab;

  const LfgScreen({super.key, this.initialTab = 0});

  @override
  State<LfgScreen> createState() => _LfgScreenState();
}

class _LfgScreenState extends State<LfgScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this, initialIndex: widget.initialTab);

  /// Tăng lên mỗi khi dữ liệu có thể đã đổi (vào/rời/tạo kèo, đổi tab) để các tab tải lại.
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging) setState(() => _revision++);
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _changed() => setState(() => _revision++);

  Future<void> _create() async {
    if (!await ensureCanJoinLfg(context) || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateLfgMatchScreen()));
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: const MainDrawer(selectedIndex: 2),
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0.5,
        iconTheme: const IconThemeData(color: AppColors.textMain),
        title: const Text(
          LfgStrings.title,
          style: TextStyle(color: AppColors.textMain, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton.icon(
              onPressed: _create,
              icon: const Icon(Icons.add, size: 16),
              label: const Text(LfgStrings.createButton, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppColors.primaryGreen,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primaryGreen,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold),
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: LfgStrings.tabFeedShort),
            Tab(text: LfgStrings.tabHosted),
            Tab(text: LfgStrings.tabJoined),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          LfgFeedView(revision: _revision, onChanged: _changed),
          MyLfgMatchesView(revision: _revision, onChanged: _changed, filter: LfgMineFilter.hosted),
          MyLfgMatchesView(revision: _revision, onChanged: _changed, filter: LfgMineFilter.joined),
        ],
      ),
    );
  }
}

/// Mở chi tiết kèo, sau khi quay lại thì báo [onChanged] để tải lại.
Future<void> _openDetail(BuildContext context, LfgMatch match, VoidCallback onChanged) async {
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => LfgMatchDetailScreen(matchId: match.id, initial: match)),
  );
  onChanged();
}

class LfgFeedView extends StatefulWidget {
  final int revision;
  final VoidCallback onChanged;

  const LfgFeedView({super.key, required this.revision, required this.onChanged});

  @override
  State<LfgFeedView> createState() => _LfgFeedViewState();
}

class _LfgFeedViewState extends State<LfgFeedView> {
  String _city = VietnamCities.hoChiMinh.name;
  String? _district;
  Sport? _sport;
  LfgFormat? _format;
  CourtType? _courtType;
  SkillLevel? _skill;
  LfgExtraFilters _extra = const LfgExtraFilters();

  /// Đang xem kèo gợi ý theo hồ sơ thể thao (thay cho bảng tin theo bộ lọc).
  bool _showRecommended = false;
  List<LfgRecommendation> _recommendations = [];
  List<LfgFeedItem> _items = [];

  /// Lượt tải hiện tại: đổi bộ lọc liên tục thì bỏ kết quả của lượt cũ.
  int _seq = 0;
  String? _myId;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  /// Thành phố mặc định theo vị trí trong khảo sát người chơi (không có thì TP.HCM), rồi mới tải bảng tin.
  Future<void> _start() async {
    final city = await loadPreferredCity();
    if (!mounted) return;
    _city = city.name;
    _load();
  }

  @override
  void didUpdateWidget(LfgFeedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final repo = AppRepositories.lfg;
      var items = _items;
      var recommendations = _recommendations;
      if (_showRecommended) {
        recommendations = await repo.getRecommended();
      } else {
        items = await repo.getFeed(
          LfgFeedQuery(
            city: _city,
            district: _district,
            sport: _sport,
            format: _format,
            courtType: _courtType,
            skillLevel: _skill,
          ),
        );
      }
      final user = await AppRepositories.auth.getCurrentUser();
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = items;
        _recommendations = recommendations;
        _myId = user?.id;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _isLoading = false;
        _error = LfgStrings.loadError;
      });
    }
  }

  Future<void> _pickFilters() async {
    final picked = await showModalBottomSheet<({SkillLevel? skill, LfgExtraFilters extra})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(skill: _skill, extra: _extra),
    );
    if (picked == null) return;
    setState(() {
      _skill = picked.skill;
      _extra = picked.extra;
      _showRecommended = false;
    });
    _load();
  }

  Future<void> _pickLocation() async {
    final picked = await showModalBottomSheet<({String city, String? district})>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _LocationSheet(city: _city, district: _district),
    );
    if (picked == null) return;
    setState(() {
      _city = picked.city;
      _district = picked.district;
    });
    _load();
  }

  Future<void> _claim(LfgMatch match) async {
    final joined = await flashClaimMatch(context, match);
    if (joined != null) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final formats = _sport == null ? LfgFormat.values : LfgFormat.forSport(_sport!);
    final courtTypes = _sport == null || !AppRepositories.lfgFacility.supportsCourtTypes
        ? const <CourtType>[]
        : CourtType.forSport(_sport!).where((t) => !t.isStandard).toList();
    return Column(
      children: [
        Container(
          color: AppColors.white,
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Column(
            children: [
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    if (AppRepositories.lfg.supportsExtraFilters) ...[
                      _chip(
                        label: _filterCount == 0 ? LfgStrings.filters : LfgStrings.filtersCount(_filterCount),
                        icon: Icons.tune,
                        selected: _filterCount > 0 && !_showRecommended,
                        onTap: _pickFilters,
                      ),
                      const SizedBox(width: 8),
                    ],
                    // BE chưa lọc được theo tỉnh/quận: ẩn chọn khu vực.
                    if (AppRepositories.lfg.supportsAreaFilter) ...[
                      _chip(
                        label: _district == null ? _city : '$_district, $_city',
                        icon: Icons.location_on,
                        selected: true,
                        onTap: _pickLocation,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (courtTypes.isNotEmpty) ...[
                      // Bóng đá / bóng rổ: chỉ có Team vs Team, lọc theo số người mỗi đội.
                      _chip(
                        label: LfgStrings.allCourtTypes,
                        selected: _courtType == null,
                        onTap: () {
                          setState(() {
                            _courtType = null;
                            _showRecommended = false;
                          });
                          _load();
                        },
                      ),
                      for (final t in courtTypes) ...[
                        const SizedBox(width: 8),
                        _chip(
                          label: t.matchup,
                          selected: t == _courtType,
                          onTap: () {
                            setState(() {
                              _courtType = t;
                              _showRecommended = false;
                            });
                            _load();
                          },
                        ),
                      ],
                    ] else ...[
                      _chip(
                        label: LfgStrings.allFormats,
                        selected: _format == null,
                        onTap: () {
                          setState(() {
                            _format = null;
                            _showRecommended = false;
                          });
                          _load();
                        },
                      ),
                      for (final f in formats) ...[
                        const SizedBox(width: 8),
                        _chip(
                          label: f.label,
                          selected: f == _format,
                          onTap: () {
                            setState(() {
                              _format = f;
                              _showRecommended = false;
                            });
                            _load();
                          },
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _chip(
                      label: LfgStrings.recommended,
                      icon: Icons.auto_awesome,
                      selected: _showRecommended,
                      onTap: () {
                        setState(() => _showRecommended = true);
                        _load();
                      },
                    ),
                    const SizedBox(width: 8),
                    _chip(
                      label: LfgStrings.allSports,
                      icon: Icons.sports,
                      selected: _sport == null && !_showRecommended,
                      onTap: () {
                        setState(() {
                          _showRecommended = false;
                          _sport = null;
                          _courtType = null;
                        });
                        _load();
                      },
                    ),
                    for (final s in Sport.values) ...[
                      const SizedBox(width: 8),
                      _chip(
                        label: s.label,
                        icon: sportIcon(s),
                        selected: s == _sport && !_showRecommended,
                        onTap: () {
                          setState(() {
                            _showRecommended = false;
                            _sport = s;
                            _courtType = null;
                            if (_format != null && !LfgFormat.forSport(s).contains(_format)) _format = null;
                          });
                          _load();
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.divider),
        Expanded(child: _buildList()),
      ],
    );
  }

  int get _filterCount => (_skill == null ? 0 : 1) + _extra.count;

  Widget _buildList() {
    final items = _items.where(_extra.accepts).toList();
    final count = _showRecommended ? _recommendations.length : items.length;
    if (_isLoading && count == 0) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primaryGreen));
    }
    if (_error != null) {
      return _Message(icon: Icons.cloud_off, title: _error!, action: TextButton(onPressed: _load, child: const Text(LfgStrings.retry)));
    }
    if (count == 0) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(children: [
          const SizedBox(height: 60),
          _showRecommended
              ? const _Message(
                  icon: Icons.auto_awesome,
                  title: LfgStrings.recommendedEmpty,
                  subtitle: LfgStrings.recommendedEmptyHint,
                )
              : const _Message(icon: Icons.search_off, title: LfgStrings.emptyFeed, subtitle: LfgStrings.emptyFeedHint),
        ]),
      );
    }
    final now = DateTime.now();
    return RefreshIndicator(
      color: AppColors.primaryGreen,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: count,
        itemBuilder: (context, index) {
          if (_showRecommended) {
            final rec = _recommendations[index];
            return LfgMatchCard(
              match: rec.match,
              now: now,
              myUserId: _myId,
              distanceKm: rec.distanceKm,
              matchScore: rec.score,
              reasons: rec.reasons,
              onTap: () => _openDetail(context, rec.match, widget.onChanged),
              onClaim: () => _claim(rec.match),
            );
          }
          final item = items[index];
          return LfgMatchCard(
            match: item.match,
            now: now,
            myUserId: _myId,
            distanceKm: item.distanceKm,
            onTap: () => _openDetail(context, item.match, widget.onChanged),
            onClaim: () => _claim(item.match),
          );
        },
      ),
    );
  }
}

/// Khung giờ lọc bảng tin (chọn nhiều) — như Web.
enum LfgDayPart {
  morning(6, 12, LfgStrings.dayMorning),
  afternoon(12, 17, LfgStrings.dayAfternoon),
  evening(17, 22, LfgStrings.dayEvening);

  const LfgDayPart(this.fromHour, this.toHour, this.label);

  final int fromHour;
  final int toHour;
  final String label;

  bool contains(DateTime t) => t.hour >= fromHour && t.hour < toHour;
}

/// Bộ lọc phía app của bảng tin như Web: khung giờ, khoảng cách tối đa, Host Fair Play ≥ 90.
class LfgExtraFilters {
  final Set<LfgDayPart> dayParts;
  final int? maxKm;
  final bool fairPlay90;

  const LfgExtraFilters({this.dayParts = const {}, this.maxKm, this.fairPlay90 = false});

  static const List<int> distances = [3, 5, 10];
  static const int minHostFairPlay = 90;

  int get count => (dayParts.isEmpty ? 0 : 1) + (maxKm == null ? 0 : 1) + (fairPlay90 ? 1 : 0);

  bool accepts(LfgFeedItem item) {
    final m = item.match;
    if (dayParts.isNotEmpty && !dayParts.any((p) => p.contains(m.start))) return false;
    // Kèo không có khoảng cách (chưa bật vị trí) thì không loại.
    final km = item.distanceKm;
    if (maxKm != null && km != null && km > maxKm!) return false;
    if (fairPlay90 && m.host.fairPlayScore < minHostFairPlay) return false;
    return true;
  }
}

/// Bộ lọc thêm của bảng tin: trình độ, khung giờ, khoảng cách, Host Fair Play ≥ 90.
class _FilterSheet extends StatefulWidget {
  final SkillLevel? skill;
  final LfgExtraFilters extra;

  const _FilterSheet({this.skill, required this.extra});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late SkillLevel? _skill = widget.skill;
  late final Set<LfgDayPart> _dayParts = {...widget.extra.dayParts};
  late int? _maxKm = widget.extra.maxKm;
  late bool _fairPlay90 = widget.extra.fairPlay90;

  static const _label = TextStyle(fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(LfgStrings.filters, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            const Text(LfgStrings.filterSkill, style: _label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text(LfgStrings.anySkill),
                  selected: _skill == null,
                  onSelected: (_) => setState(() => _skill = null),
                ),
                for (final l in SkillLevel.values)
                  ChoiceChip(label: Text(l.label), selected: _skill == l, onSelected: (_) => setState(() => _skill = l)),
              ],
            ),
            const SizedBox(height: 16),
            const Text(LfgStrings.filterTime, style: _label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in LfgDayPart.values)
                  FilterChip(
                    label: Text(p.label),
                    selected: _dayParts.contains(p),
                    onSelected: (on) => setState(() => on ? _dayParts.add(p) : _dayParts.remove(p)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(LfgStrings.filterDistance, style: _label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text(LfgStrings.anyDistance),
                  selected: _maxKm == null,
                  onSelected: (_) => setState(() => _maxKm = null),
                ),
                for (final km in LfgExtraFilters.distances)
                  ChoiceChip(
                    label: Text(LfgStrings.withinKm(km)),
                    selected: _maxKm == km,
                    onSelected: (_) => setState(() => _maxKm = km),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.primaryGreen,
              title: const Text(LfgStrings.fairPlay90, style: TextStyle(fontSize: 14)),
              value: _fairPlay90,
              onChanged: (v) => setState(() => _fairPlay90 = v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, (skill: null, extra: const LfgExtraFilters())),
                  child: const Text(LfgStrings.clearFilters),
                ),
                const Spacer(),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, (
                    skill: _skill,
                    extra: LfgExtraFilters(dayParts: {..._dayParts}, maxKm: _maxKm, fairPlay90: _fairPlay90),
                  )),
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: Colors.white),
                  child: const Text(LfgStrings.applyFilters),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Kèo hiện trong một tab "Kèo của tôi": tất cả, kèo tôi tạo (chủ kèo), kèo tôi tham gia.
enum LfgMineFilter { all, hosted, joined }

class MyLfgMatchesView extends StatefulWidget {
  final int revision;
  final VoidCallback onChanged;

  final LfgMineFilter filter;

  const MyLfgMatchesView({super.key, this.revision = 0, required this.onChanged, this.filter = LfgMineFilter.all});

  @override
  State<MyLfgMatchesView> createState() => _MyLfgMatchesViewState();
}

class _MyLfgMatchesViewState extends State<MyLfgMatchesView> {
  List<LfgMatch> _items = [];
  String? _myId;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MyLfgMatchesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final all = await AppRepositories.lfg.getMyMatches();
      final user = await AppRepositories.auth.getCurrentUser();
      if (!mounted) return;
      bool hosted(LfgMatch m) => m.host.userId == user?.id;
      final items = switch (widget.filter) {
        LfgMineFilter.all => all,
        LfgMineFilter.hosted => all.where(hosted).toList(),
        LfgMineFilter.joined => all.where((m) => !hosted(m)).toList(),
      };
      setState(() {
        _items = items;
        _myId = user?.id;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = LfgStrings.loadError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primaryGreen));
    }
    if (_error != null) {
      return _Message(icon: Icons.cloud_off, title: _error!, action: TextButton(onPressed: _load, child: const Text(LfgStrings.retry)));
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(children: [
          const SizedBox(height: 60),
          _Message(
            icon: Icons.groups_outlined,
            title: switch (widget.filter) {
              LfgMineFilter.all => LfgStrings.emptyMine,
              LfgMineFilter.hosted => LfgStrings.emptyHosted,
              LfgMineFilter.joined => LfgStrings.emptyJoined,
            },
            subtitle: LfgStrings.emptyMineHint,
          ),
        ]),
      );
    }
    final now = DateTime.now();
    return RefreshIndicator(
      color: AppColors.primaryGreen,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _items.length,
        itemBuilder: (context, index) {
          final match = _items[index];
          return LfgMatchCard(
            match: match,
            now: now,
            myUserId: _myId,
            onTap: () => _openDetail(context, match, () {
              _load();
              widget.onChanged();
            }),
          );
        },
      ),
    );
  }
}

/// Mở riêng "Kèo của tôi" (vd. từ thông báo).
class MyLfgMatchesScreen extends StatelessWidget {
  const MyLfgMatchesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textMain),
        title: const Text(LfgStrings.tabMine, style: TextStyle(color: AppColors.textMain, fontWeight: FontWeight.bold)),
      ),
      body: MyLfgMatchesView(onChanged: () {}),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const _Message({required this.icon, required this.title, this.subtitle, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 60, color: AppColors.cardBorder),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textMain)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ],
          ?action,
        ],
      ),
    );
  }
}

class _LocationSheet extends StatefulWidget {
  final String city;
  final String? district;

  const _LocationSheet({required this.city, required this.district});

  @override
  State<_LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends State<_LocationSheet> {
  late String _city = widget.city;
  List<String> _districts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final districts = await AppRepositories.lfgFacility.getDistricts(_city);
    if (mounted) setState(() => _districts = districts);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            const Text(LfgStrings.chooseCity, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in VietnamCities.all)
                  _chip(
                    label: c.name,
                    selected: c.name == _city,
                    onTap: () {
                      setState(() {
                        _city = c.name;
                        _districts = [];
                      });
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(LfgStrings.chooseDistrict, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ListTile(
              title: const Text(LfgStrings.allDistricts),
              trailing: _city == widget.city && widget.district == null
                  ? const Icon(Icons.check, color: AppColors.primaryGreen)
                  : null,
              onTap: () => Navigator.pop(context, (city: _city, district: null)),
            ),
            for (final d in _districts)
              ListTile(
                title: Text(d),
                trailing: _city == widget.city && widget.district == d
                    ? const Icon(Icons.check, color: AppColors.primaryGreen)
                    : null,
                onTap: () => Navigator.pop(context, (city: _city, district: d)),
              ),
          ],
        ),
      ),
    );
  }
}

Widget _chip({required String label, required bool selected, required VoidCallback onTap, IconData? icon}) {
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
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
  );
}
