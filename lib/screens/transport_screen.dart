import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Transport — mobileapi (Bearer NToken):
///  - `GET /api/Student/GetBusRoutes` → `{item1: [...]}`
///  - `GET /api/Student/GetPickUpPoint/{routeId}` → `{item1: [...]}`
///  - `GET /api/Student/GetTransportSession` → `{item1: [...]}`
class TransportScreen extends StatefulWidget {
  const TransportScreen({super.key});

  @override
  State<TransportScreen> createState() => _TransportScreenState();
}

class _TransportScreenState extends State<TransportScreen> {
  final CampusService _service = CampusService();

  bool _loading = true;
  String? _error;
  List<BusRoute> _routes = const [];
  List<TransportSessionInfo> _sessions = const [];
  String? _selectedRouteId;
  List<PickupPoint> _pickups = const [];
  bool _pickupLoading = false;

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
          debugPrint('[TRANSPORT] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchBusRoutes(forceRefresh: forceRefresh)),
        safe(() => _service.fetchTransportSessions(forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      setState(() {
        _routes = (r[0] as List<BusRoute>?) ?? const [];
        _sessions = (r[1] as List<TransportSessionInfo>?) ?? const [];
        _loading = false;
        if (r[0] == null && r[1] == null) _error = 'Could not load transport data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _selectRoute(BusRoute route) async {
    if (_selectedRouteId == route.routeId) {
      setState(() { _selectedRouteId = null; _pickups = const []; });
      return;
    }
    setState(() { _selectedRouteId = route.routeId; _pickupLoading = true; _pickups = const []; });
    try {
      final points = await _service.fetchPickupPoints(route.routeId);
      if (!mounted) return;
      setState(() { _pickups = points; _pickupLoading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _pickupLoading = false; });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pickup points failed: $e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      if (_sessions.isNotEmpty) ...[
        const RecordSectionTitle('Transport Sessions'),
        for (final s in _sessions)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.sessionName.isNotEmpty ? s.sessionName : 'Session ${s.transportSessionId}',
                  style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (s.cityFullName.isNotEmpty) InfoChip(s.cityFullName),
                    if (s.stationName.isNotEmpty)
                      InfoChip('Station : ${s.stationName}', color: AppColors.primaryBlue),
                    if (s.feeCharges.isNotEmpty)
                      InfoChip('Fee : ${s.feeCharges}', color: AppColors.success),
                  ],
                ),
                DynamicFields(
                  data: s.raw,
                  excludeKeys: const {
                    'transportSessionID', 'trasportSession', 'sessionName', 'cityFullName',
                    'stationName', 'feecharges',
                  },
                ),
              ],
            ),
          ),
      ],
      const RecordSectionTitle('Bus Routes'),
      if (_routes.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text('No bus routes available.',
                style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
          ),
        )
      else
        for (final r in _routes) ...[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _selectRoute(r),
            child: RecordCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(r.routeName.isNotEmpty ? r.routeName : 'Route ${r.routeId}',
                            style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                      ),
                      Icon(
                        _selectedRouteId == r.routeId
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: AppColors.textTertiary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (r.annualFee.isNotEmpty)
                        InfoChip('Annual Fee : ${r.annualFee}', color: AppColors.success),
                      if (r.sessionName.isNotEmpty) InfoChip(r.sessionName, color: AppColors.primaryBlue),
                    ],
                  ),
                  DynamicFields(data: r.raw, excludeKeys: const {'routeId', 'routeName', 'annualFee', 'sessionName'}),
                ],
              ),
            ),
          ),
          if (_selectedRouteId == r.routeId) ...[
            if (_pickupLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_pickups.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: Text('No pickup points for this route.',
                      style: AppTextStyles.caption.copyWith(color: AppColors.textTertiary)),
                ),
              )
            else
              for (final p in _pickups)
                Padding(
                  padding: const EdgeInsets.only(left: 16, bottom: AppSpacing.md),
                  child: RecordCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.location_on_outlined, size: 16, color: AppColors.brandOrangeGlow),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(p.stationName.isNotEmpty ? p.stationName : 'Pickup point',
                                  style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w700)),
                            ),
                            if (p.charges.isNotEmpty)
                              InfoChip('Charges : ${p.charges}', color: AppColors.primaryBlue),
                          ],
                        ),
                        DynamicFields(data: p.raw, excludeKeys: const {'stationId', 'stationName', 'charges'}),
                      ],
                    ),
                  ),
                ),
          ],
        ],
    ];

    return SubPageScaffold(
      title: 'Transport',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No transport data.',
        children: children,
      ),
    );
  }
}
