import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../models/model_utils.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Placement hub — tabs over:
///  - Upcoming → GET /GetPlacementDetails/{userId}/{token}/{deviceId}
///  - Drives   → GET /GetDrivesandRounds/{token}/{deviceId}/{userId}
///               (+ GET /GetPreviousRounds/{token}/{deviceId}/{userId}/{driveId}/{roundId})
///  - Recent   → GET /GetRecentDrives/{userId}/{token}/{deviceId}
///  - Result   → GET /GetDriveResult/{userId}/{token}/{deviceId}
///  - Summary  → mobileapi GetDriveSummaryAll / GetDriveSummaryTotal /
///               GET /GetPlacementSelectionStatus/{token}/{deviceId}/{userId}
class PlacementScreen extends StatefulWidget {
  const PlacementScreen({super.key});

  @override
  State<PlacementScreen> createState() => _PlacementScreenState();
}

class _PlacementScreenState extends State<PlacementScreen> {
  final CampusService _service = CampusService();

  bool _loading = true;
  String? _error;
  List<PlacementDrive> _upcoming = const [];
  List<Map<String, dynamic>> _drives = const [];
  List<PlacementDrive> _recent = const [];
  List<PlacementDrive> _result = const [];
  List<DriveSummaryRow> _summary = const [];
  dynamic _summaryTotal;
  List<Map<String, dynamic>> _selection = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (e) {
          debugPrint('[PLACEMENT] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchUpcomingDrives(forceRefresh: forceRefresh)),
        safe(() => _service.fetchDriveRounds(forceRefresh: forceRefresh)),
        safe(() => _service.fetchRecentDrives(forceRefresh: forceRefresh)),
        safe(() => _service.fetchDriveResult(forceRefresh: forceRefresh)),
        safe(() => _service.fetchDriveSummaryAll(forceRefresh: forceRefresh)),
        safe(() => _service.fetchDriveSummaryTotal(forceRefresh: forceRefresh)),
        safe(() => _service.fetchSelectionStatus(forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      setState(() {
        _upcoming = (r[0] as List<PlacementDrive>?) ?? const [];
        _drives = (r[1] as List<Map<String, dynamic>>?) ?? const [];
        _recent = (r[2] as List<PlacementDrive>?) ?? const [];
        _result = (r[3] as List<PlacementDrive>?) ?? const [];
        _summary = (r[4] as List<DriveSummaryRow>?) ?? const [];
        _summaryTotal = r[5];
        _selection = (r[6] as List<Map<String, dynamic>>?) ?? const [];
        _loading = false;
        if (r.every((x) => x == null)) _error = 'Could not load placement data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static String? _findKey(Map<String, dynamic> m, RegExp re) {
    for (final e in m.entries) {
      if (re.hasMatch(e.key) && e.value != null && e.value.toString().trim().isNotEmpty) {
        return e.value.toString();
      }
    }
    return null;
  }

  Future<void> _openPreviousRounds(String driveId, String roundId) async {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _service.fetchPreviousRounds(driveId, roundId),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
          }
          if (snap.hasError) {
            return SizedBox(
              height: 180,
              child: Center(child: Text(snap.error.toString(), textAlign: TextAlign.center)),
            );
          }
          final rows = snap.data ?? const [];
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Previous Rounds', style: AppTextStyles.headline.copyWith(fontSize: 17)),
                    const SizedBox(height: 10),
                    if (rows.isEmpty)
                      Text('No Record Found', style: AppTextStyles.caption)
                    else
                      for (final row in rows) ...[
                        if (row['RoundName'] != null)
                          Text(row['RoundName'].toString(),
                              style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                        DynamicFields(data: row),
                        const Divider(),
                      ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _driveCard(PlacementDrive d) {
    return RecordCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  d.companyName.isNotEmpty ? d.companyName : 'Drive ${d.driveCode}',
                  style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (d.selected.isNotEmpty) InfoChip(d.selected),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (d.driveCode.isNotEmpty) InfoChip(d.driveCode),
              if (d.venue.isNotEmpty) InfoChip('Venue : ${d.venue}'),
              if (d.streamName.isNotEmpty || d.stream.isNotEmpty)
                InfoChip('Stream : ${d.streamName.isNotEmpty ? d.streamName : d.stream}'),
              if (d.salaryPackage.isNotEmpty)
                InfoChip('Package : ${d.salaryPackage}', color: AppColors.success),
              if (d.driveDate.isNotEmpty)
                InfoChip('Drive Date : ${d.driveDate}', color: AppColors.primaryBlue),
            ],
          ),
          DynamicFields(
            data: d.raw,
            excludeKeys: const {
              'CompanyName', 'DriveCode', 'Venue', 'StreamName', 'SalaryPackage', 'Stream',
              'DriveDate', 'Selected',
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: SubPageScaffold(
        title: 'Placement',
        child: Column(
          children: [
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelStyle: TextStyle(fontFamily: 'SF Pro Text', fontSize: 12, fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: 'Upcoming'),
                Tab(text: 'Drives'),
                Tab(text: 'Recent'),
                Tab(text: 'Result'),
                Tab(text: 'Summary'),
              ],
            ),
            Expanded(
              child: _loading || _error != null
                  ? RecordListView(
                      loading: _loading,
                      error: _error,
                      onRetry: _load,
                      onRefresh: () => _load(forceRefresh: true),
                      emptyText: 'No data',
                      children: const [],
                    )
                  : TabBarView(
                      children: [
                        _driveList(_upcoming, 'No upcoming drives.'),
                        _buildDrivesTab(),
                        _driveList(_recent, 'No recent drives.'),
                        _driveList(_result, 'No drive results.'),
                        _buildSummaryTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _driveList(List<PlacementDrive> list, String empty) {
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: empty,
      children: [for (final d in list) _driveCard(d)],
    );
  }

  Widget _buildDrivesTab() {
    final children = <Widget>[];
    for (final row in _drives) {
      final code = row['DriveCode']?.toString() ?? '';
      final driveId = _findKey(row, RegExp(r'drive.*id', caseSensitive: false)) ?? code;
      final rounds = row['Rounds'] is List ? (row['Rounds'] as List) : const [];
      children.add(RecordCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(code.isNotEmpty ? code : 'Drive',
                style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            if (rounds.isEmpty)
              Text('No rounds', style: AppTextStyles.caption)
            else
              for (final r in rounds)
                if (r is Map)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      onTap: () {
                        final roundId =
                            _findKey(asMap(r) ?? {}, RegExp(r'round.*id', caseSensitive: false)) ??
                                (r['RoundName']?.toString() ?? '');
                        _openPreviousRounds(driveId, roundId);
                      },
                      child: Row(
                        children: [
                          const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.brandOrangeGlow),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(r['RoundName']?.toString() ?? 'Round',
                                style: AppTextStyles.body.copyWith(fontSize: 14)),
                          ),
                        ],
                      ),
                    ),
                  ),
            DynamicFields(data: row, excludeKeys: const {'DriveCode', 'Rounds'}),
          ],
        ),
      ));
    }
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No drives available.',
      children: children,
    );
  }

  Widget _buildSummaryTab() {
    final children = <Widget>[
      if (_summaryTotal != null) ...[
        const RecordSectionTitle('Drive Summary Total'),
        RecordCard(child: DynamicFields(data: _summaryTotal)),
      ],
      if (_selection.isNotEmpty) ...[
        const RecordSectionTitle('Selection Status'),
        for (final s in _selection)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (s['Name'] != null)
                  Text(s['Name'].toString(), style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                if (s['RegistrationNumber'] != null)
                  Text(s['RegistrationNumber'].toString(), style: AppTextStyles.caption),
                DynamicFields(data: s, excludeKeys: const {'Name', 'RegistrationNumber'}),
              ],
            ),
          ),
      ],
      if (_summary.isNotEmpty) ...[
        const RecordSectionTitle('Drive Summary'),
        for (final s in _summary)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.companyName.isNotEmpty ? s.companyName : (s.driveType.isNotEmpty ? s.driveType : 'Drive'),
                        style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (s.driveType.isNotEmpty) InfoChip(s.driveType),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (s.eligible.isNotEmpty) InfoChip('Eligible ${s.eligible}'),
                    if (s.registred.isNotEmpty) InfoChip('Registered ${s.registred}', color: AppColors.primaryBlue),
                    if (s.participated.isNotEmpty) InfoChip('Participated ${s.participated}'),
                    if (s.resultDeclared.isNotEmpty) InfoChip('Result ${s.resultDeclared}'),
                    if (s.selected.isNotEmpty) InfoChip('Selected ${s.selected}', color: AppColors.success),
                    if (s.salaryPackage.isNotEmpty) InfoChip('Package ${s.salaryPackage}'),
                  ],
                ),
                DynamicFields(
                  data: s.raw,
                  excludeKeys: const {
                    'driveType', 'eligible', 'registred', 'registered', 'participated',
                    'resultDeclared', 'selected', 'companyName', 'CompanyName', 'salaryPackage',
                    'SalaryPackage',
                  },
                ),
              ],
            ),
          ),
      ],
    ];
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No summary data.',
      children: children,
    );
  }
}
