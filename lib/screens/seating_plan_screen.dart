import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/academic_models.dart';
import '../services/academic_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/sub_page_scaffold.dart';

/// Exam seating plan — mobileapi `GET /api/Student/SeatingPlan`
/// (array of `{date, time, roomNo, courseCode, courseName, reportingTime,
/// defaulterDetail}`).
class SeatingPlanScreen extends StatefulWidget {
  const SeatingPlanScreen({super.key});

  @override
  State<SeatingPlanScreen> createState() => _SeatingPlanScreenState();
}

class _SeatingPlanScreenState extends State<SeatingPlanScreen> {
  final AcademicService _service = AcademicService();
  List<SeatingPlanRow>? _rows;
  bool _loading = true;
  String? _error;

  static const _known = {
    'date', 'time', 'roomNo', 'courseCode', 'courseName', 'reportingTime', 'defaulterDetail',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final rows = await _service.fetchSeatingPlan(forceRefresh: forceRefresh);
      if (mounted) setState(() { _rows = rows; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget body;

    if (_loading) {
      body = ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: List.generate(
          5,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: ShimmerLoading(width: double.infinity, height: 110, borderRadius: AppRadius.lg),
          ),
        ),
      );
    } else if (_error != null) {
      body = Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(_error!),
          onRetry: _load,
        ),
      );
    } else {
      final rows = _rows ?? const <SeatingPlanRow>[];
      body = RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: rows.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 120),
                  Center(
                    child: Text('No seating plan available.',
                        style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
                  ),
                ],
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.dockBuffer + AppSpacing.xl,
                ),
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final r = rows[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: NeumorphicSurface(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.courseName.isNotEmpty ? r.courseName : r.courseCode,
                                  style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              if (r.roomNo.isNotEmpty) InfoChip('Room ${r.roomNo}', color: AppColors.primaryBlue),
                            ],
                          ),
                          if (r.courseCode.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(r.courseCode, style: AppTextStyles.caption),
                            ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (r.date.isNotEmpty) InfoChip('Exam Date: ${r.date}'),
                              if (r.time.isNotEmpty) InfoChip('Time: ${r.time}'),
                              if (r.reportingTime.isNotEmpty)
                                InfoChip('Reporting ${r.reportingTime}', color: AppColors.success),
                            ],
                          ),
                          if (r.defaulterDetail.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text('Defaulter Detail : ${r.defaulterDetail}',
                                  style: AppTextStyles.caption.copyWith(color: AppColors.error)),
                            ),
                          DynamicFields(data: r.raw, excludeKeys: _known),
                        ],
                      ),
                    ),
                  );
                },
              ),
      );
    }

    return SubPageScaffold(title: 'Seating Plan', child: body);
  }
}
