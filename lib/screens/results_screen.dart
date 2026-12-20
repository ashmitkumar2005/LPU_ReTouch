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

/// Results hub.
///
/// Tabs map 1:1 to endpoints:
///  - Result        → GET /StudentResultForService/{userId}/{token}/{deviceId}
///  - Marks Detail  → GET /StudentResultMarksForService/...
///  - Student Marks → GET mobileapi /api/Student/GetStudentMarks
///  - Reappear      → GET /StudentReappearResultForService/...
///  - Tasks         → GET /GetStudentAcademicTaskMarks/{token}/{deviceId}/{userId}
class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  final AcademicService _service = AcademicService();

  Future<_ResultBundle>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool forceRefresh = false}) {
    setState(() {
      _future = _fetch(forceRefresh: forceRefresh);
    });
  }

  Future<void> _refresh() async {
    _load(forceRefresh: true);
  }

  Future<_ResultBundle> _fetch({required bool forceRefresh}) async {
    Future<T?> safe<T>(Future<T> Function() f) async {
      try {
        return await f();
      } catch (e) {
        debugPrint('[RESULTS] partial failure: $e');
        return null;
      }
    }

    final results = await Future.wait<dynamic>([
      safe(() => _service.fetchSemesterResults(forceRefresh: forceRefresh)),
      safe(() => _service.fetchMarksDetail(forceRefresh: forceRefresh)),
      safe(() => _service.fetchStudentMarks(forceRefresh: forceRefresh)),
      safe(() => _service.fetchReappearResults(forceRefresh: forceRefresh)),
      safe(() => _service.fetchAssignmentMarks(forceRefresh: forceRefresh)),
      safe(() => _service.fetchOdlMarks(forceRefresh: forceRefresh)),
    ]);

    final bundle = _ResultBundle(
      semester: results[0] as List<SemesterResultRow>?,
      marksDetail: results[1] as List<MarksDetailRow>?,
      studentMarks: results[2] as List<SubjectMarksRow>?,
      reappear: results[3] as List<ReappearResultRow>?,
      assignments: results[4] as List<AssignmentMarksRow>?,
      odlMarks: results[5] as List<OdlMarksRow>?,
    );
    if (bundle.allFailed) {
      throw Exception('Could not load results. Check your connection and try again.');
    }
    return bundle;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_ResultBundle>(
      future: _future,
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final bundle = snap.data;
        final error = snap.hasError ? snap.error.toString() : null;

        if (loading) {
          return const SubPageScaffold(
            title: 'Result',
            child: _ResultsSkeleton(),
          );
        }
        if (error != null || bundle == null) {
          return SubPageScaffold(
            title: 'Result',
            child: ErrorRetryWidget(
              message: ErrorRetryWidget.friendlyMessage(error ?? 'No data'),
              onRetry: _load,
            ),
          );
        }

        return DefaultTabController(
          length: 5,
          child: SubPageScaffold(
            title: 'Result',
            child: Column(
              children: [
                const TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelStyle: TextStyle(fontFamily: 'SF Pro Text', fontSize: 12, fontWeight: FontWeight.w700),
                  tabs: [
                    Tab(text: 'Result'),
                    Tab(text: 'Marks Detail'),
                    Tab(text: 'Student Marks'),
                    Tab(text: 'Reappear'),
                    Tab(text: 'Tasks'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _SemesterResultsTab(bundle: bundle, onRefresh: _refresh),
                      _MarksDetailTab(rows: bundle.marksDetail, onRefresh: _refresh),
                      _StudentMarksTab(rows: bundle.studentMarks, onRefresh: _refresh),
                      _ReappearTab(rows: bundle.reappear, onRefresh: _refresh),
                      _AssignmentsTab(rows: bundle.assignments, onRefresh: _refresh),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ResultBundle {
  final List<SemesterResultRow>? semester;
  final List<MarksDetailRow>? marksDetail;
  final List<SubjectMarksRow>? studentMarks;
  final List<ReappearResultRow>? reappear;
  final List<AssignmentMarksRow>? assignments;
  final List<OdlMarksRow>? odlMarks;

  const _ResultBundle({
    required this.semester,
    required this.marksDetail,
    required this.studentMarks,
    required this.reappear,
    required this.assignments,
    required this.odlMarks,
  });

  bool get allFailed =>
      semester == null &&
      marksDetail == null &&
      studentMarks == null &&
      reappear == null &&
      assignments == null;
}

// ─── Shared helpers ───────────────────────────────────────────────────────────

bool _isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

Widget _card(BuildContext context, {required Widget child}) {
  final dark = _isDark(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: NeumorphicSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
      child: child,
    ),
  );
}

Widget _emptyState(BuildContext context, String message, Future<void> Function() onRefresh) {
  return RefreshIndicator(
    onRefresh: onRefresh,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(color: AppColors.textTertiary),
            ),
          ),
        ),
      ],
    ),
  );
}

const _bottomPad = EdgeInsets.fromLTRB(
  AppSpacing.lg,
  AppSpacing.sm,
  AppSpacing.lg,
  AppSpacing.dockBuffer + AppSpacing.xl,
);

// ─── Tab 1: Semester results ──────────────────────────────────────────────────

class _SemesterResultsTab extends StatelessWidget {
  final _ResultBundle bundle;
  final Future<void> Function() onRefresh;
  const _SemesterResultsTab({required this.bundle, required this.onRefresh});

  static const _known = {
    'RomanTerm', 'CourseCode', 'Course', 'TermPercentOrTGPA', 'GradeOrMarks',
  };

  @override
  Widget build(BuildContext context) {
    final rows = bundle.semester ?? const <SemesterResultRow>[];
    if (rows.isEmpty) {
      return _emptyState(context, 'No result published yet.', onRefresh);
    }

    // Preserve server order while grouping by term.
    final terms = <String>[];
    final byTerm = <String, List<SemesterResultRow>>{};
    for (final r in rows) {
      final key = r.romanTerm.isEmpty ? '—' : r.romanTerm;
      if (!byTerm.containsKey(key)) {
        byTerm[key] = [];
        terms.add(key);
      }
      byTerm[key]!.add(r);
    }

    final odl = bundle.odlMarks ?? const <OdlMarksRow>[];

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: _bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          for (final term in terms)
            _card(
              context,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Term $term',
                          style: AppTextStyles.headline.copyWith(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (byTerm[term]!.first.termPercentOrTgpa.isNotEmpty)
                        InfoChip(() {
                          final v = byTerm[term]!.first.termPercentOrTgpa;
                          final u = v.toUpperCase();
                          return (u.startsWith('TGPA') || u.startsWith('CGPA')) ? v : 'TGPA $v';
                        }()),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final r in byTerm[term]!)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.course.isNotEmpty ? r.course : r.courseCode,
                                      style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                    if (r.courseCode.isNotEmpty && r.course.isNotEmpty && r.course != r.courseCode)
                                      Text(r.courseCode, style: AppTextStyles.caption),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              InfoChip(r.gradeLabel, color: AppColors.primaryBlue),
                            ],
                          ),
                          DynamicFields(data: r.raw, excludeKeys: _known),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (odl.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('ODL Marks', style: AppTextStyles.title3.copyWith(fontSize: 16)),
            const SizedBox(height: 8),
            for (final m in odl)
              _card(
                context,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(m.courseName, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w700)),
                        ),
                        if (m.termId.isNotEmpty) InfoChip('Term ${m.termId}'),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${m.marksType}  •  ${m.marksObtained}/${m.maximumMarks}  •  Wt ${m.wtMarksObtained}/${m.wtMaximumMarks}',
                        style: AppTextStyles.caption.copyWith(color: AppColors.textPrimary)),
                    DynamicFields(
                      data: m.raw,
                      excludeKeys: const {
                        'TermId', 'CourseName', 'MarksType', 'MaximumMarks', 'MarksObtained',
                        'WtMaximumMarks', 'WtMarksObtained',
                      },
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ─── Tab 2: Marks detail (UMS) ────────────────────────────────────────────────

class _MarksDetailTab extends StatelessWidget {
  final List<MarksDetailRow>? rows;
  final Future<void> Function() onRefresh;
  const _MarksDetailTab({required this.rows, required this.onRefresh});

  static const _known = {
    'Termid', 'TermId', 'CourseCode', 'Coursename', 'CourseName', 'ExamType', 'ExamTypeShortName',
    'MarksObtd', 'MarksObtained', 'MarksMax', 'MaximumMarks', 'WMarksObtd', 'WtMarksObtained',
    'WeightMarksMax', 'WtMaximumMarks',
  };

  @override
  Widget build(BuildContext context) {
    final list = rows ?? const <MarksDetailRow>[];
    if (list.isEmpty) {
      return _emptyState(context, 'No marks detail available.', onRefresh);
    }

    final terms = <String>[];
    final grouped = <String, List<MarksDetailRow>>{};
    for (final r in list) {
      final t = r.termId.isEmpty ? '—' : r.termId;
      if (!grouped.containsKey(t)) {
        grouped[t] = [];
        terms.add(t);
      }
      grouped[t]!.add(r);
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: _bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          for (final t in terms) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Text('Term $t', style: AppTextStyles.title3.copyWith(fontSize: 16)),
            ),
            for (final r in grouped[t]!)
              _card(
                context,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${r.courseCode}  ${r.courseName}'.trim(),
                            style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (r.examType.isNotEmpty) InfoChip(r.examType),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${r.marksObtd}/${r.marksMax}', style: AppTextStyles.body.copyWith(fontSize: 15)),
                    Text('Weighted ${r.wMarksObtd}/${r.weightMarksMax}', style: AppTextStyles.caption),
                    DynamicFields(data: r.raw, excludeKeys: _known),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ─── Tab 3: Student marks (mobileapi) ────────────────────────────────────────

class _StudentMarksTab extends StatelessWidget {
  final List<SubjectMarksRow>? rows;
  final Future<void> Function() onRefresh;
  const _StudentMarksTab({required this.rows, required this.onRefresh});

  static const _known = {
    'termId', 'TermId', 'courseCode', 'CourseCode', 'coursename', 'CourseName',
    'examTypeShortName', 'ExamType', 'marksObtd', 'MarksObtd', 'marksMax', 'MarksMax',
    'wMarksObtd', 'WMarksObtd', 'weightMarksMax', 'WeightMarksMax',
  };

  @override
  Widget build(BuildContext context) {
    final list = rows ?? const <SubjectMarksRow>[];
    if (list.isEmpty) {
      return _emptyState(context, 'No marks available.', onRefresh);
    }

    final terms = <String>[];
    final byTerm = <String, List<SubjectMarksRow>>{};
    for (final r in list) {
      final t = r.termId.isEmpty ? '—' : r.termId;
      if (!byTerm.containsKey(t)) {
        byTerm[t] = [];
        terms.add(t);
      }
      byTerm[t]!.add(r);
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: _bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          for (final t in terms) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Text('Term $t', style: AppTextStyles.title3.copyWith(fontSize: 16)),
            ),
            for (final r in byTerm[t]!)
              _card(
                context,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r.courseCode}  ${r.courseName}'.trim(),
                      style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (r.examType.isNotEmpty) InfoChip(r.examType),
                        InfoChip('${r.marksObtd}/${r.marksMax}', color: AppColors.primaryBlue),
                        if (r.wMarksObtd.isNotEmpty || r.weightMarksMax.isNotEmpty)
                          InfoChip('Wt ${r.wMarksObtd}/${r.weightMarksMax}', color: AppColors.success),
                      ],
                    ),
                    DynamicFields(data: r.raw, excludeKeys: _known),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ─── Tab 4: Reappear ──────────────────────────────────────────────────────────

class _ReappearTab extends StatelessWidget {
  final List<ReappearResultRow>? rows;
  final Future<void> Function() onRefresh;
  const _ReappearTab({required this.rows, required this.onRefresh});

  static const _known = {'Termid', 'TermId', 'RomanTerm', 'CourseCode', 'GradeOrMarks', 'DetailTerm'};

  @override
  Widget build(BuildContext context) {
    final list = rows ?? const <ReappearResultRow>[];
    if (list.isEmpty) {
      return _emptyState(context, 'No reappear records.', onRefresh);
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        padding: _bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        itemCount: list.length,
        itemBuilder: (context, i) {
          final r = list[i];
          return _card(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (r.romanTerm.isNotEmpty) InfoChip('Sem ${r.romanTerm}'),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(r.courseCode, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    if (r.termId.isNotEmpty) Text('Term ${r.termId}', style: AppTextStyles.caption),
                  ],
                ),
                const SizedBox(height: 6),
                Text('Grade : ${r.gradeOrMarks}', style: AppTextStyles.body.copyWith(fontSize: 14)),
                if (r.detailTerm.isNotEmpty)
                  Text('Remarks : ${r.detailTerm}', style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary)),
                DynamicFields(data: r.raw, excludeKeys: _known),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ─── Tab 5: Assignment / academic task marks ─────────────────────────────────

class _AssignmentsTab extends StatelessWidget {
  final List<AssignmentMarksRow>? rows;
  final Future<void> Function() onRefresh;
  const _AssignmentsTab({required this.rows, required this.onRefresh});

  static const _known = {
    'CourseCode', 'Title', 'Category', 'MarksObtained', 'MaxMarks', 'Reason',
    'MarksOBT', 'MarksPercentage', 'FileUrl',
  };

  @override
  Widget build(BuildContext context) {
    final list = rows ?? const <AssignmentMarksRow>[];
    if (list.isEmpty) {
      return _emptyState(context, 'No assignment / task marks yet.', onRefresh);
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        padding: _bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        itemCount: list.length,
        itemBuilder: (context, i) {
          final r = list[i];
          return _card(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(r.courseCode, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    if (r.category.isNotEmpty) InfoChip(r.category),
                  ],
                ),
                if (r.title.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(r.title, style: AppTextStyles.body.copyWith(fontSize: 14)),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (r.marksObtained.isNotEmpty || r.maxMarks.isNotEmpty)
                      InfoChip('Marks: ${r.marksObtained}/${r.maxMarks}', color: AppColors.primaryBlue),
                    if (r.marksObt.isNotEmpty) InfoChip('OBT ${r.marksObt}'),
                    if (r.marksPercentage.isNotEmpty) InfoChip('${r.marksPercentage}%', color: AppColors.success),
                  ],
                ),
                if (r.reason.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Reason : ${r.reason}', style: AppTextStyles.caption),
                  ),
                if (r.fileUrl.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(r.fileUrl, style: AppTextStyles.caption.copyWith(fontSize: 10)),
                  ),
                DynamicFields(data: r.raw, excludeKeys: _known),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ResultsSkeleton extends StatelessWidget {
  const _ResultsSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      physics: const NeverScrollableScrollPhysics(),
      children: List.generate(
        5,
        (_) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: ShimmerLoading(width: double.infinity, height: 96, borderRadius: AppRadius.lg),
        ),
      ),
    );
  }
}
