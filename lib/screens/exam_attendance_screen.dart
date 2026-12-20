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

/// Exam attendance — mobileapi `GET /api/Student/DisplayExamAttendance`
/// (`{item1: [{courseCode, courseName, termId, examType, examDate,
/// examTiming, seat, status}]}`).
class ExamAttendanceScreen extends StatefulWidget {
  const ExamAttendanceScreen({super.key});

  @override
  State<ExamAttendanceScreen> createState() => _ExamAttendanceScreenState();
}

class _ExamAttendanceScreenState extends State<ExamAttendanceScreen> {
  final AcademicService _service = AcademicService();
  List<ExamAttendanceRow>? _rows;
  bool _loading = true;
  String? _error;

  static const _known = {
    'courseCode', 'CourseCode', 'courseName', 'CourseName', 'termId', 'TermId',
    'examType', 'ExamType', 'examDate', 'ExamDate', 'examTiming', 'ExamTiming',
    'seat', 'Seat', 'status', 'Status',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final rows = await _service.fetchExamAttendance(forceRefresh: forceRefresh);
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
            child: ShimmerLoading(width: double.infinity, height: 96, borderRadius: AppRadius.lg),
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
      final rows = _rows ?? const <ExamAttendanceRow>[];
      body = RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: rows.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 120),
                  Center(
                    child: Text('No exam attendance records.',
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
                                  '${r.courseCode}${r.courseName.isNotEmpty ? ' - ${r.courseName}' : ''}',
                                  style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              if (r.examType.isNotEmpty) InfoChip(r.examType),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (r.termId.isNotEmpty) InfoChip('Term ${r.termId}'),
                              if (r.examDate.isNotEmpty) InfoChip(r.examDate, color: AppColors.primaryBlue),
                              if (r.examTiming.isNotEmpty) InfoChip(r.examTiming, color: AppColors.success),
                              if (r.seat.isNotEmpty) InfoChip('Seat ${r.seat}'),
                              if (r.status.isNotEmpty) InfoChip(r.status, color: AppColors.warning),
                            ],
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

    return SubPageScaffold(title: 'Exam Attendance', child: body);
  }
}
