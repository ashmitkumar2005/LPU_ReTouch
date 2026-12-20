import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import '../services/auth_service.dart';
import '../core/theme/design_tokens.dart';
import '../core/theme/app_text_styles.dart';
import '../widgets/app_card.dart';
import '../widgets/animated_list_item.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/timetable_class_card.dart';
import '../utils/timetable_parser.dart';
import '../main.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  final _authService = AuthService();
  List<dynamic>? _timetable;
  List<dynamic> _makeups = [];
  bool _loading = true;
  int _selectedDayIndex = 0;
  String? _error;

  final List<String> _weekDays = [
    "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"
  ];

  final List<String> _shortDays = [
    "MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"
  ];

  // ─── DEMO PREVIEW ────────────────────────────────────────────────────────
  // Temporary: set to false to go back to the real empty state.
  static const bool kShowDemoClasses = true;

  static const _demoClasses = [
    ('CSE202', '26-505', '09:00 AM - 10:00 AM', ClassAttendanceStatus.present),
    ('CSE205', '34-602', '11:00 AM - 12:00 PM', ClassAttendanceStatus.absent),
    ('CSE276', '26-505', '02:00 PM - 03:00 PM', ClassAttendanceStatus.notMarked),
    ('CSE301', '34-604', '03:00 PM - 04:00 PM', ClassAttendanceStatus.upcoming),
  ];

  @override
  void initState() {
    super.initState();
    // Initialize to current day (1=Mon, ..., 7=Sun)
    final now = DateTime.now();
    _selectedDayIndex = now.weekday - 1;
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    try {
      if (mounted) setState(() { _loading = true; _error = null; });
      // If we are forcing refresh, we should also validate the session
      if (forceRefresh) {
        await _authService.validateSession();
      }
      // Timetable + makeup fetches are independent — run concurrently.
      Future<List<dynamic>> safeMakeups() async {
        try {
          return await _authService.fetchMakeupAdjustments() ?? [];
        } catch (e) {
          print('[TIMETABLE_SCREEN] Makeup fetch failed: $e');
          return <dynamic>[];
        }
      }

      final ttResults = await Future.wait<dynamic>([
        _authService.fetchTimetable(),
        safeMakeups(),
      ]);
      final timetable = ttResults[0] as List<dynamic>?;
      final makeups = (ttResults[1] as List<dynamic>?) ?? const <dynamic>[];
      if (mounted) {
        setState(() {
          _timetable = timetable;
          _makeups = makeups;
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

  Map<String, List<Map<String, String>>> _groupTimetable() {
    final Map<String, List<Map<String, String>>> grouped = {};
    for (var day in _weekDays) {
      grouped[day] = [];
    }

    if (_timetable != null) {
      print('[TIMETABLE_SCREEN] Grouping ${_timetable!.length} items');
      for (var t in _timetable!) {
        // Prefers AttendanceDay, falls back to WeekDay/Day; returns null for
        // the official placeholder row (Day == 0 / AttendanceDay == "NA").
        final day = resolveWeekdayName(t);
        if (day == null) continue;

        if (grouped.containsKey(day)) {
          final String desc = t['Description']?.toString() ?? 'N/A';
          final String time = (t['AttendanceTime']?.toString() ?? 'N/A').trim();

          final codeMatch = RegExp(r'C:([^\s/]+)').firstMatch(desc);
          final groupMatch = RegExp(r'G:([^\s/]+)').firstMatch(desc);
          final roomMatch = RegExp(r'R:\s?([^\n/]+)').firstMatch(desc);

          String code = codeMatch?.group(1) ?? '';
          String group = groupMatch?.group(1) ?? '';
          String room = roomMatch?.group(1)?.trim() ?? '';
          String type = desc.split('/').first.trim();

          if (code.isEmpty) code = type;

          grouped[day]!.add({
            'code': code.toUpperCase(),
            'type': type,
            'group': group,
            'room': room.isNotEmpty ? room : 'Room',
            'time': time,
          });
        } else {
          print('[TIMETABLE_SCREEN] Unmatched day for: $t');
        }
      }
      _mergeMakeupClasses(grouped);
    } else {
      print('[TIMETABLE_SCREEN] Timetable data is NULL');
      _mergeMakeupClasses(grouped);
    }
    return grouped;
  }

  /// Adds date-specific makeup classes into the weekday group for the
  /// current week. Makeup entries have no weekday field, so they are placed
  /// by resolving MakeupAdjustmentDate to an actual date in this week.
  void _mergeMakeupClasses(Map<String, List<Map<String, String>>> grouped) {
    if (_makeups.isEmpty) return;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));

    for (final item in _makeups) {
      if (item is! Map) continue;
      final rawDate = item['MakeupAdjustmentDate']?.toString().trim() ?? '';
      final date = parseMakeupDate(rawDate);
      if (date == null) {
        print('[TIMETABLE_SCREEN] Unparsed makeup date: "$rawDate"');
        continue;
      }
      final offset = date.difference(monday).inDays;
      if (offset < 0 || offset > 6) continue; // outside the displayed week

      final day = _weekDays[offset];
      final entry = makeupEntryForDay(item, weekday: day);
      if (entry != null) grouped[day]!.add(entry);
    }
  }

  Future<void> _onRefresh() async {
    HapticFeedback.mediumImpact();
    await _load(forceRefresh: true);
  }

  Widget _buildDaySelector() {
    return Container(
      height: 120,
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: ListView.builder(
        clipBehavior: Clip.none,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenH, vertical: 25),
        physics: const BouncingScrollPhysics(),
        itemCount: _weekDays.length,
        itemBuilder: (context, index) {
          final isSelected = _selectedDayIndex == index;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final lighting = (isDark
                  ? NeumorphicLighting.appDark
                  : NeumorphicLighting.appLight)
              .copyWith(radius: 15);

          final label = Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _shortDays[index],
                style: AppTextStyles.caption.copyWith(
                  fontWeight: FontWeight.w900,
                  color: isSelected ? const Color(0xFF111111) : AppColors.textTertiary,
                ),
              ),
              if (isSelected)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  width: 4,
                  height: 4,
                  decoration: const BoxDecoration(
                    color: Color(0xFF111111),
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          );

          return Padding(
            padding: const EdgeInsets.only(right: 16),
            child: GestureDetector(
              onTap: () {
                setState(() => _selectedDayIndex = index);
              },
              child: isSelected
                  ? AnimatedContainer(
                      duration: AppDurations.fast,
                      width: 55,
                      height: 70,
                      decoration: BoxDecoration(
                        // Same orange as the "LPU TOUCH" wordmark on Home.
                        color: AppColors.brandOrangeGlow,
                        borderRadius: BorderRadius.circular(15),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.brandOrangeGlow.withValues(
                              alpha: 0.30,
                            ),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: label,
                    )
                  : SizedBox(
                      width: 55,
                      height: 70,
                      child: NeumorphicSurface(
                        lighting: lighting,
                        child: label,
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groupedData = _groupTimetable();
    final selectedDay = _weekDays[_selectedDayIndex];
    final classes = groupedData[selectedDay] ?? [];

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return TabSwipeArea(
      index: 1,
      child: Scaffold(
      backgroundColor: isDark
          ? NeumorphicLighting.appDark.surface
          : NeumorphicLighting.appLight.surface,
      appBar: AppBar(
        title: const Text('Weekly Schedule', style: AppTextStyles.navBarTitle),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
      ),
      body: _loading
          ? const _TimetableSkeleton()
          : _error != null
              ? ErrorRetryWidget(
                  message: ErrorRetryWidget.friendlyMessage(_error!),
                  onRetry: _load,
                )
              : RefreshIndicator(
                  onRefresh: _onRefresh,
                  color: AppColors.primaryBlue,
                  backgroundColor: AppColors.bgWhite,
                  child: Column(
                  children: [
                _buildDaySelector(),
                Expanded(
                  child: classes.isEmpty && !kShowDemoClasses 
                  ? AnimatedListItem(
                      index: 0,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenH,
                          40,
                          AppSpacing.screenH,
                          0,
                        ),
                        child: NeumorphicSurface(
                          padding: const EdgeInsets.all(AppSpacing.xxl),
                          lighting: isDark
                              ? NeumorphicLighting.appDark
                              : NeumorphicLighting.appLight,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.brandOrangeGlow
                                      .withValues(alpha: 0.12),
                                ),
                                child: Icon(
                                  Icons.event_available_outlined,
                                  size: 28,
                                  color: AppColors.brandOrangeGlow,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No classes scheduled for $selectedDay',
                                style: AppTextStyles.body
                                    .copyWith(color: AppColors.textTertiary),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(AppSpacing.screenH),
                      physics: const BouncingScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: AppSpacing.xl,
                        crossAxisSpacing: AppSpacing.xl,
                        mainAxisExtent: 96,
                      ),
                      itemCount: classes.isEmpty
                          ? _demoClasses.length
                          : classes.length,
                      itemBuilder: (context, index) {
                        if (classes.isEmpty) {
                          final d = _demoClasses[index];
                          return AnimatedListItem(
                            index: index,
                            key: ValueKey('${selectedDay}_demo_$index'),
                            child: TimetableClassCard(
                              code: d.$1,
                              room: d.$2,
                              time: d.$3,
                              status: d.$4,
                            ),
                          );
                        }
                        final c = classes[index];
                        final isMakeup = c['status'] == 'makeup';
                        return AnimatedListItem(
                          index: index,
                          key: ValueKey('${selectedDay}_$index'),
                          child: TimetableClassCard(
                            code: c['code'] ?? '',
                            room: c['room'] ?? 'Room',
                            time: (c['time'] ?? '').isEmpty ? '—' : c['time']!,
                            isMakeup: isMakeup,
                            makeupDate: isMakeup ? c['date'] : null,
                          ),
                        );
                      },
                    ),
                ),
              ],
            ),
      ),
      ),
    );
  }
}

class _TimetableSkeleton extends StatelessWidget {
  const _TimetableSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Day Selector Skeleton
        SizedBox(
          height: 120,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenH, vertical: 25),
            itemCount: 7,
            itemBuilder: (_, __) => Padding(
              padding: const EdgeInsets.only(right: 16),
              child: const ShimmerLoading(width: 55, height: 70, borderRadius: 15),
            ),
          ),
        ),
        // Subjects Grid Skeleton
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenH),
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: AppSpacing.xl,
              crossAxisSpacing: AppSpacing.xl,
              mainAxisExtent: 96,
            ),
            itemCount: 6,
            itemBuilder: (_, __) => ShimmerLoading.card(height: 96),
          ),
        ),
      ],
    );
  }
}
