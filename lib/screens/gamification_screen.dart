import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/engagement_models.dart';
import '../models/model_utils.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Gamification — mobileapi `/api/Gamification/*` (Bearer NToken):
///  - GetSchoolList, GetGamificationParameterList, GamificationGetMonthYear
///  - GetGamificationLeaderBoard?MonthYear=
///  - GetGamificationSchoolCurrentStatus?SchoolId=
///  - GetGamificationSchoolPointsParameterWise?SchoolId=
///  - GetSchoolPointsDetailsParameterWise?SchoolId=
class GamificationScreen extends StatefulWidget {
  const GamificationScreen({super.key});

  @override
  State<GamificationScreen> createState() => _GamificationScreenState();
}

class _GamificationScreenState extends State<GamificationScreen> {
  final EngagementService _service = EngagementService();
  final TextEditingController _monthCtrl = TextEditingController();

  bool _loading = true;
  String? _error;
  List<GamificationSchool> _schools = const [];
  List<Map<String, dynamic>> _parameters = const [];
  dynamic _months;

  bool _boardLoading = false;
  String? _boardError;
  List<Map<String, dynamic>> _board = const [];
  bool _boardLoaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _monthCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (e) {
          debugPrint('[GAME] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchGamificationSchools(forceRefresh: forceRefresh)),
        safe(() => _service.fetchGamificationParameters(forceRefresh: forceRefresh)),
        safe(() => _service.fetchGamificationMonths(forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      final schools = (r[0] as List<GamificationSchool>?) ?? const [];
      setState(() {
        _schools = schools;
        _parameters = (r[1] as List<Map<String, dynamic>>?) ?? const [];
        _months = r[2];
        if (_monthCtrl.text.trim().isEmpty && schools.isNotEmpty) {
          _monthCtrl.text = schools.first.monthText;
        }
        _loading = false;
        if (r.every((x) => x == null)) _error = 'Could not load gamification data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _loadBoard() async {
    final my = _monthCtrl.text.trim();
    if (my.isEmpty) return;
    setState(() { _boardLoading = true; _boardError = null; });
    try {
      final rows = await _service.fetchGamificationLeaderboard(my);
      if (!mounted) return;
      setState(() { _board = rows; _boardLoading = false; _boardLoaded = true; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _boardError = e.toString(); _boardLoading = false; _boardLoaded = true; });
    }
  }

  Future<void> _openSchool(GamificationSchool s) async {
    final id = asString(s.raw['SchoolId'],
        asString(s.raw['schoolId'], asString(s.raw['SchoolID'], '')));
    if (id.isEmpty) {
      _snack('No SchoolId on this record.');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: ListView(
              children: [
                Text(
                  s.schoolName.isNotEmpty ? s.schoolName : 'School $id',
                  style: AppTextStyles.headline.copyWith(fontSize: 17),
                ),
                const SizedBox(height: 10),
                FutureBuilder<List<dynamic>>(
                  future: Future.wait<dynamic>([
                    _service.fetchSchoolCurrentStatus(id),
                    _service.fetchSchoolPointsParameterWise(id),
                    _service.fetchSchoolPointsDetails(id),
                  ]),
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snap.hasError) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text('Could not load school details: ${snap.error}'),
                      );
                    }
                    final data = snap.data ?? const [];
                    final status = data[0];
                    final paramWise = asMapList(data[1]);
                    final details = asMapList(data[2]);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const RecordSectionTitle('Current Status'),
                        RecordCard(child: DynamicFields(data: status)),
                        const RecordSectionTitle('Points Parameter Wise'),
                        if (paramWise.isEmpty)
                          Text('No parameter-wise points.', style: AppTextStyles.caption)
                        else
                          for (final p in paramWise) RecordCard(child: DynamicFields(data: p)),
                        const RecordSectionTitle('Points Details'),
                        if (details.isEmpty)
                          Text('No point details.', style: AppTextStyles.caption)
                        else
                          for (final d in details) RecordCard(child: DynamicFields(data: d)),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      if (_months != null) ...[
        const RecordSectionTitle('Month / Year Options'),
        RecordCard(child: DynamicFields(data: _months)),
      ],
      const RecordSectionTitle('Leaderboard'),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _monthCtrl,
              decoration: const InputDecoration(hintText: 'MonthYear', isDense: true),
              onSubmitted: (_) => _loadBoard(),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: _boardLoading ? null : _loadBoard,
            child: _boardLoading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Load'),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      if (_boardError != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(_boardError!, style: AppTextStyles.caption.copyWith(color: AppColors.error)),
        )
      else if (_boardLoaded && _board.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('No leaderboard rows.', style: AppTextStyles.caption),
        )
      else
        for (final b in _board) RecordCard(child: DynamicFields(data: b)),

      const RecordSectionTitle('Schools'),
      if (_schools.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('No schools.', style: AppTextStyles.caption),
        )
      else
        for (final s in _schools)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openSchool(s),
            child: RecordCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (s.schoolRank.isNotEmpty) InfoChip('Rank ${s.schoolRank}'),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          s.schoolName.isNotEmpty ? s.schoolName : 'School',
                          style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (s.schoolPoints.isNotEmpty)
                        InfoChip('${s.schoolPoints} pts', color: AppColors.success),
                    ],
                  ),
                  if (s.monthText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(s.monthText, style: AppTextStyles.caption),
                    ),
                  DynamicFields(
                    data: s.raw,
                    excludeKeys: const {
                      'monthText', 'MonthText', 'schoolRank', 'SchoolRank', 'schoolName',
                      'SchoolName', 'schoolPoints', 'SchoolPoints',
                    },
                  ),
                ],
              ),
            ),
          ),

      if (_parameters.isNotEmpty) ...[
        const RecordSectionTitle('Parameters'),
        for (final p in _parameters) RecordCard(child: DynamicFields(data: p)),
      ],
    ];

    return SubPageScaffold(
      title: 'Gamification',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No gamification data.',
        children: children,
      ),
    );
  }
}
