import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import '../services/auth_service.dart';
import '../services/cache_fetch_result.dart';
import 'profile_screen.dart';
import '../services/quick_access_service.dart';
import '../main.dart';
import '../core/theme/design_tokens.dart';
import '../core/theme/app_text_styles.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/app_card.dart';
import '../widgets/animated_list_item.dart';
import '../widgets/timetable_class_card.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/schedule_notice.dart';
import '../utils/timetable_parser.dart';
import '../utils/menu_router.dart';
import '../widgets/error_retry_widget.dart';
import 'announcements_screen.dart';
import 'messages_screen.dart';
import '../widgets/liquid_search_overlay.dart';
import '../services/notification_service.dart';

const Map<String, IconData> _menuIcons = {
  'Announcements': Icons.campaign_outlined,
  'Attendance': Icons.how_to_reg_outlined,
  'Assignment (CA)': Icons.assignment_outlined,
  'Events': Icons.celebration_outlined,
  'Fee Statement': Icons.receipt_long_outlined,
  'Messages': Icons.message_outlined,
  'Result': Icons.emoji_events_outlined,
  'Seating Plan': Icons.event_seat_outlined,
  'Time table': Icons.calendar_month_outlined,
  'Teacher on Leave': Icons.directions_run_outlined,
  'View Marks': Icons.bar_chart_outlined,
  'Inventory': Icons.inventory_2_outlined,
  'Make Up Adjustment': Icons.autorenew_outlined,
  'Log RMS Request': Icons.add_task_outlined,
  'RMS Request Status': Icons.search_outlined,
  'Placement Drive': Icons.work_outline,
  'Visitor Gate Pass': Icons.confirmation_number_outlined,
  'Doctor Appointment': Icons.local_hospital_outlined,
  'Report Card': Icons.description_outlined,
  'Admit Card': Icons.badge_outlined,
  'Exam Attendance': Icons.fact_check_outlined,
  'Quick Quiz': Icons.quiz_outlined,
  'Fee Extension': Icons.event_repeat_rounded,
  'Fee Undertaking': Icons.edit_note_rounded,
  'Fee Receipt': Icons.receipt_outlined,
  'Library': Icons.local_library_outlined,
  'Hostel & Leave': Icons.hotel_outlined,
  'Transport': Icons.directions_bus_outlined,
  'No Dues': Icons.fact_check_outlined,
  'Certificates': Icons.workspace_premium_outlined,
  'Mess & Laundry': Icons.local_laundry_service_outlined,
  'RMS': Icons.build_circle_outlined,
  'Minor Polling': Icons.how_to_vote_outlined,
  'EduRev': Icons.school_outlined,
  'Gamification': Icons.emoji_events_outlined,
  'TenToThrive': Icons.self_improvement_outlined,
  'Feedback': Icons.rate_review_outlined,
  'Sample Papers': Icons.menu_book_outlined,
  'Continue Fee': Icons.payments_outlined,
  'BackToBasics': Icons.auto_stories_outlined,
  'Exam Tasks': Icons.assignment_turned_in_outlined,
  'Phone Directory': Icons.contact_phone_outlined,
  'Holidays': Icons.beach_access_outlined,
  'Appointments': Icons.event_available_outlined,
};

class DashboardScreen extends StatefulWidget {
  final AuthService? authService;
  final NotificationService? notificationService;

