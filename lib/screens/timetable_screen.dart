import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import '../services/auth_service.dart';
import '../services/cache_fetch_result.dart';
import '../core/theme/design_tokens.dart';
import '../core/theme/app_text_styles.dart';
import '../widgets/app_card.dart';
import '../widgets/animated_list_item.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/schedule_notice.dart';
import '../widgets/timetable_class_card.dart';
import '../utils/timetable_parser.dart';
import '../main.dart';

class TimetableScreen extends StatefulWidget {
  final AuthService? authService;

  const TimetableScreen({super.key, this.authService});

  @override
  State<TimetableScreen> createState() => TimetableScreenState();
}

class TimetableScreenState extends State<TimetableScreen> {
  late final AuthService _authService;
  List<dynamic>? _timetable;
  List<dynamic> _makeups = [];
  bool _loading = true;
  bool _timetableUnavailable = false;
  bool _makeupUnavailable = false;
  bool _refreshFailed = false;
  bool _timetableStale = false;
  bool _makeupsStale = false;
  DateTime? _timetableWrittenAt;
  DateTime? _makeupsWrittenAt;
  int _selectedDayIndex = 0;
  String? _error;
  int _requestGeneration = 0;
  Future<void>? _refreshInFlight;

  bool get _hasStaleSchedule => _timetableStale || _makeupsStale;

  DateTime? get _staleScheduleWrittenAt {
    if (_timetableStale && _makeupsStale) {
      final tt = _timetableWrittenAt;
      final mk = _makeupsWrittenAt;
      if (tt != null && mk != null) return tt.isBefore(mk) ? tt : mk;
      return tt ?? mk;
    }
    return _timetableStale ? _timetableWrittenAt : _makeupsWrittenAt;
  }

  final List<String> _weekDays = [
    "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"
  ];

