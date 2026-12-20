import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../models/model_utils.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Hostel & leave — mobileapi `/api/HL/*` and `/api/Student/GetHostelAtt`
/// (Bearer NToken).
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
  bool _submitting = false;
  String? _applyResult;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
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
    try {
      final r = await _service.generateLeaveOTP();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('OTP generated: ${asString(asMap(r)?['ReturnValue'], asString(asMap(r)?['message'], 'sent'))}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('OTP failed: $e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _submitLeave() async {
    if (_selectedLeaveType == null) {
      _snack('Select a leave type in the Leave Info tab first.');
      return;
    }
    if (_fromDate == null || _toDate == null) {
      _snack('Select from and to date/time.');
      return;
    }
    if (_mobileCtrl.text.trim().isEmpty || _addressCtrl.text.trim().isEmpty) {
      _snack('Enter relative mobile number and address.');
      return;
    }
    if (_reasonCtrl.text.trim().isEmpty) {
      _snack('Enter reason of leaving.');
      return;
    }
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
    setState(() { _submitting = true; _applyResult = null; });
    try {
      final resp = await _service.insertLeaveApplication(body);
      final map = asMap(resp);
      String msg = asString(map?['status'], asString(map?['message']));
      if (msg.isEmpty && map != null && map['item1'] is List && (map['item1'] as List).isNotEmpty) {
        final first = (map['item1'] as List).first;
        msg = first is Map ? asString(first['status'], first.toString()) : first.toString();
      }
      if (msg.isEmpty) msg = resp?.toString() ?? 'Submitted';
      if (!mounted) return;
      setState(() => _applyResult = msg);
      _snack(msg);
    } catch (e) {
      if (!mounted) return;
      setState(() => _applyResult = 'Failed: $e');
      _snack('Submit failed: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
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
                  TextButton(onPressed: _generateOtp, child: const Text('Generate OTP')),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submitLeave,
                  child: _submitting
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('Submit Leave Application',
                          style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
                ),
              ),
              if (_applyResult != null) ...[
                const SizedBox(height: 8),
                Text(_applyResult!, style: AppTextStyles.caption.copyWith(color: AppColors.textPrimary)),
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
