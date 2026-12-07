import 'package:flutter/material.dart';

import '../../core/strings/profile_strings.dart';
import '../../data/app_repositories.dart';
import '../../data/repositories/player_profile_repository.dart';
import '../../models/player_survey.dart';
import '../../models/sport.dart';
import '../../theme/app_colors.dart';
import '../facility/sport_icon.dart';

/// Khối "Môn và trình độ" trong Hồ sơ Player (như Web): thêm / xóa môn; trình độ theo khảo sát Elo.
/// Lưu bằng PUT /api/auth/me/sports (ghi đè cả danh sách).
class ProfileSportsSection extends StatefulWidget {
  const ProfileSportsSection({super.key});

  @override
  State<ProfileSportsSection> createState() => _ProfileSportsSectionState();
}

class _ProfileSportsSectionState extends State<ProfileSportsSection> {
  List<SurveySport> _sports = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final sports = await AppRepositories.playerProfile.getMySports();
      if (!mounted) return;
      setState(() {
        _sports = sports;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = ProfileStrings.sportsLoadError;
      });
    }
  }

  Future<void> _save(List<SurveySport> next) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await AppRepositories.playerProfile.saveMySports(next);
      if (!mounted) return;
      setState(() => _sports = saved);
      messenger.showSnackBar(
        const SnackBar(content: Text(ProfileStrings.sportsSaved)),
      );
    } on PlayerProfileException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text(ProfileStrings.sportsLoadError)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<Sport> get _available =>
      Sport.values.where((s) => !_sports.any((x) => x.sport == s)).toList();

  Future<void> _add() async {
    final available = _available;
    if (available.isEmpty || _sports.length >= PlayerSurvey.maxSports) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(ProfileStrings.sportsAllAdded)),
      );
      return;
    }
    final sport = await showModalBottomSheet<Sport>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.white,
      builder: (sheet) => _SheetList(
        title: ProfileStrings.pickSport,
        children: [
          for (final s in available)
            ListTile(
              leading: Icon(sportIcon(s), color: AppColors.primaryGreen),
              title: Text(s.label),
              onTap: () => Navigator.pop(sheet, s),
            ),
        ],
      ),
    );
    if (sport == null || !mounted) return;
    // Như Web: trình độ lấy từ khảo sát Elo của môn (nếu đã làm), chưa làm thì Mới chơi.
    await _save([
      ..._sports,
      SurveySport(
        sport: sport,
        level: await _assessedLevel(sport) ?? SkillLevel.beginner,
      ),
    ]);
  }

  Future<SkillLevel?> _assessedLevel(Sport sport) async {
    try {
      final list = await AppRepositories.rating.getMyAssessments();
      return list
          .where((a) => a.sport == sport && a.skillLevel != null)
          .firstOrNull
          ?.skillLevel;
    } catch (_) {
      return null;
    }
  }

  Future<void> _remove(SurveySport item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        content: Text(ProfileStrings.removeSportConfirm(item.sport.label)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text(ProfileStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text(ProfileStrings.removeSport),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _save(_sports.where((s) => s.sport != item.sport).toList());
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    ProfileStrings.sportsTitle,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textMain,
                    ),
                  ),
                ),
                if (_saving)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  TextButton.icon(
                    onPressed: _loading || _error != null ? null : _add,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text(ProfileStrings.addSport),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primaryGreen,
                    ),
                  ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryGreen,
                  ),
                ),
              )
            else if (_error != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                  IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
                ],
              )
            else if (_sports.isEmpty)
              const Padding(
                padding: EdgeInsets.only(right: 8, bottom: 4),
                child: Text(
                  ProfileStrings.sportsEmpty,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              )
            else
              for (final s in _sports)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(
                    sportIcon(s.sport),
                    color: AppColors.primaryGreen,
                  ),
                  title: Text(
                    s.sport.label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(s.level.label),
                  trailing: IconButton(
                    tooltip: ProfileStrings.removeSport,
                    onPressed: _saving ? null : () => _remove(s),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _SheetList extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SheetList({required this.title, required this.children});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textMain,
              ),
            ),
          ),
          ...children,
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}
