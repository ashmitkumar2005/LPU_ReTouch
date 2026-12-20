import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/attendance_models.dart';
import '../services/attendance_service.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';

/// Attendance rectification request form + history.
///
/// Endpoints (verified in the official bundle + inventory):
///  - GET  /CheckLeaveAuthorityExists/{token}/{deviceId}/{userId}
///  - GET  /GetAttendanceRectificationReasons/{token}/{deviceId}/{userId}
///  - GET  /GetMyAttendanceRectificationRequest/{token}/{deviceId}/{userId}
///  - GET  /GetCurrentDateTime
///  - POST /SaveAttendanceRectification
///         body {AccessToken, deviceId, EmpCode, Type, RectificationDate,
///               ReasonId, Remarks, TimeIn, TimeOut}
class AttendanceRectificationScreen extends StatefulWidget {
  final AttendanceCourse? course;

  const AttendanceRectificationScreen({super.key, this.course});

  @override
  State<AttendanceRectificationScreen> createState() =>
      _AttendanceRectificationScreenState();
}

class _AttendanceRectificationScreenState
    extends State<AttendanceRectificationScreen> {
  final AttendanceService _service = AttendanceService();

  bool _loading = true;
  String? _error;
  bool _authorized = false;

  List<RectificationReason> _reasons = const [];
  List<RectificationRequest> _requests = const [];

  String _reasonId = '9';
  DateTime _date = DateTime.now();
  TimeOfDay? _inTime;
  TimeOfDay? _outTime;
  final TextEditingController _remarks = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final authorized = await _service.checkRectificationAuthority();

      List<RectificationReason> reasons = const [];
      if (authorized) {
        reasons = await _service.fetchRectificationReasons();
      }

      // Previous requests are supplementary — never fail the screen on them.
      List<RectificationRequest> requests = const [];
      try {
        requests = await _service.fetchRectificationRequests();
      } catch (_) {}

      // Anchor the default date to the server clock (same as the official app).
      DateTime date = DateTime.now();
      try {
        final server = await _service.fetchServerDateTime();
        final parsed = server == null ? null : DateTime.tryParse(server);
        if (parsed != null) date = parsed.toLocal();
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _authorized = authorized;
        _reasons = reasons;
        _requests = requests;
        _date = DateTime(date.year, date.month, date.day);
        if (reasons.isNotEmpty && !reasons.any((r) => r.id == _reasonId)) {
          _reasonId = reasons.first.id;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  String _dateStr(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

  String _timeStr(TimeOfDay? t) =>
      t == null ? '00:00:00' : '${_two(t.hour)}:${_two(t.minute)}:00';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    }
  }

  Future<void> _pickTime({required bool isIn}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: (isIn ? _inTime : _outTime) ?? TimeOfDay.now(),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isIn) {
          _inTime = picked;
        } else {
          _outTime = picked;
        }
      });
    }
  }

  Future<void> _submit() async {
    final d = _dateStr(_date);
    final isInPunch = _reasonId == '9';
    final isOutPunch = _reasonId == '10';

    if (isInPunch && _inTime == null) {
      _snack('Please select the In time.');
      return;
    }
    if (isOutPunch && _outTime == null) {
      _snack('Please select the Out time.');
      return;
    }

    String rectificationDate;
    String inTime;
    String outTime;
    if (isInPunch) {
      rectificationDate = '$d 00:00:00';
      inTime = '$d ${_timeStr(_inTime)}';
      outTime = '$d 00:00:00';
    } else if (isOutPunch) {
      rectificationDate = '$d 00:00:00';
      inTime = '$d 00:00:00';
      outTime = '$d ${_timeStr(_outTime)}';
    } else {
      rectificationDate = '$d 00:00:00';
      inTime = '$d ${_timeStr(_inTime)}';
      outTime = '$d ${_timeStr(_outTime)}';
    }

    setState(() => _submitting = true);
    try {
      final result = await _service.saveRectification(
        rectificationDate: rectificationDate,
        inTime: inTime,
        outTime: outTime,
        remarks: _remarks.text.trim(),
        reasonId: _reasonId,
      );
      if (!mounted) return;
      if (result >= 2) {
        _snack('Submitted successfully!');
        _remarks.clear();
        await _load();
      } else {
        _snack('Request could not be submitted (code $result).');
      }
    } catch (e) {
      _snack('Submit failed: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark
        ? NeumorphicLighting.appDark.surface
        : NeumorphicLighting.appLight.surface;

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
                    child: Text(
                      'Attendance Rectification',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.headline.copyWith(fontSize: 18),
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
          4,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: ShimmerLoading(width: double.infinity, height: 72, borderRadius: AppRadius.lg),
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

    final isInPunch = _reasonId == '9';
    final isOutPunch = _reasonId == '10';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.dockBuffer + AppSpacing.xl),
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          if (!_authorized)
            NeumorphicSurface(
              padding: const EdgeInsets.all(AppSpacing.lg),
              lighting: isDark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, color: AppColors.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Number of times Attendance rectification has exceeded. '
                      'Please contact the Human Resource Department.',
                      style: AppTextStyles.body.copyWith(fontSize: 14),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            NeumorphicSurface(
              padding: const EdgeInsets.all(AppSpacing.lg),
              lighting: isDark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('New Request', style: AppTextStyles.headline.copyWith(fontSize: 16)),
                  const SizedBox(height: AppSpacing.md),

                  // Reason
                  Text('Reason', style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _reasons.any((r) => r.id == _reasonId) ? _reasonId : null,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: isDark ? const Color(0xFF2C2C2E) : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    ),
                    items: [
                      for (final r in _reasons)
                        DropdownMenuItem(value: r.id, child: Text(r.description, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _reasonId = v);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Date
                  Text('Rectification Date', style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  _pickerRow(
                    icon: Icons.calendar_today_rounded,
                    label: _dateStr(_date),
                    onTap: _pickDate,
                  ),

                  if (!isOutPunch) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text('In Time', style: AppTextStyles.caption),
                    const SizedBox(height: 6),
                    _pickerRow(
                      icon: Icons.login_rounded,
                      label: _inTime == null ? 'Select in time' : _inTime!.format(context),
                      onTap: () => _pickTime(isIn: true),
                    ),
                  ],
                  if (!isInPunch) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text('Out Time', style: AppTextStyles.caption),
                    const SizedBox(height: 6),
                    _pickerRow(
                      icon: Icons.logout_rounded,
                      label: _outTime == null ? 'Select out time' : _outTime!.format(context),
                      onTap: () => _pickTime(isIn: false),
                    ),
                  ],

                  const SizedBox(height: AppSpacing.md),
                  Text('Remarks', style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _remarks,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Add remarks (optional)',
                      filled: true,
                      fillColor: isDark ? const Color(0xFF2C2C2E) : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brandOrangeGlow,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text('Submit',
                              style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.xl),
          Text('Previous Rectifications', style: AppTextStyles.title3.copyWith(fontSize: 18)),
          const SizedBox(height: AppSpacing.md),
          if (_requests.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('No Record Found', style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
              ),
            )
          else
            for (final r in _requests) ...[
              _RequestCard(request: r, isDark: isDark),
              const SizedBox(height: AppSpacing.md),
            ],
        ],
      ),
    );
  }

  Widget _pickerRow({required IconData icon, required String label, required VoidCallback onTap}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2C2C2E) : Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppColors.brandOrangeGlow),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: AppTextStyles.body.copyWith(fontSize: 14))),
            const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final RectificationRequest request;
  final bool isDark;
  const _RequestCard({required this.request, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      if (request.rectificationDate.isNotEmpty) ('Rectification Date', request.rectificationDate),
      if (request.inTime.isNotEmpty && request.inTime != '00:00:00') ('In Time', request.inTime),
      if (request.outTime.isNotEmpty && request.outTime != '00:00:00') ('Out Time', request.outTime),
      if (request.description.isNotEmpty) ('Reason', request.description),
      if (request.status.isNotEmpty) ('Status', request.status),
      if (request.empName.isNotEmpty || request.empCode.isNotEmpty)
        ('Employee', '${request.empName}${request.empCode.isNotEmpty ? ' (${request.empCode})' : ''}'),
    ];

    return NeumorphicSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      lighting: isDark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (request.rectificationId.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('#${request.rectificationId}', style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w700)),
                if (request.status.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(request.status,
                        style: AppTextStyles.caption.copyWith(color: AppColors.primaryBlue, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 120,
                    child: Text(row.$1, style: AppTextStyles.caption),
                  ),
                  Expanded(
                    child: Text(row.$2, style: AppTextStyles.caption.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
