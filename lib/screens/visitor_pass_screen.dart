import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../models/model_utils.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Visitor gate pass —
///  - `GET /GetVisitorPassListing/{userId}/{token}/{deviceId}`
///  - `GET /GetVisitorPassCategory/{token}/{deviceId}/{userId}/{loginType}`
///  - `GET /GetVisitorPassSubCategory/{token}/{deviceId}/{userId}/{categoryId}`
///  - `POST /UpdateVisitorPass` `{AccessToken, deviceId, LoginName, VisitorID, Action:"C"}`
class VisitorPassScreen extends StatefulWidget {
  const VisitorPassScreen({super.key});

  @override
  State<VisitorPassScreen> createState() => _VisitorPassScreenState();
}

class _VisitorPassScreenState extends State<VisitorPassScreen> {
  final CampusService _service = CampusService();

  bool _loading = true;
  String? _error;
  List<VisitorPassRow> _passes = const [];
  List<Map<String, dynamic>> _categories = const [];
  String? _selectedCategoryId;
  List<Map<String, dynamic>> _subCategories = const [];
  bool _subLoading = false;
  String _loginType = 'S';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (e) {
          debugPrint('[VISITOR] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchVisitorPasses(forceRefresh: forceRefresh)),
        safe(() => _service.fetchVisitorCategories(loginType: _loginType)),
      ]);
      if (!mounted) return;
      setState(() {
        _passes = (r[0] as List<VisitorPassRow>?) ?? const [];
        _categories = (r[1] as List<Map<String, dynamic>>?) ?? const [];
        _loading = false;
        if (r[0] == null && r[1] == null) _error = 'Could not load visitor pass data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static String? _idOf(Map<String, dynamic> m) {
    for (final k in ['Id', 'ID', 'id', 'CategoryId', 'CategoryID', 'SubCategoryId']) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  Future<void> _selectCategory(Map<String, dynamic> cat) async {
    final id = _idOf(cat);
    if (id == null) return;
    if (_selectedCategoryId == id) {
      setState(() { _selectedCategoryId = null; _subCategories = const []; });
      return;
    }
    setState(() { _selectedCategoryId = id; _subLoading = true; _subCategories = const []; });
    try {
      final subs = await _service.fetchVisitorSubCategories(id);
      if (!mounted) return;
      setState(() { _subCategories = subs; _subLoading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _subLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sub-categories failed: $e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _cancel(VisitorPassRow p) async {
    String? id;
    for (final k in ['VisitorID', 'VisitorId', 'GatePassId', 'GatePassID', 'Id', 'ID', 'GatePassNo']) {
      final v = p.raw[k]?.toString().trim();
      if (v != null && v.isNotEmpty) {
        id = v;
        break;
      }
    }
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel gate pass?'),
        content: Text('Gate pass ${p.gatePassNo} will be cancelled.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final resp = await _service.cancelVisitorPass(id);
      final map = asMap(resp);
      final res = asMap(map?['UpdateVisitorPassResult']);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res?['ReturnValue']?.toString() ?? 'Updated'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _load(forceRefresh: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cancel failed: $e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _openNewPass() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NewGatePassSheet(categories: _categories),
    );
    if (created == true) {
      await _load(forceRefresh: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _openNewPass,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('New Gate Pass'),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      const RecordSectionTitle('My Gate Passes'),
      if (_passes.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: Text('No gate pass requests.',
                style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
          ),
        )
      else
        for (final p in _passes)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${p.categoryName.isNotEmpty ? p.categoryName : 'Visitor'} · ${p.gatePassNo}',
                        style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (p.isCancelled.isNotEmpty) InfoChip('Cancelled: ${p.isCancelled}', color: AppColors.error),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (p.name.isNotEmpty) InfoChip('Name : ${p.name}'),
                    if (p.numberOfPersons.isNotEmpty) InfoChip('Persons : ${p.numberOfPersons}'),
                    if (p.scheduledDate.isNotEmpty)
                      InfoChip('Date : ${p.scheduledDate}', color: AppColors.primaryBlue),
                    if (p.scheduledTime.isNotEmpty) InfoChip('Time : ${p.scheduledTime}'),
                    if (p.purposeOfVisit.isNotEmpty) InfoChip('Purpose : ${p.purposeOfVisit}'),
                    if (p.phone.isNotEmpty) InfoChip('Phone : ${p.phone}'),
                    if (p.vehicleType.isNotEmpty) InfoChip('Vehicle : ${p.vehicleType}'),
                    if (p.vehicleNo.isNotEmpty) InfoChip('Vehicle No : ${p.vehicleNo}'),
                    if (p.address.isNotEmpty) InfoChip('Address : ${p.address}'),
                    if (p.earlierVisit.isNotEmpty) InfoChip('Earlier Visit : ${p.earlierVisit}'),
                    if (p.dateTimeOut.isNotEmpty) InfoChip('Out : ${p.dateTimeOut}', color: AppColors.warning),
                  ],
                ),
                DynamicFields(
                  data: p.raw,
                  excludeKeys: const {
                    'GatePassNo', 'ScheduledDate', 'Name', 'NumberOfPersons', 'Address', 'Phone',
                    'EarlierVisit', 'VehicleType', 'VehicleNo', 'PurposeOfVisit', 'ScheduledTime',
                    'DatetimeOut', 'IsCancelled', 'CategoryName', 'Hostel', 'room',
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _cancel(p),
                    child: const Text('Cancel pass'),
                  ),
                ),
              ],
            ),
          ),
      const RecordSectionTitle('Categories'),
      if (_categories.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('No categories.', style: AppTextStyles.caption),
        )
      else
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final c in _categories)
              ChoiceChip(
                label: Text((c['CategoryName'] ?? c['Name'] ?? 'Category').toString()),
                selected: _idOf(c) != null && _idOf(c) == _selectedCategoryId,
                onSelected: (_) => _selectCategory(c),
              ),
          ],
        ),
      if (_subLoading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      if (_selectedCategoryId != null && !_subLoading) ...[
        const SizedBox(height: AppSpacing.md),
        if (_subCategories.isEmpty)
          Text('No sub-categories.', style: AppTextStyles.caption)
        else
          for (final s in _subCategories) RecordCard(child: DynamicFields(data: s)),
      ],
    ];

    return SubPageScaffold(
      title: 'Visitor Gate Pass',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No visitor pass data.',
        children: children,
      ),
    );
  }
}


