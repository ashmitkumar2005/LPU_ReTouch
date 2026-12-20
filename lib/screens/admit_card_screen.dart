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

/// Exam admit card — `GET /GetStudentAdmitCard/{token}/{deviceId}/{userId}`.
///
/// Official bindings (`7161.…js`): center code/name/address, student
/// Name/RegdNo/PName/ECode and a `Courses` list (CourseCode, Term, EDate,
/// ExamType, ReportingTime, ExamTimings).
class AdmitCardScreen extends StatefulWidget {
  const AdmitCardScreen({super.key});

  @override
  State<AdmitCardScreen> createState() => _AdmitCardScreenState();
}

class _AdmitCardScreenState extends State<AdmitCardScreen> {
  final AcademicService _service = AcademicService();
  AdmitCard? _card;
  bool _loading = true;
  String? _error;

  static const _cardKnown = {
    'CenterCode', 'CenterName', 'Centername', 'CenterAddress', 'Name', 'RegdNo',
    'PName', 'ECode', 'Courses', 'LCCode', 'LSH', 'value',
  };
  static const _courseKnown = {
    'CourseCode', 'Term', 'EDate', 'ExamType', 'ReportingTime', 'ExamTimings',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final card = await _service.fetchAdmitCard(forceRefresh: forceRefresh);
      if (mounted) setState(() { _card = card; _loading = false; });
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
          4,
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
    } else if (_card == null) {
      body = RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text('No admit card available.',
                  style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
            ),
          ],
        ),
      );
    } else {
      final c = _card!;
      body = RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.dockBuffer + AppSpacing.xl,
          ),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
            // ── Student ────────────────────────────────────────────────
            NeumorphicSurface(
              padding: const EdgeInsets.all(AppSpacing.md),
              lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Candidate', style: AppTextStyles.caption),
                  const SizedBox(height: 4),
                  if (c.name.isNotEmpty)
                    Text(c.name, style: AppTextStyles.headline.copyWith(fontSize: 17)),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (c.regdNo.isNotEmpty) InfoChip('Regd No: ${c.regdNo}'),
                      if (c.eCode.isNotEmpty) InfoChip('Code: ${c.eCode}'),
                      if (c.pName.isNotEmpty) InfoChip(c.pName, color: AppColors.primaryBlue),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // ── Centre ─────────────────────────────────────────────────
            if (c.centerCode.isNotEmpty || c.centerName.isNotEmpty || c.centerAddress.isNotEmpty) ...[
              NeumorphicSurface(
                padding: const EdgeInsets.all(AppSpacing.md),
                lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('Exam Centre', style: AppTextStyles.caption),
                        ),
                        if (c.centerCode.isNotEmpty) InfoChip('Code ${c.centerCode}'),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (c.centerName.isNotEmpty)
                      Text(c.centerName, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w700)),
                    if (c.centerAddress.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(c.centerAddress, style: AppTextStyles.body.copyWith(fontSize: 14)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // ── Courses ────────────────────────────────────────────────
            Text('Courses (${c.courses.length})', style: AppTextStyles.title3.copyWith(fontSize: 16)),
            const SizedBox(height: 8),
            if (c.courses.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text('No courses on this admit card.', style: AppTextStyles.caption),
              )
            else
              for (final course in c.courses)
                Padding(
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
                              child: Text(course.courseCode,
                                  style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                            ),
                            if (course.examType.isNotEmpty) InfoChip(course.examType),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (course.term.isNotEmpty) InfoChip('Term ${course.term}'),
                            if (course.eDate.isNotEmpty) InfoChip('Date ${course.eDate}', color: AppColors.primaryBlue),
                            if (course.examTimings.isNotEmpty)
                              InfoChip(course.examTimings, color: AppColors.success),
                            if (course.reportingTime.isNotEmpty)
                              InfoChip('Reporting ${course.reportingTime}'),
                          ],
                        ),
                        DynamicFields(data: course.raw, excludeKeys: _courseKnown),
                      ],
                    ),
                  ),
                ),

            // Any extra keys on the wrapper that weren't modelled.
            DynamicFields(data: c.raw, excludeKeys: _cardKnown),
          ],
        ),
      );
    }

    return SubPageScaffold(title: 'Admit Card', child: body);
  }
}