  final List<String> _shortDays = [
    "MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"
  ];

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();
    // Initialize to current day (1=Mon, ..., 7=Sun)
    final now = DateTime.now();
    _selectedDayIndex = now.weekday - 1;
    _load();
  }

  bool _hasVisibleSelectedDayMakeups() {
    if (_makeups.isEmpty) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final selectedDay = _weekDays[_selectedDayIndex];
    for (final item in _makeups) {
      if (item is! Map) continue;
      final date = parseMakeupDate(
          item['MakeupAdjustmentDate']?.toString().trim() ?? '');
      if (date == null) continue;
      final offset = date.difference(monday).inDays;
      if (offset < 0 || offset > 6) continue;
      if (_weekDays[offset] == selectedDay &&
          makeupEntryForDay(item, weekday: selectedDay) != null) {
        return true;
      }
    }
    return false;
  }

  bool get _hasVisibleSchedule =>
      _timetable != null || _hasVisibleSelectedDayMakeups();

  /// Exposed for integration tests that need to start a refresh while the
  /// initial load is still in flight.
  @visibleForTesting
  Future<void> reload({bool forceRefresh = false}) =>
      _load(forceRefresh: forceRefresh);

  Future<void> _load({bool forceRefresh = false}) {
    if (forceRefresh) {
      final active = _refreshInFlight;
      if (active != null) return active;
      late final Future<void> future;
      future = _performLoad(forceRefresh: true).whenComplete(() {
        if (identical(_refreshInFlight, future)) _refreshInFlight = null;
      });
      _refreshInFlight = future;
      return future;
    }
    return _performLoad(forceRefresh: false);
  }

  Future<void> _performLoad({required bool forceRefresh}) async {
    final generation = ++_requestGeneration;
    final hadScheduleData = _hasVisibleSchedule;
    if (mounted) {
      setState(() {
        _error = null;
        _refreshFailed = false;
      });
    }
    try {
      // Timetable + makeup fetches are independent — run concurrently.
      Future<CacheFetchResult<List<dynamic>>?> safeMakeups() async {
        try {
          return await _authService.fetchMakeupAdjustmentsResult(
              forceRefresh: forceRefresh);
        } catch (e) {
          print('[TIMETABLE_SCREEN] Makeup fetch failed: $e');
          return null;
        }
      }

      final ttResults = await Future.wait<dynamic>([
        _authService.fetchTimetableResult(forceRefresh: forceRefresh),
        safeMakeups(),
      ]);
      if (!mounted || generation != _requestGeneration) return;
      final timetableResult =
          ttResults[0] as CacheFetchResult<List<dynamic>>?;
      final makeupResult = ttResults[1] as CacheFetchResult<List<dynamic>>?;
      final timetable = timetableResult?.data;
      final makeups = makeupResult?.data;
      setState(() {
        if (timetableResult != null && timetable != null) {
          _timetable = timetable;
          _timetableUnavailable = false;
          _timetableStale = timetableResult.isStale;
          _timetableWrittenAt = timetableResult.writtenAt;
        } else if (_timetable != null) {
          // Preserve the last valid schedule when a refresh fails.
          _refreshFailed = true;
        } else if (hadScheduleData) {
          // Preserve visible makeup-only schedule on refresh failure.
          _refreshFailed = true;
          _timetableUnavailable = true;
        } else {
          _timetableUnavailable = true;
        }
        if (makeupResult != null && makeups != null) {
          _makeups = makeups;
          _makeupUnavailable = false;
          _makeupsStale = makeupResult.isStale;
          _makeupsWrittenAt = makeupResult.writtenAt;
        } else {
          _makeupUnavailable = true;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        if (hadScheduleData || _timetable != null) {
          _refreshFailed = true;
        } else {
          _error = e.toString();
        }
        _loading = false;
      });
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

  Future<void> _retryRefresh() async {
    if (mounted && !_loading) {
      setState(() => _loading = true);
    }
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

  Widget _emptyStateBody(
    String selectedDay,
    bool isDark, {
    bool makeupUnavailable = false,
  }) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenH,
        40,
        AppSpacing.screenH,
        0,
      ),
      child: AnimatedListItem(
        index: 0,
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
                  color: AppColors.brandOrangeGlow.withValues(alpha: 0.12),
                ),
                child: Icon(
                  Icons.event_available_outlined,
                  size: 28,
                  color: AppColors.brandOrangeGlow,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                makeupUnavailable
                    ? 'No regular classes scheduled for $selectedDay'
                    : 'No classes scheduled for $selectedDay',
                style: AppTextStyles.body
                    .copyWith(color: AppColors.textTertiary),
                textAlign: TextAlign.center,
              ),
              if (makeupUnavailable) ...[
                const SizedBox(height: 8),
                Text(
                  'Makeup schedule is unavailable.',
                  style: AppTextStyles.caption
                      .copyWith(color: AppColors.textTertiary),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _unavailableStateBody() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.symmetric(vertical: 40),
      children: [
        ErrorRetryWidget(
          title: 'Timetable unavailable',
          message: 'Pull down to refresh and try again.',
          icon: Icons.cloud_off_rounded,
          onRetry: _retryRefresh,
        ),
      ],
    );
  }

  Widget _buildScheduleBody({
    required List<Map<String, String>> classes,
    required String selectedDay,
    required bool isDark,
    required bool fullUnavailable,
  }) {
    return Column(
      children: [
        if (!fullUnavailable) ...[
          if (_hasStaleSchedule)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenH,
                0,
                AppSpacing.screenH,
                AppSpacing.sm,
              ),
              child: ScheduleNotice(
                message: ScheduleNotice.staleScheduleMessage(
                  _staleScheduleWrittenAt,
                ),
                icon: Icons.cloud_off_rounded,
              ),
            ),
          if (_refreshFailed)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screenH,
                0,
                AppSpacing.screenH,
                AppSpacing.sm,
              ),
              child: ScheduleNotice(
                message: ScheduleNotice.refreshFailedMessage,
                icon: Icons.sync_problem_rounded,
              ),
            ),
          if (!_refreshFailed && _timetableUnavailable)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screenH,
                0,
                AppSpacing.screenH,
                AppSpacing.sm,
              ),
              child: ScheduleNotice(
                message: ScheduleNotice.timetableUnavailableMessage,
                icon: Icons.event_busy_rounded,
              ),
            ),
          if (!_refreshFailed &&
              _makeupUnavailable &&
              !_timetableUnavailable &&
              classes.isNotEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screenH,
                0,
                AppSpacing.screenH,
                AppSpacing.sm,
              ),
              child: ScheduleNotice(
                message: ScheduleNotice.makeupUnavailableMessage,
              ),
            ),
        ],
        Expanded(
          child: fullUnavailable
              ? _unavailableStateBody()
              : classes.isEmpty
                  ? _emptyStateBody(
                      selectedDay,
                      isDark,
                      makeupUnavailable: _makeupUnavailable,
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(AppSpacing.screenH),
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: AppSpacing.xl,
                        crossAxisSpacing: AppSpacing.xl,
                        mainAxisExtent: 96,
                      ),
                      itemCount: classes.length,
                      itemBuilder: (context, index) {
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final groupedData = _groupTimetable();
    final selectedDay = _weekDays[_selectedDayIndex];
    final classes = groupedData[selectedDay] ?? [];
    final fullUnavailable = classes.isEmpty && _timetableUnavailable;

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
                  onRetry: _retryRefresh,
                )
              : RefreshIndicator(
                  onRefresh: _onRefresh,
                  color: AppColors.primaryBlue,
                  backgroundColor: AppColors.bgWhite,
                  child: Column(
                  children: [
                _buildDaySelector(),
                Expanded(
                  child: _buildScheduleBody(
                    classes: classes,
                    selectedDay: selectedDay,
                    isDark: isDark,
                    fullUnavailable: fullUnavailable,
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
