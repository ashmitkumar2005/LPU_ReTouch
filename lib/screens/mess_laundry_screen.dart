import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../models/model_utils.dart';
import '../services/api_client.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Mess & Laundry — mobileapi (Bearer NToken):
///  - `GET /api/Mess/GetMeals`  → `{item1: [...]}` / list
///  - `GET /api/Mess/Log`       → mess entry history
///  - `GET /api/Vendor/GetLaundryItem` → laundry item options
///  - `GET /api/Vendor/StudentLaundryList` → `{name, hostel, totalItems,
///    laundryDate, tokenNo, status}` (`7320.…js`)
class MessLaundryScreen extends StatefulWidget {
  const MessLaundryScreen({super.key});

  @override
  State<MessLaundryScreen> createState() => _MessLaundryScreenState();
}

class _MessLaundryScreenState extends State<MessLaundryScreen> {
  final CampusService _service = CampusService();

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _meals = const [];
  List<Map<String, dynamic>> _messLog = const [];
  List<Map<String, dynamic>> _laundryItems = const [];
  List<LaundryRecord> _laundryRecords = const [];

  // Mess scan form (SendingObject: {MealName, MessName, DeviceId})
  static const _mealOptions = ['BreakFast', 'Lunch', 'Dinner', 'Tea'];
  String _mealName = 'Lunch';
  final TextEditingController _messNameCtrl = TextEditingController();
  bool _messSubmitting = false;
  String? _messResult;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _messNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitMessScan() async {
    final messName = _messNameCtrl.text.trim();
    if (messName.isEmpty) {
      _snack('Enter the mess name / QR value.');
      return;
    }
    setState(() { _messSubmitting = true; _messResult = null; });
    try {
      final deviceId = await ApiClient().deviceId;
      final resp = await _service.submitMessScan(
        mealName: _mealName,
        messName: messName,
        deviceId: deviceId,
      );
      final rows = CampusService.rowsOf(resp);
      final msg = rows.isNotEmpty
          ? rows.map((r) => r.entries.map((e) => '${e.key}: ${e.value}').join(' · ')).join('\n')
          : 'Submitted';
      if (!mounted) return;
      setState(() { _messSubmitting = false; _messResult = msg; });
      _snack(msg);
      await _load(forceRefresh: true);
    } catch (e) {
      if (!mounted) return;
      setState(() { _messSubmitting = false; _messResult = 'Failed: $e'; });
      _snack('Failed: $e');
    }
  }

  Future<void> _cancelLaundry(LaundryRecord r) async {
    String? id;
    for (final k in ['Id', 'ID', 'id', 'laundryId', 'LaundryId']) {
      final v = r.raw[k]?.toString().trim();
      if (v != null && v.isNotEmpty) {
        id = v;
        break;
      }
    }
    if (id == null) {
      _snack('No laundry id on this record.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel laundry?'),
        content: Text('Token ${r.tokenNo} will be cancelled.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _service.cancelLaundry(id: id, remarks: 'Cancelled from LPU ReTouch');
      _snack('Laundry cancelled');
      await _load(forceRefresh: true);
    } catch (e) {
      _snack('Cancel failed: $e');
    }
  }

  Future<void> _openNewLaundry() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NewLaundrySheet(items: _laundryItems),
    );
    if (ok == true) {
      await _load(forceRefresh: true);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (e) {
          debugPrint('[MESS_LAUNDRY] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchMeals(forceRefresh: forceRefresh)),
        safe(() => _service.fetchMessHistory(forceRefresh: forceRefresh)),
        safe(() => _service.fetchLaundryItems(forceRefresh: forceRefresh)),
        safe(() => _service.fetchLaundryRecords(forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      setState(() {
        _meals = (r[0] as List<Map<String, dynamic>>?) ?? const [];
        _messLog = (r[1] as List<Map<String, dynamic>>?) ?? const [];
        _laundryItems = (r[2] as List<Map<String, dynamic>>?) ?? const [];
        _laundryRecords = (r[3] as List<LaundryRecord>?) ?? const [];
        _loading = false;
        if (r.every((x) => x == null)) _error = 'Could not load mess / laundry data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: SubPageScaffold(
        title: 'Mess & Laundry',
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Mess'),
                Tab(text: 'Laundry'),
              ],
            ),
            Expanded(
              child: _loading || _error != null
                  ? RecordListView(
                      loading: _loading,
                      error: _error,
                      onRetry: _load,
                      onRefresh: () => _load(forceRefresh: true),
                      emptyText: 'No data',
                      children: const [],
                    )
                  : TabBarView(
                      children: [
                        _buildMessTab(),
                        _buildLaundryTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessTab() {
    final children = <Widget>[
      const RecordSectionTitle('Mark Meal'),
      RecordCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final m in _mealOptions)
                  ChoiceChip(
                    label: Text(m == 'BreakFast' ? 'Breakfast' : m),
                    selected: _mealName == m,
                    onSelected: (_) => setState(() => _mealName = m),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messNameCtrl,
                    decoration: const InputDecoration(hintText: 'Mess name / QR value', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _messSubmitting ? null : _submitMessScan,
                  child: _messSubmitting
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Submit'),
                ),
              ],
            ),
            if (_messResult != null) ...[
              const SizedBox(height: 8),
              Text(_messResult!, style: AppTextStyles.caption.copyWith(color: AppColors.textPrimary)),
            ],
          ],
        ),
      ),
      const RecordSectionTitle('Mess History'),
      if (_messLog.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('No mess history.', style: AppTextStyles.caption),
        )
      else
        for (final m in _messLog) RecordCard(child: DynamicFields(data: m)),
      const RecordSectionTitle('Meals'),
      if (_meals.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('No meal data.', style: AppTextStyles.caption),
        )
      else
        for (final m in _meals) RecordCard(child: DynamicFields(data: m)),
    ];
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No mess data.',
      children: children,
    );
  }

  Widget _buildLaundryTab() {
    final children = <Widget>[
      SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _openNewLaundry,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('New Laundry'),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      const RecordSectionTitle('My Laundry'),
      if (_laundryRecords.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('No laundry records.', style: AppTextStyles.caption),
        )
      else
        for (final r in _laundryRecords)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.name.isNotEmpty ? r.name : 'Laundry',
                        style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (r.status.isNotEmpty) InfoChip(r.status),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (r.hostel.isNotEmpty) InfoChip('Hostel : ${r.hostel}'),
                    if (r.totalItems.isNotEmpty) InfoChip('Clothes : ${r.totalItems}'),
                    if (r.laundryDate.isNotEmpty)
                      InfoChip('Laundry Date : ${r.laundryDate}', color: AppColors.primaryBlue),
                    if (r.tokenNo.isNotEmpty) InfoChip('Token No : ${r.tokenNo}', color: AppColors.warning),
                  ],
                ),
                DynamicFields(
                  data: r.raw,
                  excludeKeys: const {
                    'name', 'Name', 'hostel', 'Hostel', 'totalItems', 'TotalItems',
                    'laundryDate', 'LaundryDate', 'tokenNo', 'TokenNo', 'status', 'Status',
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _cancelLaundry(r),
                    child: const Text('Cancel laundry'),
                  ),
                ),
              ],
            ),
          ),
      const RecordSectionTitle('Laundry Items'),
      if (_laundryItems.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('No laundry items.', style: AppTextStyles.caption),
        )
      else
        for (final i in _laundryItems) RecordCard(child: DynamicFields(data: i)),
    ];
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No laundry data.',
      children: children,
    );
  }
}


