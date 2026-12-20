import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/attendance_models.dart';
import '../services/attendance_service.dart';
import '../widgets/animated_list_item.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';

/// Per-class attendance history.
///
/// Calls `GET /StudentAttendanceDetailForService/{userId}/{token}/{deviceId}/{courseCode}`
/// and renders every field of each row: AttendanceCode ("P"/"A"),
/// AttendanceDate, AttendanceType, AttendanceTime, BlockReason, Name, LoginName
/// plus any additional keys the server includes.
class AttendanceDetailScreen extends StatefulWidget {
  final AttendanceCourse course;

  const AttendanceDetailScreen({super.key, required this.course});

  @override
  State<AttendanceDetailScreen> createState() => _AttendanceDetailScreenState();
}

class _AttendanceDetailScreenState extends State<AttendanceDetailScreen> {
  final AttendanceService _service = AttendanceService();
  List<AttendanceDetailEntry>? _entries;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final data = await _service.fetchAttendanceDetail(
        widget.course.courseCode,
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _entries = data;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  static const _knownFields = {
    'AttendanceCode',
    'AttendanceDate',
    'AttendanceType',
    'AttendanceTime',
    'BlockReason',
    'Name',
    'LoginName',
  };

  static String _formatDate(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return '';
    final iso = DateTime.tryParse(t);
    if (iso != null) return _pretty(iso);
    var m = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})').firstMatch(t);
    if (m != null) {
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(2)!);
      final y = int.parse(m.group(3)!);
      final month = a > 12 ? b : a;
      final day = a > 12 ? a : b;
      return _pretty(DateTime(y, month, day));
    }
    return t;
  }

  static String _pretty(DateTime d) {
    const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${wd[d.weekday - 1]}, ${d.day.toString().padLeft(2, '0')} ${mo[d.month - 1]}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? NeumorphicLighting.appDark.surface : NeumorphicLighting.appLight.surface;

    return Scaffold(
      backgroundColor: surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(Icons.arrow_back_ios_new_rounded,
                          color: AppColors.textPrimary, size: 20),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          widget.course.courseCode,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.headline.copyWith(fontSize: 20),
                        ),
                        if (widget.course.courseName.isNotEmpty)
                          Text(
                            widget.course.courseName,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
            ),
            Expanded(child: _buildBody(isDark)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(bool isDark) {
    if (_loading) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: List.generate(
          6,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: ShimmerLoading(width: double.infinity, height: 88, borderRadius: AppRadius.lg),
          ),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(_error!),
          onRetry: _load,
        ),
      );
    }
    final entries = _entries ?? const <AttendanceDetailEntry>[];
    if (entries.isEmpty) {
      return const Center(
        child: Text('No attendance records for this course yet.',
            style: AppTextStyles.body),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.dockBuffer + AppSpacing.xl),
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        itemCount: entries.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) return _buildSummary(entries, isDark);
          final e = entries[index - 1];
          return AnimatedListItem(
            index: index,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _DetailCard(entry: e, isDark: isDark),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummary(List<AttendanceDetailEntry> entries, bool isDark) {
    final present = entries.where((e) => e.isPresent).length;
    final absent = entries.where((e) => e.isAbsent).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: NeumorphicSurface(
        padding: const EdgeInsets.all(AppSpacing.lg),
        lighting: isDark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _SummaryCount(label: 'Present', value: '$present', color: const Color(0xFF009A29)),
            _SummaryCount(label: 'Absent', value: '$absent', color: const Color(0xFFDC2626)),
            _SummaryCount(
              label: 'Total',
              value: '${entries.length}',
              color: AppColors.primaryBlue,
            ),
            if (widget.course.totalPercent != null)
              _SummaryCount(
                label: 'Percent',
                value: '${widget.course.totalPercent!.toStringAsFixed(widget.course.totalPercent! % 1 == 0 ? 0 : 1)}%',
                color: AppColors.textPrimary,
              ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCount extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _SummaryCount({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: AppTextStyles.headline.copyWith(color: color, fontSize: 20)),
        const SizedBox(height: 2),
        Text(label, style: AppTextStyles.caption),
      ],
    );
  }
}

class _DetailCard extends StatelessWidget {
  final AttendanceDetailEntry entry;
  final bool isDark;
  const _DetailCard({required this.entry, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final present = entry.isPresent;
    final absent = entry.isAbsent;
    final badgeColor = present
        ? const Color(0xFF009A29)
        : absent
            ? const Color(0xFFDC2626)
            : AppColors.textTertiary;

    final extras = entry.raw.entries
        .where((kv) =>
            !_AttendanceDetailScreenState._knownFields.contains(kv.key) &&
            kv.value != null &&
            kv.value.toString().trim().isNotEmpty)
        .toList();

    return NeumorphicSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      lighting: isDark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  entry.attendanceCode.isEmpty ? '—' : entry.attendanceCode,
                  style: AppTextStyles.headline
                      .copyWith(color: badgeColor, fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _AttendanceDetailScreenState._formatDate(entry.attendanceDate),
                      style: AppTextStyles.subhead
                          .copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (entry.attendanceType.isNotEmpty) '[${entry.attendanceType}]',
                        if (entry.attendanceTime.isNotEmpty) entry.attendanceTime,
                      ].join(' - '),
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              if (entry.attendanceType.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.brandOrangeGlow.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    entry.attendanceType,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.brandOrangeGlow,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                  ),
                ),
            ],
          ),
          if (entry.hasBlockReason) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.block_rounded, size: 14, color: AppColors.error),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Block Reason : ${entry.blockReason}',
                    style: AppTextStyles.caption.copyWith(color: AppColors.error),
                  ),
                ),
              ],
            ),
          ],
          if (entry.name.isNotEmpty || entry.loginName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Faculty : ${entry.name}${entry.loginName.isNotEmpty ? ' (UID : ${entry.loginName})' : ''}',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (extras.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 2,
              children: [
                for (final kv in extras)
                  Text(
                    '${kv.key}: ${kv.value}',
                    style: AppTextStyles.caption.copyWith(fontSize: 10),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