/// Create visitor gate pass — body mirrors the official `gatepassdata` object
/// (`3437.…js`): {AccessToken, deviceId, LoginID, ScheduledDate, VisitorName,
/// VisitorAddress, VisitorPhone, VehicleType, VehicleNo, PurposeVisit,
/// ScheduledTime, ToWhomVisit, EarlierVisit, VehicleModel, NumberOfPersons,
/// SubCategoryId, MiscCategoryDetail, MiscSubCategoryDetail, VisitorEmail,
/// UserType, ValidUpTo, IsGuestRoom, GuestRoomDetail}.
class _NewGatePassSheet extends StatefulWidget {
  final List<Map<String, dynamic>> categories;
  const _NewGatePassSheet({required this.categories});

  @override
  State<_NewGatePassSheet> createState() => _NewGatePassSheetState();
}

class _NewGatePassSheetState extends State<_NewGatePassSheet> {
  final CampusService _service = CampusService();
  final ApiClient _api = ApiClient();

  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _vehicleNo = TextEditingController();
  final _vehicleModel = TextEditingController();
  final _purpose = TextEditingController();
  final _toWhom = TextEditingController();
  final _earlierVisit = TextEditingController();
  final _persons = TextEditingController();
  final _miscCat = TextEditingController();
  final _miscSub = TextEditingController();
  final _guestRoom = TextEditingController();

  String? _categoryId;
  String? _subCategoryId;
  String? _vehicleType;
  DateTime _scheduledDate = DateTime.now();
  TimeOfDay _scheduledTime = TimeOfDay.now();
  DateTime _validUpTo = DateTime.now();
  bool _isGuestRoom = false;
  bool _submitting = false;
  String? _error;
  List<Map<String, dynamic>> _subs = const [];
  bool _subsLoading = false;

  static const _vehicleTypes = ['2 Wheelers', '4 Wheelers', 'No Vehicle'];

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _idOf(Map<String, dynamic> m) {
    for (final k in ['Id', 'ID', 'id', 'CategoryId', 'SubCategoryId', 'Value']) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  @override
  void dispose() {
    for (final c in [_name, _address, _phone, _email, _vehicleNo, _vehicleModel, _purpose, _toWhom, _earlierVisit, _persons, _miscCat, _miscSub, _guestRoom]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _selectCategory(String? id) async {
    if (id == null) return;
    setState(() { _categoryId = id; _subCategoryId = null; _subs = const []; _subsLoading = true; });
    try {
      final subs = await _service.fetchVisitorSubCategories(id);
      if (!mounted) return;
      setState(() { _subs = subs; _subsLoading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _subsLoading = false);
    }
  }

  Future<void> _pickDate({required bool validUpTo}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: validUpTo ? _validUpTo : _scheduledDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 60)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (validUpTo) {
        _validUpTo = picked;
      } else {
        _scheduledDate = picked;
      }
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _scheduledTime);
    if (picked != null && mounted) setState(() => _scheduledTime = picked);
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      setState(() => _error = 'Visitor name and phone are required.');
      return;
    }
    if (_subCategoryId == null || _subCategoryId!.isEmpty) {
      setState(() => _error = 'Select category and sub-category.');
      return;
    }
    if (_purpose.text.trim().isEmpty) {
      setState(() => _error = 'Purpose of visit is required.');
      return;
    }
    setState(() { _submitting = true; _error = null; });
    try {
      final token = await AuthService().fetchBearerToken() ?? '';
      final deviceId = await _api.deviceId;
      final userId = await _api.userId;
      final time = '${_scheduledTime.hour.toString().padLeft(2, '0')}:${_scheduledTime.minute.toString().padLeft(2, '0')}';
      final body = <String, dynamic>{
        'AccessToken': token,
        'deviceId': deviceId,
        'LoginID': userId,
        'ScheduledDate': _date(_scheduledDate),
        'VisitorName': _name.text.trim(),
        'VisitorAddress': _address.text.trim(),
        'VisitorPhone': _phone.text.trim(),
        'VehicleType': _vehicleType ?? '',
        'VehicleNo': _vehicleNo.text.trim(),
        'PurposeVisit': _purpose.text.trim(),
        'ScheduledTime': time,
        'ToWhomVisit': _toWhom.text.trim(),
        'EarlierVisit': _earlierVisit.text.trim(),
        'VehicleModel': _vehicleModel.text.trim(),
        'NumberOfPersons': _persons.text.trim(),
        'SubCategoryId': _subCategoryId,
        'MiscCategoryDetail': _miscCat.text.trim(),
        'MiscSubCategoryDetail': _miscSub.text.trim(),
        'VisitorEmail': _email.text.trim(),
        'UserType': 'S',
        'ValidUpTo': _date(_validUpTo),
        'IsGuestRoom': _isGuestRoom ? 'Yes' : 'No',
        'GuestRoomDetail': _guestRoom.text.trim(),
      };
      final resp = await _service.saveVisitorPass(body);
      if (!mounted) return;
      final map = asMap(resp);
      final msg = asString(map?['message'], asString(map?['Message'], 'Submitted'));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() { _submitting = false; _error = 'Submit failed: $e'; });
    }
  }

