import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/attendance_models.dart';
import '../services/attendance_service.dart';
import '../services/auth_service.dart';
import '../widgets/animated_list_item.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';
import 'attendance_detail_screen.dart';
import '../main.dart';
import 'attendance_rectification_screen.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final AttendanceService _service = AttendanceService(AuthService());
  List<AttendanceCourse>? _courses;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final courses = await _service.fetchAttendanceCourses(forceRefresh: forceRefresh);
      courses.sort((a, b) => (a.totalPercent ?? 0).compareTo(b.totalPercent ?? 0));
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return TabSwipeArea(
      index: 2,
      child: Scaffold(
      backgroundColor: isDark
          ? NeumorphicLighting.appDark.surface
          : NeumorphicLighting.appLight.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.md,
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                bottom: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  const SizedBox(width: 44),
                  Expanded(
                    child: Center(
                      child: Text(
                        'Attendance',
                        style: AppTextStyles.headline.copyWith(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AttendanceRectificationScreen(),
                      ),
                    ),
                    borderRadius: BorderRadius.circular(22),
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(Icons.edit_calendar_rounded,
                          color: AppColors.brandOrangeGlow, size: 22),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildContent(isDark)),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildContent(bool isDark) {
    if (_isLoading) return const _AttendanceSkeleton();

    if (_error != null) {
      return Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(_error!),
          onRetry: _fetchData,
        ),
      );
    }

    final courses = _courses ?? const <AttendanceCourse>[];
    if (courses.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _fetchData(forceRefresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text(
                'No attendance data available yet.',
                style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      );
    }

    // Overall: prefer the aggregate UMS returns in `Total`, else average of
    // per-course percentages.
    double avgPercent = 0.0;
    final agg = courses.first.total;
    if (agg != null) {
      avgPercent = agg;
    } else if (courses.isNotEmpty) {
      final vals = courses.map((c) => c.totalPercent ?? 0).where((v) => v > 0).toList();
      if (vals.isNotEmpty) avgPercent = vals.reduce((a, b) => a + b) / vals.length;
    }

    return RefreshIndicator(
      onRefresh: () => _fetchData(forceRefresh: true),
      child: CustomScrollView(
        clipBehavior: Clip.none,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            sliver: SliverToBoxAdapter(child: _buildOverallCard(avgPercent, isDark)),
          ),
          SliverPadding(
            padding: const EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              bottom: AppSpacing.dockBuffer + AppSpacing.xl,
            ),
            sliver: SliverList.builder(
              itemCount: courses.length,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: AnimatedListItem(
                  index: index,
                  child: _CourseCard(course: courses[index], isDark: isDark),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverallCard(double avgPercent, bool isDark) {
    return AnimatedListItem(
      index: 0,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        child: NeumorphicSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          lighting: isDark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Overall Attendance', style: AppTextStyles.headline.copyWith(fontSize: 18)),
                  const SizedBox(height: 8),
                  Text('Keep it above 75%!', style: AppTextStyles.footnote),
                ],
              ),
              _PercentRing(percent: avgPercent, size: 80, strokeWidth: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  final AttendanceCourse course;
  final bool isDark;

  const _CourseCard({required this.course, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final c = course;
    final meta = <(String, String)>[
      if (c.courseName.isNotEmpty) ('Course', c.courseName),
      if (c.courseType.isNotEmpty) ('Type', c.courseType),
      if (c.group.isNotEmpty) ('Group', c.group),
      if (c.section.isNotEmpty) ('Section', c.section),
      if (c.room.isNotEmpty) ('Room', c.room),
      if (c.rollNumber.isNotEmpty) ('Roll No', c.rollNumber),
      if (c.batchYear.isNotEmpty) ('Batch', c.batchYear),
      if (c.lastDate.isNotEmpty) ('Last Date', c.lastDate),
      if (c.dutyLeave.isNotEmpty) ('Duty Leave', c.dutyLeave),
      if (c.name.isNotEmpty && c.name != c.faculty) ('Name', c.name),
    ];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => AttendanceDetailScreen(course: c)),
      ),
      child: NeumorphicSurface(
        padding: const EdgeInsets.all(AppSpacing.md),
        lighting: isDark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _PercentRing(
                  percent: c.totalPercent ?? 0,
                  size: 56,
                  strokeWidth: 5,
                  isDark: isDark,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.courseCode,
                        style: AppTextStyles.body.copyWith(fontWeight: FontWeight.bold, fontSize: 15),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        c.faculty,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.textSecondary.withOpacity(0.7),
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          'Attended ${c.attendedLabel}',
                          style: AppTextStyles.caption.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryBlue,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
              ],
            ),
            if (meta.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (final m in meta)
                    Text(
                      '${m.$1}: ${m.$2}',
                      style: AppTextStyles.caption.copyWith(fontSize: 10),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PercentRing extends StatelessWidget {
  final double percent;
  final double size;
  final double strokeWidth;
  final bool isDark;

  const _PercentRing({
    required this.percent,
    required this.size,
    required this.strokeWidth,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isDark || Theme.of(context).brightness == Brightness.dark;
    Color progressColor = AppColors.primaryBlue;
    if (percent >= 80) {
      progressColor = Colors.green.shade600;
    } else if (percent >= 75) {
      progressColor = Colors.orange.shade400;
    } else {
      progressColor = Colors.red.shade500;
    }

    final lighting = (dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight)
        .copyWith(radius: 999);

    return SizedBox(
      width: size,
      height: size,
      child: NeumorphicSurface(
        lighting: lighting,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: (percent / 100).clamp(0.0, 1.0),
              strokeWidth: strokeWidth,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation<Color>(progressColor),
              strokeCap: StrokeCap.round,
            ),
            Center(
              child: Text(
                '${percent.toInt()}%',
                style: AppTextStyles.caption.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: size * 0.28,
                  color: dark ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttendanceSkeleton extends StatelessWidget {
  const _AttendanceSkeleton();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.sm),
          ShimmerLoading.card(height: 120),
          const SizedBox(height: AppSpacing.xl),
          for (var i = 0; i < 5; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: ShimmerLoading(width: double.infinity, height: 96, borderRadius: AppRadius.lg),
            ),
        ],
      ),
    );
  }
}
