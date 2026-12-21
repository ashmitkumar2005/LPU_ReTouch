import 'package:flutter/material.dart';

import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Hostel & leave — mobileapi `/api/HL/*` and `/api/Student/GetHostelAtt`
/// (Bearer NToken).
enum _UncertainResubmitAction { checkHistory, submitAnyway }

class HostelScreen extends StatefulWidget {
  const HostelScreen({super.key});

  @override
  State<HostelScreen> createState() => _HostelScreenState();
}

class _HostelScreenState extends State<HostelScreen> {
  final CampusService _service = CampusService();

  bool _loading = true;
  String? _error;
  LeaveBalanceInfo? _casual;
  LeaveBalanceInfo? _night;
  List<LeaveRecord> _records = const [];
  List<HostelAttendanceRow> _attendance = const [];
  List<Map<String, dynamic>> _leaveTypes = const [];

  String? _selectedLeaveType;
  dynamic _leaveTypeDates;
  dynamic _gateStatus;
  dynamic _studentInfo;
  bool _typeLoading = false;

  // Leave application form (SaveObj from 4848.…js):
  // {fromDate, leaveType, relativeNo, resonOfLeaving, toDate, visitPlace, address, OTP}
  final TextEditingController _addressCtrl = TextEditingController();
  final TextEditingController _mobileCtrl = TextEditingController();
  final TextEditingController _reasonCtrl = TextEditingController();
  final TextEditingController _otpCtrl = TextEditingController();
  DateTime? _fromDate;
  DateTime? _toDate;
  TimeOfDay? _fromTime;
  TimeOfDay? _toTime;
  List<Map<String, dynamic>> _reasonTypes = const [];
  String? _visitPlaceId;
  final SubmissionController _otpController = SubmissionController();
  final SubmissionController _leaveController = SubmissionController();
  final GlobalKey _tabsKey = GlobalKey();
  bool _historyChecking = false;