/// New laundry request — POST /api/Vendor/SaveLaundry body
/// `{deviceId, items: [{itemId, itemCount}]}` (`7320.…js`).
class _NewLaundrySheet extends StatefulWidget {
  final List<Map<String, dynamic>> items;
  const _NewLaundrySheet({required this.items});

  @override
  State<_NewLaundrySheet> createState() => _NewLaundrySheetState();
}

class _NewLaundrySheetState extends State<_NewLaundrySheet> {
  final CampusService _service = CampusService();
  final Map<String, TextEditingController> _controllers = {};
  bool _submitting = false;
  String? _error;

  static String _idOf(Map<String, dynamic> m) {
    for (final k in ['id', 'Id', 'ID', 'itemId', 'ItemId']) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  static String _labelOf(Map<String, dynamic> m) {
    for (final k in ['name', 'Name', 'itemName', 'ItemName', 'description', 'Description']) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return 'Item ${_idOf(m)}';
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final items = <Map<String, String>>[];
    _controllers.forEach((itemId, ctrl) {
      final count = ctrl.text.trim();
      if (count.isNotEmpty && count != '0') {
        items.add({'itemId': itemId, 'itemCount': count});
      }
    });
    if (items.isEmpty) {
      setState(() => _error = 'Please provide quantity.');
      return;
    }
    setState(() { _submitting = true; _error = null; });
    try {
      final deviceId = await ApiClient().deviceId;
      final resp = await _service.saveLaundry(deviceId: deviceId, items: items);
      if (!mounted) return;
      final rows = CampusService.rowsOf(resp);
      String msg = 'Submitted';
      if (rows.isNotEmpty) {
        final qr = asString(rows.first['qrCodeString']);
        final m = asString(rows.first['message']);
        msg = qr.isNotEmpty ? 'Laundry submitted (QR generated)' : (m.isNotEmpty ? m : msg);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() { _submitting = false; _error = 'Submit failed: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('New Laundry', style: AppTextStyles.headline.copyWith(fontSize: 17)),
            const SizedBox(height: 10),
            Expanded(
              child: widget.items.isEmpty
                  ? Center(
                      child: Text('No laundry items available.',
                          style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
                    )
                  : ListView(
                      children: [
                        for (final item in widget.items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(_labelOf(item),
                                      style: AppTextStyles.body.copyWith(fontSize: 14)),
                                ),
                                SizedBox(
                                  width: 80,
                                  child: TextField(
                                    controller: _controllers.putIfAbsent(_idOf(item), () => TextEditingController()),
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(hintText: 'Qty', isDense: true),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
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
                    : Text('Submit Laundry', style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