  Widget _field(TextEditingController c, String hint, {int maxLines = 1, TextInputType? kb}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        maxLines: maxLines,
        keyboardType: kb,
        decoration: InputDecoration(hintText: hint, isDense: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: ListView(
          children: [
            Text('New Visitor Gate Pass', style: AppTextStyles.headline.copyWith(fontSize: 17)),
            const SizedBox(height: 12),
            Text('Category', style: AppTextStyles.caption),
            DropdownButtonFormField<String>(
              initialValue: _categoryId,
              isExpanded: true,
              decoration: const InputDecoration(isDense: true),
              items: [
                for (final c in widget.categories)
                  DropdownMenuItem(
                    value: _idOf(c),
                    child: Text((c['CategoryName'] ?? c['Name'] ?? 'Category').toString(), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _selectCategory,
            ),
            const SizedBox(height: 10),
            Text('Sub Category', style: AppTextStyles.caption),
            if (_subsLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_subs.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Select a category to load sub-categories.',
                    style: AppTextStyles.caption),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _subCategoryId,
                isExpanded: true,
                decoration: const InputDecoration(isDense: true),
                items: [
                  for (final sc in _subs)
                    DropdownMenuItem(
                      value: _idOf(sc),
                      child: Text((sc['SubCategoryName'] ?? sc['Name'] ?? sc['SubCategory'] ?? 'Sub category').toString(), overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _subCategoryId = v),
              ),
            const SizedBox(height: 12),
            _field(_name, 'Visitor Name'),
            _field(_address, 'Visitor Address', maxLines: 2),
            _field(_phone, 'Visitor Phone', kb: TextInputType.phone),
            _field(_email, 'Visitor Email', kb: TextInputType.emailAddress),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _vehicleType,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true),
                    hint: const Text('Vehicle Type'),
                    items: [
                      for (final v in _vehicleTypes) DropdownMenuItem(value: v, child: Text(v)),
                    ],
                    onChanged: (v) => setState(() => _vehicleType = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _field(_vehicleNo, 'Vehicle No'),
            _field(_vehicleModel, 'Vehicle Model'),
            _field(_purpose, 'Purpose of Visit', maxLines: 2),
            _field(_toWhom, 'To Whom Visit'),
            _field(_persons, 'Number of Persons', kb: TextInputType.number),
            _field(_earlierVisit, 'Earlier Visit'),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(validUpTo: false),
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text('Date: ${_date(_scheduledDate)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickTime,
                    icon: const Icon(Icons.schedule_rounded, size: 16),
                    label: Text('Time: ${_scheduledTime.format(context)}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _pickDate(validUpTo: true),
              icon: const Icon(Icons.event_available_rounded, size: 16),
              label: Text('Valid Up To: ${_date(_validUpTo)}'),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Is Guest Room', style: AppTextStyles.body.copyWith(fontSize: 14)),
              value: _isGuestRoom,
              onChanged: (v) => setState(() => _isGuestRoom = v),
            ),
            if (_isGuestRoom) _field(_guestRoom, 'Guest Room Detail'),
            _field(_miscCat, 'Misc Category Detail'),
            _field(_miscSub, 'Misc Sub Category Detail'),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: AppTextStyles.caption.copyWith(color: AppColors.error)),
              ),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text('Submit Request', style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