  static const String _leaveUncertainMessage =
      "We couldn't confirm your submission. Please check your leave history before submitting again.";
  static const String _leaveRejectionMessage =
      'The server rejected the leave application. Please check your entries and try again.';
  static const String _otpUncertainMessage =
      "We couldn't confirm the OTP request. Please check your messages before requesting another OTP.";
  static const String _otpRejectionMessage =
      'OTP request was rejected. Please check your details and try again.';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _otpController.dispose();
    _leaveController.dispose();
    _addressCtrl.dispose();
    _mobileCtrl.dispose();
    _reasonCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (e) {
          debugPrint('[HOSTEL] partial failure: $e');
          return null;
        }
      }

      final results = await Future.wait<dynamic>([
        safe(() => _service.fetchLeaveBalance(forceRefresh: forceRefresh)),
        safe(() => _service.fetchLeaveBalance(night: true, forceRefresh: forceRefresh)),
        safe(() => _service.fetchLeaveRecords(forceRefresh: forceRefresh)),
        safe(() => _service.fetchHostelAttendance(forceRefresh: forceRefresh)),
        safe(() => _service.fetchLeaveTypes(forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      final types = (results[4] as List<Map<String, dynamic>>?) ?? const <Map<String, dynamic>>[];
      setState(() {
        _casual = results[0] as LeaveBalanceInfo?;
        _night = results[1] as LeaveBalanceInfo?;
        _records = (results[2] as List<LeaveRecord>?) ?? const [];
        _attendance = (results[3] as List<HostelAttendanceRow>?) ?? const [];
        _leaveTypes = types;
        _loading = false;
        if (results.every((r) => r == null)) {
          _error = 'Could not load hostel / leave data.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static String _idOf(Map<String, dynamic> row) {
    for (final k in ['Id', 'ID', 'id', 'LeaveTypeId', 'LeaveTypeID', 'Value', 'leaveTypeId']) {
      final v = row[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  static String _labelOf(Map<String, dynamic> row) {
    for (final k in ['Name', 'LeaveType', 'leaveType', 'Description', 'description', 'Text']) {
      final v = row[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return _idOf(row);
  }

  Future<void> _selectLeaveType(String id) async {
    setState(() {
      _selectedLeaveType = id;
      _typeLoading = true;
      _leaveTypeDates = null;
      _gateStatus = null;
      _studentInfo = null;
    });
    Future<dynamic> safe(Future<dynamic> f) async {
      try {
        return await f;
      } catch (e) {
        return {'error': e.toString()};
      }
    }

    final results = await Future.wait<dynamic>([
      safe(_service.fetchLeaveTypeDates(id)),
      safe(_service.fetchLeaveGateStatus(id)),
      safe(_service.fetchLeaveStudentInfo()),
      safe(_service.fetchLeaveReasonTypes(id)),
    ]);
    if (!mounted) return;
    setState(() {
      _leaveTypeDates = results[0];
      _gateStatus = results[1];
      _studentInfo = results[2];
      final reasons = results[3];
      _reasonTypes = reasons is List
          ? reasons.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : const [];
      _visitPlaceId = null;
      _typeLoading = false;
    });
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _dateTimeStr(DateTime? d, TimeOfDay? t) {
    if (d == null) return '';
    final date = '${d.year}-${_two(d.month)}-${_two(d.day)}';
    final time = t == null ? '00:00' : '${_two(t.hour)}:${_two(t.minute)}';
    return '$date $time';
  }

  Future<void> _pickDateTime({required bool isFrom}) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: (isFrom ? _fromDate : _toDate) ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 120)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: (isFrom ? _fromTime : _toTime) ?? TimeOfDay.now(),
    );
    if (!mounted) return;
    setState(() {
      if (isFrom) {
        _fromDate = date;
        _fromTime = time ?? const TimeOfDay(hour: 0, minute: 0);
      } else {
        _toDate = date;
        _toTime = time ?? const TimeOfDay(hour: 0, minute: 0);
      }
    });
  }

  Future<void> _generateOtp() async {
    if (!mounted) return;
    // Handler-level guard acquired synchronously before the first request.
    if (!_otpController.beginSubmission()) return;
    setState(() {});
    try {
      final response = await _service.generateLeaveOTP();
      final outcome = classifySubmissionResponse(
        response,
        successMessage:
            'OTP generated. Please enter the OTP sent to your registered mobile/email.',
        rejectionFallback: _otpRejectionMessage,
        uncertainMessage: _otpUncertainMessage,
      );
      _otpController.complete(outcome);
      if (!mounted) return;
      setState(() {});
      _snack(outcome.message);
    } catch (e) {
      final outcome = classifySubmissionError(
        e,
        rejectionFallback: _otpRejectionMessage,
        uncertainMessage: _otpUncertainMessage,
        unauthorizedMessage:
            'Your session expired. Please sign in again before requesting an OTP.',
        preDispatchMessage:
            'Could not request an OTP. Please check your connection and try again.',
      );
      _otpController.complete(outcome);
      if (!mounted) return;
      setState(() {});
      _snack(outcome.message);
    } finally {
      if (_otpController.isBusy) {
        _otpController.complete(
          const SubmissionOutcome.uncertain(_otpUncertainMessage),
        );
        if (mounted) setState(() {});
      }
    }
  }

  Future<void> _submitLeave() async {
    if (!mounted) return;
    final previousOutcome = _leaveController.outcome;
    // Handler-level guard acquired synchronously before validation/dialogs.
    if (!_leaveController.beginValidation()) return;
    setState(() {});

    String? validationError;
    if (_selectedLeaveType == null) {
      validationError = 'Select a leave type in the Leave Info tab first.';
    } else if (_fromDate == null || _toDate == null) {
      validationError = 'Select from and to date/time.';
    } else if (_mobileCtrl.text.trim().isEmpty ||
        _addressCtrl.text.trim().isEmpty) {
      validationError = 'Enter relative mobile number and address.';
    } else if (_reasonCtrl.text.trim().isEmpty) {
      validationError = 'Enter reason of leaving.';
    }
    if (validationError != null) {
      _leaveController.cancelValidation();
      if (mounted) setState(() {});
      _snack(validationError);
      return;
    }

    // Stable snapshot of the validated values; user edits during the request
    // cannot alter the submitted payload.
    final body = <String, dynamic>{
      'fromDate': _dateTimeStr(_fromDate, _fromTime),
      'leaveType': _selectedLeaveType,
      'relativeNo': _mobileCtrl.text.trim(),
      'resonOfLeaving': _reasonCtrl.text.trim(),
      'toDate': _dateTimeStr(_toDate, _toTime),
      'visitPlace': _visitPlaceId ?? '',
      'address': _addressCtrl.text.trim(),
      'OTP': _otpCtrl.text.trim().isEmpty ? null : _otpCtrl.text.trim(),
    };

    if (previousOutcome?.isUncertain == true) {
      final decision = await _confirmUncertainResubmit();
      if (!mounted) {
        _leaveController.cancelValidation();
        return;
      }
      if (decision == _UncertainResubmitAction.checkHistory) {
        _leaveController.cancelValidation();
        setState(() {});
        await _checkLeaveHistory();
        return;
      }
      if (decision != _UncertainResubmitAction.submitAnyway) {
        _leaveController.cancelValidation();
        setState(() {});
        return;
      }
    }

    if (!mounted || !_leaveController.startSubmission()) {
      _leaveController.cancelValidation();
      if (mounted) setState(() {});
      return;
    }
    setState(() {});
    try {
      final response = await _service.insertLeaveApplication(body);
      final outcome = classifySubmissionResponse(
        response,
        successMessage: 'Leave application submitted successfully.',
        rejectionFallback: _leaveRejectionMessage,
        uncertainMessage: _leaveUncertainMessage,
      );
      _leaveController.complete(outcome);
      if (!mounted) return;
      _applyLeaveOutcome(outcome);
    } catch (e) {
      final outcome = classifySubmissionError(
        e,
        rejectionFallback: _leaveRejectionMessage,
        uncertainMessage: _leaveUncertainMessage,
        unauthorizedMessage:
            'Your session expired. Please sign in again before resubmitting.',
        preDispatchMessage:
            'Could not submit the leave application. Please check your connection and try again.',
      );
      _leaveController.complete(outcome);
      if (!mounted) return;
      _applyLeaveOutcome(outcome);
    } finally {
      if (_leaveController.isBusy) {
        _leaveController.complete(
          const SubmissionOutcome.uncertain(_leaveUncertainMessage),
        );
        if (mounted) setState(() {});
      }
    }
  }

  void _applyLeaveOutcome(SubmissionOutcome outcome) {
    if (!mounted) return;
    if (outcome.isSuccess) {
      setState(_clearLeaveForm);
      _snack(outcome.message);
      _refreshLeaveRecordsAfterSuccess();
      return;
    }
    // Rejection and uncertain outcomes always preserve the entered form.
    setState(() {});
    _snack(outcome.message);
  }

  void _clearLeaveForm() {
    _addressCtrl.clear();
    _mobileCtrl.clear();
    _reasonCtrl.clear();
    _otpCtrl.clear();
    _fromDate = null;
    _toDate = null;
    _fromTime = null;
    _toTime = null;
    _visitPlaceId = null;
  }

  Future<void> _refreshLeaveRecordsAfterSuccess() async {
    try {
      final records = await _service.fetchLeaveRecords(forceRefresh: true);
      if (!mounted) return;
      setState(() => _records = records);
    } catch (_) {
      // Submission success is already confirmed; history refresh is best effort.
    }
  }

  Future<void> _checkLeaveHistory() async {
    if (_historyChecking || !mounted) return;
    final tabContext = _tabsKey.currentContext;
    final tabs =
        tabContext == null ? null : DefaultTabController.maybeOf(tabContext);
    setState(() => _historyChecking = true);
    try {
      // Fresh read-only history retrieval; never submits an application.
      final records = await _service.fetchLeaveRecords(forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _records = records;
        _historyChecking = false;
      });
      tabs?.animateTo(1);
    } catch (_) {
      if (!mounted) return;
      setState(() => _historyChecking = false);
      _snack('Could not load leave history. Please try again.');
    }
  }

  Future<_UncertainResubmitAction?> _confirmUncertainResubmit() {
    return showDialog<_UncertainResubmitAction>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Previous submission unconfirmed'),
        content: const Text(
          'Your previous leave application could not be confirmed. Submitting '
          'again may create a duplicate application. Check your leave history '
          'first, or submit again deliberately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx)
                .pop(_UncertainResubmitAction.checkHistory),
            child: const Text('Check leave history'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(ctx).pop(_UncertainResubmitAction.submitAnyway),
            child: const Text('Submit anyway'),
          ),
        ],
      ),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // Replace any stale outcome message so repeated taps or a newer outcome
    // never stack duplicate SnackBars.
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  static String _reasonLabel(Map<String, dynamic> r) {
    for (final k in ['Name', 'name', 'Description', 'description', 'ReasonType', 'Text', 'Value']) {
      final v = r[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return _idOf(r);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: SubPageScaffold(
        key: _tabsKey,
        title: 'Hostel & Leave',
        child: Column(
          children: [
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelStyle: TextStyle(fontFamily: 'SF Pro Text', fontSize: 12, fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: 'Balance'),
                Tab(text: 'Records'),
                Tab(text: 'Leave Info'),
                Tab(text: 'Apply'),
                Tab(text: 'Hostel'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildBalanceTab(),
                  _buildRecordsTab(),
                  _buildLeaveInfoTab(),
                  _buildApplyTab(),
                  _buildHostelTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _balanceCard(String title, LeaveBalanceInfo? b, bool dark) {
    return RecordCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (b == null)
            Text('No balance data.', style: AppTextStyles.caption)
          else ...[
            Row(
              children: [
                Expanded(child: _stat('Total', b.total)),
                Expanded(child: _stat('Availed', b.availed)),
                Expanded(child: _stat('Balance', b.balance)),
              ],
            ),
            DynamicFields(data: b.raw, excludeKeys: const {'total', 'availed', 'balance'}),
          ],
        ],
      ),
    );
  }

  Widget _stat(String label, String value) => Column(
        children: [
          Text(value.isEmpty ? '—' : value,
              style: AppTextStyles.headline.copyWith(fontSize: 20, color: AppColors.primaryBlue)),
          const SizedBox(height: 2),
          Text(label, style: AppTextStyles.caption),
        ],
      );

  Widget _buildBalanceTab() {
    if (_loading || _error != null) {
      return RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No leave balance.',
        children: const [],
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView(
        padding: RecordListView.bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          _balanceCard('Leave Balance (Casual)', _casual, true),
          _balanceCard('Leave Balance (Night)', _night, true),
          if (_leaveTypes.isNotEmpty) ...[
            const RecordSectionTitle('Leave Types'),
            for (final t in _leaveTypes)
              RecordCard(child: DynamicFields(data: t)),
          ],
        ],
      ),
    );
  }

  Widget _buildRecordsTab() {
    if (_loading || _error != null) {
      return RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No leave records.',
        children: const [],
      );
    }
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No leave records.',
      children: [
        for (final r in _records)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(r.leaveType.isNotEmpty ? r.leaveType : 'Leave',
                          style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    if (r.status.isNotEmpty) InfoChip(r.status),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (r.name.isNotEmpty) InfoChip(r.name),
                    if (r.reasonType.isNotEmpty) InfoChip('Reason: ${r.reasonType}'),
                    if (r.dateOfLeaving.isNotEmpty)
                      InfoChip('From ${r.dateOfLeaving}', color: AppColors.primaryBlue),
                    if (r.dateOfReturn.isNotEmpty)
                      InfoChip('To ${r.dateOfReturn}', color: AppColors.primaryBlue),
                    if (r.checkIn.isNotEmpty) InfoChip('In ${r.checkIn}', color: AppColors.success),
                    if (r.checkOut.isNotEmpty) InfoChip('Out ${r.checkOut}', color: AppColors.warning),
                  ],
                ),
                DynamicFields(
                  data: r.raw,
                  excludeKeys: const {
                    'name', 'leaveType', 'status', 'checkIn', 'checkOut', 'dateOfLeaving',
                    'dateOfReturn', 'reasonType',
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildLeaveInfoTab() {
    if (_loading || _error != null) {
      return RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No leave types available.',
        children: const [],
      );
    }
    final children = <Widget>[
      if (_leaveTypes.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text('No leave types available.',
                style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
          ),
        )
      else
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final t in _leaveTypes)
              ChoiceChip(
                label: Text(_labelOf(t)),
                selected: _selectedLeaveType == _idOf(t),
                onSelected: (_) => _selectLeaveType(_idOf(t)),
              ),
          ],
        ),
      if (_typeLoading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      if (_selectedLeaveType != null && !_typeLoading) ...[
        const RecordSectionTitle('Leave Type Dates'),
        RecordCard(child: DynamicFields(data: _leaveTypeDates ?? {})),
        const RecordSectionTitle('Gate Status'),
        RecordCard(child: DynamicFields(data: _gateStatus ?? {})),
        const RecordSectionTitle('Student Info'),
        RecordCard(child: DynamicFields(data: _studentInfo ?? {})),
      ],
    ];

    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView(
        padding: RecordListView.bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: children,
      ),
    );
  }

  Widget _buildApplyTab() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final typeLabel = _selectedLeaveType == null
        ? 'None selected (choose in Leave Info tab)'
        : _leaveTypes
            .where((t) => _idOf(t) == _selectedLeaveType)
            .map(_labelOf)
            .firstWhere((e) => e.isNotEmpty, orElse: () => _selectedLeaveType!);

    Widget picker(String label, String value, VoidCallback onTap) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: InkWell(
          onTap: onTap,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppTextStyles.caption),
                    const SizedBox(height: 2),
                    Text(value.isEmpty ? 'Select' : value,
                        style: AppTextStyles.body.copyWith(fontSize: 14)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: RecordListView.bottomPad,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      children: [
        RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Apply for Leave', style: AppTextStyles.headline.copyWith(fontSize: 16)),
              const SizedBox(height: 6),
              Text('Leave type : $typeLabel', style: AppTextStyles.caption),
              if (_selectedLeaveType != null && _reasonTypes.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text('Visit Place / Reason Type', style: AppTextStyles.caption),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  initialValue: _reasonTypes.any((r) => _idOf(r) == _visitPlaceId) ? _visitPlaceId : null,
                  isExpanded: true,
                  decoration: const InputDecoration(isDense: true),
                  items: [
                    for (final r in _reasonTypes)
                      DropdownMenuItem(value: _idOf(r), child: Text(_reasonLabel(r), overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _visitPlaceId = v),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              picker(
                'From (date & time)',
                _fromDate == null ? '' : '${_dateTimeStr(_fromDate, _fromTime)}',
                () => _pickDateTime(isFrom: true),
              ),
              picker(
                'To (date & time)',
                _toDate == null ? '' : '${_dateTimeStr(_toDate, _toTime)}',
                () => _pickDateTime(isFrom: false),
              ),
              Text('Relative Mobile Number', style: AppTextStyles.caption),
              const SizedBox(height: 4),
              TextField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(hintText: 'Mobile number', isDense: true),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Address', style: AppTextStyles.caption),
              const SizedBox(height: 4),
              TextField(
                controller: _addressCtrl,
                maxLines: 2,
                decoration: const InputDecoration(hintText: 'Address', isDense: true),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Reason of Leaving', style: AppTextStyles.caption),
              const SizedBox(height: 4),
              TextField(
                controller: _reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(hintText: 'Reason', isDense: true),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _otpCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(hintText: 'OTP (optional)', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _otpController.isBusy ? null : _generateOtp,
                    child: _otpController.isBusy
                        ? const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                              SizedBox(width: 6),
                              Text('Generate OTP'),
                            ],
                          )
                        : const Text('Generate OTP'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: _leaveController.isBusy ? null : _submitLeave,
                  child: _leaveController.isBusy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('Submit Leave Application',
                          style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
                ),
              ),
              if (_leaveController.outcome != null) ...[
                const SizedBox(height: 8),
                Text(
                  _leaveController.outcome!.message,
                  style: AppTextStyles.caption.copyWith(
                    color: _leaveController.outcome!.isSuccess
                        ? AppColors.success
                        : _leaveController.outcome!.isUncertain
                            ? AppColors.warning
                            : AppColors.error,
                  ),
                ),
                if (_leaveController.outcome!.isUncertain) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _historyChecking ? null : _checkLeaveHistory,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: _historyChecking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Check leave history'),
                    ),
                  ),
                ],
              ],
              if (dark) const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHostelTab() {
    if (_loading || _error != null) {
      return RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No hostel attendance records.',
        children: const [],
      );
    }
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No hostel attendance records.',
      children: [
        for (final r in _attendance)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.studentName.isNotEmpty ? r.studentName : 'Attendance',
                        style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (r.attendanceCode.isNotEmpty) InfoChip(r.attendanceCode),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (r.roomNumber.isNotEmpty) InfoChip('Room : ${r.roomNumber}'),
                    if (r.roomNo.isNotEmpty) InfoChip('Room No : ${r.roomNo}'),
                    if (r.vid.isNotEmpty) InfoChip('VID : ${r.vid}'),
                    if (r.verificationId.isNotEmpty)
                      InfoChip('Verification : ${r.verificationId}', color: AppColors.primaryBlue),
                  ],
                ),
                DynamicFields(
                  data: r.raw,
                  excludeKeys: const {
                    'roomNumber', 'studentName', 'vid', 'attendanceCode', 'roomNo', 'verificationId',
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }
}