  const DashboardScreen({
    super.key,
    this.authService,
    this.notificationService,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final AuthService _authService;
  late final NotificationService _notificationService;
  final _quickAccessService = QuickAccessService();
  Map<String, dynamic>? _user;
  List<dynamic> _menus = [];
  List<dynamic>? _timetable;
  List<dynamic> _makeups = [];
  bool _loading = true;
  bool _makeupUnavailable = false;
  bool _refreshFailed = false;
  bool _timetableStale = false;
  bool _makeupsStale = false;
  DateTime? _timetableWrittenAt;
  DateTime? _makeupsWrittenAt;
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

  bool _hasVisibleTodayMakeups() {
    final now = DateTime.now();
    for (final item in _makeups) {
      if (item is! Map) continue;
      final date = parseMakeupDate(
          item['MakeupAdjustmentDate']?.toString().trim() ?? '');
      if (date != null &&
          isSameDay(date, now) &&
          makeupEntryForDay(item) != null) {
        return true;
      }
    }
    return false;
  }

  bool get _hasVisibleSchedule =>
      _timetable != null || _hasVisibleTodayMakeups();

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();
    _notificationService = widget.notificationService ?? NotificationService();
    _notificationService.init();
    // Defer heavy work until AFTER the route entry animation completes.
    // During the 300ms transition only the skeleton is shown — lightweight.
    // Once the screen settles, _load() fires and AnimatedListItem stagger begins.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _quickAccessService.init();
      Future.delayed(AppDurations.medium, () {
        if (mounted) _load();
      });
    });
  }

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
      // All four sources are independent — fetch concurrently instead of
      // serially (was 4 sequential round trips before first paint).
      Future<CacheFetchResult<List<dynamic>>?> safeMakeups() async {
        try {
          return await _authService.fetchMakeupAdjustmentsResult(
              forceRefresh: forceRefresh);
        } catch (e) {
          print('[DASHBOARD] Makeup fetch failed: $e');
          return null;
        }
      }

      final results = await Future.wait<dynamic>([
        _authService.getUser(),
        _authService.getMenus(),
        _authService.fetchTimetableResult(forceRefresh: forceRefresh),
        safeMakeups(),
      ]);
      if (!mounted || generation != _requestGeneration) return;
      final user = results[0] as Map<String, dynamic>?;
      final menus = (results[1] as List<dynamic>?) ?? const <dynamic>[];
      final timetableResult =
          results[2] as CacheFetchResult<List<dynamic>>?;
      final makeupResult = results[3] as CacheFetchResult<List<dynamic>>?;
      final timetable = timetableResult?.data;
      final makeups = makeupResult?.data;
      setState(() {
        _user = user;
        // UMS MenuList + app built-in entries (Phase B–E screens), deduped.
        _menus = MenuRouter.catalog(menus);
        if (timetableResult != null && timetable != null) {
          _timetable = timetable;
          _timetableStale = timetableResult.isStale;
          _timetableWrittenAt = timetableResult.writtenAt;
        } else if (timetable == null && hadScheduleData) {
          // Preserve the last valid schedule when a refresh fails.
          _refreshFailed = true;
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
        if (hadScheduleData) {
          _refreshFailed = true;
        } else {
          _error = e.toString();
        }
        _loading = false;
      });
    }
    // Background profile refresh
    final profileGeneration = generation;
    _authService.fetchProfile(forceRefresh: forceRefresh).then((_) async {
      final refreshed = await _authService.getUser();
      if (mounted && profileGeneration == _requestGeneration) {
        setState(() => _user = refreshed);
      }
    }).catchError((_) {});
  }

  Future<void> _onRefresh() async {
    HapticFeedback.mediumImpact();
    await _load(forceRefresh: true);
  }

  Future<void> _retry() async {
    if (mounted && !_loading) {
      setState(() => _loading = true);
    }
    await _load(forceRefresh: true);
  }

  // Filter based on user selection in QuickAccessService
  List<dynamic> _getFilteredItems(List<dynamic> menus, List<String> selected) =>
      MenuRouter.filterQuickAccess(menus, selected);

  @override
  Widget build(BuildContext context) {
    final name =
        (_user?['ExtractedName'] ?? 'Student').toString().split(' ')[0];
    final regNo = _user?['RegNo'] ?? '';

    return TabSwipeArea(
      index: 0,
      child: Scaffold(
      backgroundColor: const Color(0xFFF2F2F2),
      body: _loading
          ? const _DashboardSkeleton()
          : _error != null
              ? ErrorRetryWidget(
                  message: ErrorRetryWidget.friendlyMessage(_error!),
                  onRetry: _retry,
                )
              : RefreshIndicator(
              color: AppColors.primaryBlue,
              backgroundColor: AppColors.bgWhite,
              displacement: 60,
              strokeWidth: 2.5,
              onRefresh: _onRefresh,
              child: SafeArea(
                bottom: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenH,
                    vertical: AppSpacing.lg,
                  ),
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Top User Profile Header
                      AnimatedListItem(
                        index: 0,
                        child: Stack(
                          alignment: Alignment.centerRight,
                          children: [
                            Row(
                              children: [
                                GestureDetector(
                                  onTap: () {
                                    if (_user != null) {
                                      GlobalLayout.of(context)?.navigateTo(
                                          3, ProfileScreen(user: _user!), '/profile');
                                    }
                                  },
                                  behavior: HitTestBehavior.opaque,
                                  child: Semantics(
                                    button: true,
                                    label: 'Open profile',
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Hero(
                                          tag: 'user-avatar',
                                          child: Container(
                                            padding: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: LinearGradient(
                                                colors: [
                                                  AppColors.primaryBlue.withValues(alpha: 0.5),
                                                  AppColors.primaryBlue.withValues(alpha: 0.1),
                                                ],
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                              ),
                                            ),
                                            child: Container(
                                              width: 44,
                                              height: 44,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: AppColors.bgDashboard,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black.withOpacity(0.25),
                                                    blurRadius: 10,
                                                    offset: const Offset(10, 10),
                                                  ),
                                                  const BoxShadow(
                                                    color: Colors.white,
                                                    blurRadius: 10,
                                                    offset: Offset(-10, -10),
                                                  ),
                                                ],
                                              ),
                                              child: ClipOval(
                                                child: Center(
                                                  child: Text(
                                                    name.isNotEmpty ? name[0] : 'U',
                                                    style: AppTextStyles.headline.copyWith(
                                                      color: AppColors.primaryBlue,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.md),
                                      ],
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      if (_user != null) {
                                        GlobalLayout.of(context)?.navigateTo(
                                            3, ProfileScreen(user: _user!), '/profile');
                                      }
                                    },
                                    behavior: HitTestBehavior.opaque,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Semantics(
                                          header: true,
                                          child: Text(
                                            'HI, ${name.toUpperCase()}',
                                            style: AppTextStyles.headline.copyWith(
                                                color: AppColors.textPrimary),
                                          ),
                                        ),
                                        Text(
                                          regNo,
                                          style: AppTextStyles.footnote,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Spacing for the search button which is positioned as overlay
                                const SizedBox(width: 44 + AppSpacing.md),
                                // Messages Button with Notification Dot
                                ValueListenableBuilder<bool>(
                                  valueListenable: _notificationService.hasUnreadMessages,
                                  builder: (context, hasUnread, _) {
                                    return Stack(
                                      children: [
                                        _CircleButton(
                                          icon: Icons.chat_bubble_outline_rounded,
                                          label: 'Messages',
                                          onTap: () async {
                                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const MessagesScreen()));
                                            _notificationService.refresh();
                                          },
                                        ),
                                        if (hasUnread)
                                          Positioned(
                                            top: 8,
                                            right: 8,
                                            child: Container(
                                              width: 10,
                                              height: 10,
                                              decoration: BoxDecoration(
                                                color: Colors.redAccent,
                                                shape: BoxShape.circle,
                                                border: Border.all(color: AppColors.bgDashboard, width: 2),
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(width: AppSpacing.md),
                                // Announcements Button with Notification Dot
                                ValueListenableBuilder<bool>(
                                  valueListenable: _notificationService.hasUnreadAnnouncements,
                                  builder: (context, hasUnread, _) {
                                    return Stack(
                                      children: [
                                        _CircleButton(
                                          icon: Icons.campaign_outlined,
                                          label: 'Announcements',
                                          onTap: () async {
                                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const AnnouncementsScreen()));
                                            _notificationService.refresh();
                                          },
                                        ),
                                        if (hasUnread)
                                          Positioned(
                                            top: 8,
                                            right: 8,
                                            child: Container(
                                              width: 10,
                                              height: 10,
                                              decoration: BoxDecoration(
                                                color: Colors.redAccent,
                                                shape: BoxShape.circle,
                                                border: Border.all(color: AppColors.bgDashboard, width: 2),
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                            // Liquid Search Drop Button
                            Positioned(
                              right: 44 * 2 + AppSpacing.md * 2,
                              child: _LiquidSearchButton(
                                onOpen: (origin) {
                                  Navigator.push(
                                    context,
                                    PageRouteBuilder(
                                      opaque: false,
                                      pageBuilder: (context, _, __) => LiquidSearchOverlay(
                                        origin: origin,
                                        menus: _menus,
                                        onItemSelected: (item) {
                                          final title = (item['MenuText'] ?? '').toString();
                                          MenuRouter.open(context, title);
                                        },
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // 2. Main Title (Greeting + LPU TOUCH Logo)
                      AnimatedListItem(
                        index: 1,
                        child: Semantics(
                          header: true,
                          label: 'Welcome to LPU ReTouch',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Welcome To',
                                style: AppTextStyles.headline.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Row(
                                children: [
                                  Text('LPU', style: AppTextStyles.logoLpu.copyWith(fontSize: 22)),
                                  const SizedBox(width: 6),
                                  Text('TOUCH', style: AppTextStyles.logoTouch.copyWith(fontSize: 22)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // 3. Today's Timetable (2x4 Grid for up to 8 subjects)
                      AnimatedListItem(
                        index: 2,
                        child: _buildTimetable(),
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // 4. Quick Access Card
                      AnimatedListItem(
                        index: 3,
                        child: NeumorphicSurface(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          lighting: Theme.of(context).brightness == Brightness.dark
                              ? NeumorphicLighting.appDark
                              : NeumorphicLighting.appLight,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('Quick Access', style: AppTextStyles.title3),
                                  Icon(Icons.bolt_rounded,
                                      color: AppColors.primaryBlue.withValues(alpha: 0.6),
                                      size: 20),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              ValueListenableBuilder<List<String>>(
                                valueListenable: _quickAccessService.selectedItemsNotifier,
                                builder: (context, selected, _) {
                                  final items = _getFilteredItems(_menus, selected);
                                  return GridView.builder(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    padding: EdgeInsets.zero,
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 3,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 10,
                                      childAspectRatio: 1.15,
                                    ),
                                    itemCount: items.length,
                                    itemBuilder: (context, index) =>
                                        _MenuCard(
                                          item: items[index],
                                          onTap: () => MenuRouter.open(
                                            context,
                                            (items[index]['MenuText'] ?? '').toString(),
                                          ),
                                        ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.dockBuffer),
                    ],
                  ),
                ),
              ),
            ),
      ),
    );
  }

  // ─── Timetable Layout (Neumorphic Soft UI Grid) ─────────────────────────
  Widget _buildTimetable() {
    final now = DateTime.now();

    final List<Map<String, String>> todaysTimetable = [];

    final String todayName = kWeekdays[now.weekday - 1];

    if (_timetable != null && _timetable!.isNotEmpty) {
      // Prefers AttendanceDay (what the official app groups by), then
      // WeekDay/Day; drops the Day == 0 / AttendanceDay == "NA" placeholder row.
      final List<dynamic> todayClasses = _timetable!
          .where((t) =>
              resolveWeekdayName(t)?.toLowerCase() == todayName.toLowerCase())
          .toList();

      for (var t in todayClasses) {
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

        todaysTimetable.add({
          'code': code.toUpperCase(),
          'type': type,
          'group': group,
          'room': room.isNotEmpty ? room : 'Room',
          'time': time,
        });
      }
    }

    // Date-specific make-up / adjustment classes for today.
    // No weekday field exists on these rows; they are matched by date.
    for (final item in _makeups) {
      if (item is! Map) continue;
      final date =
          parseMakeupDate(item['MakeupAdjustmentDate']?.toString() ?? '');
      if (date == null || !isSameDay(date, now)) continue;
      final entry = makeupEntryForDay(item);
      if (entry != null) todaysTimetable.add(entry);
    }

    // No classes today → show ONE clear message instead of padding the grid
    // with empty "No class" placeholder slots.
    //
    // Note: there is deliberately NO weekend special-case here. LPU schedules
    // Saturday and even Sunday sessions, so a weekend date is not proof of a
    // free day. This copy is shown only when the day has literally zero classes.
    final bool timetableUnavailable = _timetable == null;
    final IconData emptyIcon;
    final String emptyTitle;
    final String emptySubtitle;
    if (timetableUnavailable) {
      emptyIcon = Icons.cloud_off_rounded;
      emptyTitle = 'Timetable unavailable';
      emptySubtitle = 'Pull down to refresh and try again.';
    } else if (_makeupUnavailable) {
      // Regular timetable succeeded with no classes for today, but make-up
      // data failed: do not claim the whole day is clear.
      emptyIcon = Icons.event_available_rounded;
      emptyTitle = 'No regular classes found';
      emptySubtitle = 'Makeup schedule is unavailable.';
    } else {
      emptyIcon = Icons.event_available_rounded;
      emptyTitle = 'No classes today';
      emptySubtitle = 'Your schedule is clear for today.';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Today\'s Timetable', style: AppTextStyles.title3),
                Icon(Icons.calendar_today_rounded, color: AppColors.textPrimary.withValues(alpha: 0.6), size: 18),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_hasVisibleSchedule && _hasStaleSchedule) ...[
            ScheduleNotice(
              message: ScheduleNotice.staleScheduleMessage(
                _staleScheduleWrittenAt,
              ),
              icon: Icons.cloud_off_rounded,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (_refreshFailed) ...[
            const ScheduleNotice(
              message: ScheduleNotice.refreshFailedMessage,
              icon: Icons.sync_problem_rounded,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (!_refreshFailed &&
              timetableUnavailable &&
              todaysTimetable.isNotEmpty) ...[
            const ScheduleNotice(
              message: ScheduleNotice.timetableUnavailableMessage,
              icon: Icons.event_busy_rounded,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (!_refreshFailed &&
              _makeupUnavailable &&
              !timetableUnavailable &&
              todaysTimetable.isNotEmpty) ...[
            const ScheduleNotice(
              message: ScheduleNotice.makeupUnavailableMessage,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (todaysTimetable.isEmpty)
            _EmptyTimetableCard(
              icon: emptyIcon,
              title: emptyTitle,
              subtitle: emptySubtitle,
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: AppSpacing.xl, // Increase spacing for Neumorphic shadows
                crossAxisSpacing: AppSpacing.xl,
                mainAxisExtent: 96,
              ),
              itemCount: todaysTimetable.length,
              itemBuilder: (context, i) {
                final t = todaysTimetable[i];
                final isMakeup = t['status'] == 'makeup';
                return TimetableClassCard(
                  code: t['code'] ?? '',
                  room: t['room'] ?? 'Room',
                  time: (t['time'] ?? '').isEmpty ? '—' : t['time']!,
                  isMakeup: isMakeup,
                  makeupDate: isMakeup ? t['date'] : null,
                );
              },
            ),
        ],
      ),
    );
  }
}

// ─── Empty Timetable Card ─────────────────────────────────────────────────────
//  Shown instead of a grid of empty slots when the day has no classes.
class _EmptyTimetableCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyTimetableCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxl,
        vertical: AppSpacing.xxl,
      ),
      decoration: BoxDecoration(
        color: AppColors.bgDashboard,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 12,
            offset: const Offset(14, 14),
          ),
          const BoxShadow(
            color: Colors.white,
            blurRadius: 12,
            offset: Offset(-14, -14),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.brandOrangeGlow.withValues(alpha: 0.12),
            ),
            child: Icon(icon, size: 28, color: AppColors.brandOrangeGlow),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.headline.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(
              color: const Color(0xFF878D96),
              fontWeight: FontWeight.w600,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Menu Card ────────────────────────────────────────────────────────────────
class _MenuCard extends StatefulWidget {
  final dynamic item;
  final VoidCallback? onTap;
  const _MenuCard({required this.item, this.onTap});

  @override
  State<_MenuCard> createState() => _MenuCardState();
}

class _MenuCardState extends State<_MenuCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final title = widget.item['MenuText'] as String;
    final icon = _menuIcons[title] ?? Icons.grid_view_rounded;

    return Semantics(
      button: true,
      label: title,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          final cb = widget.onTap;
          if (cb != null) {
            cb();
          } else {
            MenuRouter.open(context, title);
          }
        },
        child: AnimatedScale(
          scale: _pressed ? 0.92 : 1.0,
          duration: AppDurations.fast,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child: NeumorphicSurface(
                  lighting: Theme.of(context).brightness == Brightness.dark
                      ? NeumorphicLighting.appDark
                      : NeumorphicLighting.appLight,
                  child: Center(
                    child: Icon(
                      icon,
                      color: AppColors.textPrimary.withValues(alpha: 0.85),
                      size: 22,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title.contains(' ') ? title.split(' ').first : title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.footnote.copyWith(
                  color: AppColors.textPrimary.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Skeleton Loading ─────────────────────────────────────────────────────────
class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenH,
              vertical: AppSpacing.lg,
            ),
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Header Skeleton
                Row(
                  children: [
                    ShimmerLoading.circle(size: 50), // Avatar
                    const SizedBox(width: AppSpacing.md),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerLoading(width: 80, height: 18, borderRadius: 4),
                        SizedBox(height: 6),
                        ShimmerLoading(width: 120, height: 12, borderRadius: 4),
                      ],
                    ),
                    const Spacer(),
                    ShimmerLoading.circle(size: 44), // Messages
                    const SizedBox(width: AppSpacing.md),
                    ShimmerLoading.circle(size: 44), // Announcements
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),

                // 2. Greeting
                ShimmerLoading(width: 100, height: 16, borderRadius: 4),
                const SizedBox(height: 8),
                ShimmerLoading(width: 180, height: 24, borderRadius: 4),
                const SizedBox(height: AppSpacing.lg),

                // 3. Timetable Title
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ShimmerLoading(width: 150, height: 20, borderRadius: 4),
                    ShimmerLoading.circle(size: 20),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                // 3. Timetable Grid (2x4)
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: AppSpacing.xl,
                    crossAxisSpacing: AppSpacing.xl,
                    mainAxisExtent: 85,
                  ),
                  itemCount: 8,
                  itemBuilder: (_, __) => const ShimmerLoading(
                      width: double.infinity, height: 85, borderRadius: AppRadius.lg),
                ),
                const SizedBox(height: AppSpacing.xl),

                // 4. Quick Access Card
                const ShimmerLoading(
                  width: double.infinity,
                  height: 180,
                  borderRadius: AppRadius.lg,
                ),
                const SizedBox(height: AppSpacing.dockBuffer),
              ],
            ),
          ),
        ),
        // 5. Floating Dock Skeleton
        Positioned(
          bottom: 24,
          left: 24,
          right: 24,
          child: Center(
            child: ShimmerLoading(
              width: MediaQuery.of(context).size.width * 0.7,
              height: 64,
              borderRadius: 32,
            ),
          ),
        ),
      ],
    );
  }
}



class _CircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String label;

  const _CircleButton({
    required this.icon,
    required this.onTap,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.bgDashboard,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.25),
                blurRadius: 10,
                offset: const Offset(10, 10),
              ),
              const BoxShadow(
                color: Colors.white,
                blurRadius: 10,
                offset: Offset(-10, -10),
              ),
            ],
          ),
          child: Icon(
            icon,
            color: AppColors.textPrimary.withValues(alpha: 0.7),
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _LiquidSearchButton extends StatelessWidget {
  final Function(Offset) onOpen;

  const _LiquidSearchButton({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        final renderContent = context.findRenderObject() as RenderBox;
        final position = renderContent.localToGlobal(Offset.zero);
        final center = position + Offset(renderContent.size.width / 2, renderContent.size.height / 2);
        onOpen(center);
      },
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.bgDashboard,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.25),
              blurRadius: 10,
              offset: const Offset(10, 10),
            ),
            const BoxShadow(
              color: Colors.white,
              blurRadius: 10,
              offset: Offset(-10, -10),
            ),
          ],
        ),
        child: const Icon(
          Icons.search_rounded,
          color: AppColors.textPrimary,
          size: 24,
        ),
      ),
    );
  }
}
