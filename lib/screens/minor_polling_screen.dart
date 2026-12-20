import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/engagement_models.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Minor polling — mobileapi `/api/OpenMinorEngineeringMinor/*` (Bearer NToken).
/// Area `EM` (Engineering Minors) / `OM` (Open Minors).
class MinorPollingScreen extends StatefulWidget {
  const MinorPollingScreen({super.key});

  @override
  State<MinorPollingScreen> createState() => _MinorPollingScreenState();
}

class _MinorPollingScreenState extends State<MinorPollingScreen> {
  final EngagementService _service = EngagementService();

  String _area = 'EM';
  bool _loading = true;
  String? _error;
  dynamic _timings;
  dynamic _areaCount;
  dynamic _landing;
  List<MinorPollingArea> _prefs = const [];
  dynamic _selected;
  dynamic _seatInfo;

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
          debugPrint('[MINOR] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchMinorTimings(area: _area, forceRefresh: forceRefresh)),
        safe(() => _service.fetchMinorAreaCount(area: _area, forceRefresh: forceRefresh)),
        safe(() => _service.fetchMinorLanding(area: _area, forceRefresh: forceRefresh)),
        safe(() => _service.fetchMinorPreferences(area: _area, forceRefresh: forceRefresh)),
        safe(() => _service.fetchMinorSelected(area: _area, forceRefresh: forceRefresh)),
        safe(() => _service.fetchMinorSeatInfo(area: _area, forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      setState(() {
        _timings = r[0];
        _areaCount = r[1];
        _landing = r[2];
        _prefs = (r[3] as List<MinorPollingArea>?) ?? const [];
        _selected = r[4];
        _seatInfo = r[5];
        _loading = false;
        if (r.every((x) => x == null)) _error = 'Could not load minor polling data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      Row(
        children: [
          ChoiceChip(
            label: const Text('Engineering Minors (EM)'),
            selected: _area == 'EM',
            onSelected: (_) {
              if (_area != 'EM') {
                setState(() => _area = 'EM');
                _load();
              }
            },
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('Open Minors (OM)'),
            selected: _area == 'OM',
            onSelected: (_) {
              if (_area != 'OM') {
                setState(() => _area = 'OM');
                _load();
              }
            },
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      if (_prefs.isNotEmpty) ...[
        const RecordSectionTitle('Preference Selection'),
        for (final p in _prefs)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(p.areaName.isNotEmpty ? p.areaName : 'Area',
                          style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    if (p.isUpcoming)
                      const InfoChip('OPENS IN', color: AppColors.warning)
                    else if (p.areaCount.isNotEmpty)
                      InfoChip('Count ${p.areaCount}'),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (p.totalSeats.isNotEmpty) InfoChip('Total Seats : ${p.totalSeats}'),
                    if (p.pref1Seats.isNotEmpty)
                      InfoChip('Pref1 Seats : ${p.pref1Seats}', color: AppColors.primaryBlue),
                    if (p.percent.isNotEmpty) InfoChip('${p.percent}%'),
                    if (p.selectionCriteria.isNotEmpty)
                      InfoChip('Criteria : ${p.selectionCriteria}', color: AppColors.success),
                  ],
                ),
                if (p.cgpA0to3pt99.isNotEmpty ||
                    p.cgpA4to5pt99.isNotEmpty ||
                    p.cgpA6to7pt99.isNotEmpty ||
                    p.cgpAgteq8.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'CGPA 0-3.99: ${p.cgpA0to3pt99} · 4-5.99: ${p.cgpA4to5pt99} · '
                      '6-7.99: ${p.cgpA6to7pt99} · 8+: ${p.cgpAgteq8}',
                      style: AppTextStyles.caption,
                    ),
                  ),
                DynamicFields(
                  data: p.raw,
                  excludeKeys: const {
                    'areaName', 'AreaName', 'areaCount', 'AreaCount', 'isUpcoming', 'totalSeats',
                    'TotalSeats', 'pref1Seats', 'selectionCriteria', 'percent', 'cgpA0to3pt99',
                    'cgpA4to5pt99', 'cgpA6to7pt99', 'cgpAgteq8',
                  },
                ),
              ],
            ),
          ),
      ],
      if (_timings != null) ...[
        const RecordSectionTitle('Timings'),
        RecordCard(child: DynamicFields(data: _timings)),
      ],
      if (_areaCount != null) ...[
        const RecordSectionTitle('Area Count'),
        RecordCard(child: DynamicFields(data: _areaCount)),
      ],
      if (_landing != null) ...[
        const RecordSectionTitle('Landing Page'),
        RecordCard(child: DynamicFields(data: _landing)),
      ],
      if (_selected != null) ...[
        const RecordSectionTitle('Selected Course'),
        RecordCard(child: DynamicFields(data: _selected)),
      ],
      if (_seatInfo != null) ...[
        const RecordSectionTitle('Seat Details'),
        RecordCard(child: DynamicFields(data: _seatInfo)),
      ],
    ];

    return SubPageScaffold(
      title: 'Minor Polling',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No minor polling data.',
        children: children,
      ),
    );
  }
}
