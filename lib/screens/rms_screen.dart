import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/engagement_models.dart';
import '../models/model_utils.dart';
import '../services/campus_service.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// RMS / maintenance requests —
///  - Requests   → GET /GetRMSViewResponseForService/{userId}/{token}/{deviceId}
///  - History    → mobileapi GET /api/RMS/GetRMSByUserId
///  - Categories → mobileapi /api/RMSTouch/{GetRMSCategories, RMSMasterCategory,
///                 RMSSubCategoryAll, RMSGetCatSubCat, RMSGetRooms, LowRatingReasons}
class RmsScreen extends StatefulWidget {
  const RmsScreen({super.key});

  @override
  State<RmsScreen> createState() => _RmsScreenState();
}

class _RmsScreenState extends State<RmsScreen> {
  final EngagementService _service = EngagementService();

  bool _loading = true;
  String? _error;
  List<RmsRequest> _requests = const [];
  List<Map<String, dynamic>> _history = const [];
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _masterCategories = const [];
  List<Map<String, dynamic>> _lowReasons = const [];
  List<Map<String, dynamic>> _rooms = const [];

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
          debugPrint('[RMS] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchRmsRequests(forceRefresh: forceRefresh)),
        safe(() => _service.fetchRmsHistory(forceRefresh: forceRefresh)),
        safe(() => _service.fetchRmsCategories(forceRefresh: forceRefresh)),
        safe(() => _service.fetchRmsMasterCategories(forceRefresh: forceRefresh)),
        safe(() => _service.fetchRmsLowRatingReasons()),
        safe(() => _service.fetchRmsRooms()),
      ]);
      if (!mounted) return;
      setState(() {
        _requests = (r[0] as List<RmsRequest>?) ?? const [];
        _history = (r[1] as List<Map<String, dynamic>>?) ?? const [];
        _categories = (r[2] as List<Map<String, dynamic>>?) ?? const [];
        _masterCategories = (r[3] as List<Map<String, dynamic>>?) ?? const [];
        _lowReasons = (r[4] as List<Map<String, dynamic>>?) ?? const [];
        _rooms = (r[5] as List<Map<String, dynamic>>?) ?? const [];
        _loading = false;
        if (r.every((x) => x == null)) _error = 'Could not load RMS data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: SubPageScaffold(
        title: 'RMS / Requests',
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Requests'),
                Tab(text: 'History'),
                Tab(text: 'Categories'),
              ],
            ),
            Expanded(
              child: _loading || _error != null
                  ? RecordListView(
                      loading: _loading,
                      error: _error,
                      onRetry: _load,
                      onRefresh: () => _load(forceRefresh: true),
                      emptyText: 'No RMS data',
                      children: const [],
                    )
                  : TabBarView(
                      children: [
                        _buildRequestsTab(),
                        _buildHistoryTab(),
                        _buildCategoriesTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openRating(RmsRequest r) async {
    if (r.id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No message id on this request.'), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RateRmsSheet(messageId: r.id),
    );
    if (done == true) {
      await _load(forceRefresh: true);
    }
  }

  Future<void> _openNewRequest() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NewRmsSheet(categories: _masterCategories),
    );
    if (created == true) {
      await _load(forceRefresh: true);
    }
  }

  Widget _buildRequestsTab() {
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No RMS requests.',
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _openNewRequest,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('New RMS Request'),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        for (final r in _requests)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.subject.isNotEmpty ? r.subject : 'RMS Request',
                        style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (r.id.isNotEmpty) InfoChip('#${r.id}'),
                  ],
                ),
                if (r.orginDate.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(r.orginDate, style: AppTextStyles.caption),
                  ),
                if (r.description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(r.description, style: AppTextStyles.body.copyWith(fontSize: 13)),
                  ),
                if (r.remarks.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Remarks : ${r.remarks}',
                        style: AppTextStyles.caption.copyWith(color: AppColors.textPrimary)),
                  ),
                DynamicFields(
                  data: r.raw,
                  excludeKeys: const {'Id', 'ID', 'MessageId', 'Subject', 'Description', 'Remarks', 'OrginDate', 'OriginDate'},
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _openRating(r),
                    icon: const Icon(Icons.star_outline_rounded, size: 16),
                    label: const Text('Rate / Feedback'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No RMS history.',
      children: [for (final h in _history) RecordCard(child: DynamicFields(data: h))],
    );
  }

  Widget _buildCategoriesTab() {
    final children = <Widget>[];
    void section(String title, List<Map<String, dynamic>> rows) {
      children.add(RecordSectionTitle(title));
      if (rows.isEmpty) {
        children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('No records.', style: AppTextStyles.caption),
        ));
      } else {
        for (final r in rows) {
          children.add(RecordCard(child: DynamicFields(data: r)));
        }
      }
    }

    section('Categories', _categories);
    section('Master Categories', _masterCategories);
    section('Low Rating Reasons', _lowReasons);
    section('Rooms', _rooms);
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No categories.',
      children: children,
    );
  }
}


/// Create RMS request — POST /api/RMSTouch/RMSMtsInsertMessage with the
/// official `maintenance` object (`643.…js`). Required fields per official
/// validation: messagetype, contactno, subject, description, categoryid,
/// catsubcatId.
class _NewRmsSheet extends StatefulWidget {
  final List<Map<String, dynamic>> categories;
  const _NewRmsSheet({required this.categories});

  @override
  State<_NewRmsSheet> createState() => _NewRmsSheetState();
}

class _NewRmsSheetState extends State<_NewRmsSheet> {
  final EngagementService _service = EngagementService();
  final _subject = TextEditingController();
  final _description = TextEditingController();
  final _messageType = TextEditingController();
  final _contactNo = TextEditingController();
  final _block = TextEditingController();
  final _roomNo = TextEditingController();

  String? _categoryId;
  String? _subCategoryId;
  String _priority = 'M';
  List<Map<String, dynamic>> _subCategories = const [];
  bool _subsLoading = false;
  bool _submitting = false;
  String? _error;

  static String _idOf(Map<String, dynamic> m) {
    for (final k in ['Id', 'ID', 'id', 'Value', 'CategoryId', 'SubCategoryId']) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  static String _labelOf(Map<String, dynamic> m) {
    for (final k in ['Name', 'CategoryName', 'Description', 'Category', 'SubCategoryName', 'Title', 'Value']) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return _idOf(m);
  }

  @override
  void dispose() {
    _subject.dispose();
    _description.dispose();
    _messageType.dispose();
    _contactNo.dispose();
    _block.dispose();
    _roomNo.dispose();
    super.dispose();
  }

  Future<void> _selectCategory(String? id) async {
    if (id == null) return;
    setState(() { _categoryId = id; _subCategoryId = null; _subCategories = const []; _subsLoading = true; });
    try {
      final subs = await _service.fetchRmsSubCategories(id);
      if (!mounted) return;
      setState(() { _subCategories = subs; _subsLoading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _subsLoading = false);
    }
  }

  Future<void> _submit() async {
    if (_messageType.text.trim().isEmpty ||
        _contactNo.text.trim().isEmpty ||
        _subject.text.trim().isEmpty ||
        _description.text.trim().isEmpty ||
        _categoryId == null ||
        _subCategoryId == null) {
      setState(() => _error = 'Please fill in all required fields.');
      return;
    }
    setState(() { _submitting = true; _error = null; });
    try {
      final resp = await _service.createRmsRequest(
        messageType: _messageType.text.trim(),
        subject: _subject.text.trim(),
        description: _description.text.trim(),
        contactNo: _contactNo.text.trim(),
        categoryId: _categoryId!,
        catSubCatId: _subCategoryId!,
        block: _block.text.trim(),
        roomNo: _roomNo.text.trim(),
        priority: _priority,
      );
      if (!mounted) return;
      final rows = CampusService.rowsOf(resp);
      final msg = rows.isNotEmpty
          ? rows.map((r) => r.entries.map((e) => '${e.key}: ${e.value}').join(' · ')).join('\n')
          : 'Request submitted';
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
            Text('New RMS Request', style: AppTextStyles.headline.copyWith(fontSize: 17)),
            const SizedBox(height: 12),
            _field(_messageType, 'Message Type *'),
            _field(_subject, 'Subject *'),
            _field(_description, 'Description *', maxLines: 3),
            _field(_contactNo, 'Contact No *', kb: TextInputType.phone),
            Text('Category *', style: AppTextStyles.caption),
            DropdownButtonFormField<String>(
              initialValue: _categoryId,
              isExpanded: true,
              decoration: const InputDecoration(isDense: true),
              items: [
                for (final c in widget.categories)
                  DropdownMenuItem(value: _idOf(c), child: Text(_labelOf(c), overflow: TextOverflow.ellipsis)),
              ],
              onChanged: _selectCategory,
            ),
            const SizedBox(height: 10),
            Text('Sub Category *', style: AppTextStyles.caption),
            if (_subsLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_subCategories.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Select a category to load sub-categories.', style: AppTextStyles.caption),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _subCategoryId,
                isExpanded: true,
                decoration: const InputDecoration(isDense: true),
                items: [
                  for (final sc in _subCategories)
                    DropdownMenuItem(value: _idOf(sc), child: Text(_labelOf(sc), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _subCategoryId = v),
              ),
            const SizedBox(height: 10),
            _field(_block, 'Block'),
            _field(_roomNo, 'Room No'),
            Text('Priority', style: AppTextStyles.caption),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final p in const [('L', 'Low'), ('M', 'Medium'), ('H', 'High')])
                  ChoiceChip(
                    label: Text(p.$2),
                    selected: _priority == p.$1,
                    onSelected: (_) => setState(() => _priority = p.$1),
                  ),
              ],
            ),
            const SizedBox(height: 14),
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


/// RMS rating — POST /api/RMSTouch/SaveRating body
/// `{messageId, rating, lowReason, remarks}` → `{message}` (`8476.…js`).
class _RateRmsSheet extends StatefulWidget {
  final String messageId;
  const _RateRmsSheet({required this.messageId});

  @override
  State<_RateRmsSheet> createState() => _RateRmsSheetState();
}

class _RateRmsSheetState extends State<_RateRmsSheet> {
  final EngagementService _service = EngagementService();
  final _reasonText = TextEditingController();
  final _remarks = TextEditingController();

  int _rating = 0;
  List<String> _reasons = const [];
  String? _selectedReason;
  bool _loadingReasons = false;
  bool _submitting = false;
  String? _error;

  static String _labelOf(Map<String, dynamic> m) {
    for (final k in ['Name', 'Reason', 'Description', 'LowRatingReason', 'ReasonName', 'Value', 'Text']) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return m.values.map((e) => e.toString()).firstWhere((e) => e.trim().isNotEmpty, orElse: () => '');
  }

  @override
  void initState() {
    super.initState();
    if (_rating > 0) _loadReasons();
  }

  @override
  void dispose() {
    _reasonText.dispose();
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _loadReasons() async {
    if (_reasons.isNotEmpty || _loadingReasons) return;
    setState(() => _loadingReasons = true);
    try {
      final rows = await _service.fetchRmsLowRatingReasons();
      if (!mounted) return;
      setState(() {
        _reasons = rows.map(_labelOf).where((e) => e.isNotEmpty).toList();
        _loadingReasons = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingReasons = false);
    }
  }

  Future<void> _submit() async {
    if (_rating < 1) {
      setState(() => _error = 'Select a rating first.');
      return;
    }
    String lowReason = '';
    if (_rating <= 2) {
      if (_selectedReason == null || _selectedReason!.isEmpty) {
        setState(() => _error = 'Select a low rating reason.');
        return;
      }
      lowReason = _selectedReason == 'Other' ? _reasonText.text.trim() : _selectedReason!;
    }
    setState(() { _submitting = true; _error = null; });
    try {
      final msg = await _service.saveRmsFeedback(
        messageId: widget.messageId,
        rating: _rating,
        lowReason: lowReason,
        remarks: _remarks.text.trim(),
      );
      if (!mounted) return;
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
    final options = [..._reasons, if (!_reasons.any((e) => e.toLowerCase() == 'other')) 'Other'];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Rate Request #${widget.messageId}', style: AppTextStyles.headline.copyWith(fontSize: 17)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (var v = 1; v <= 5; v++)
                  ChoiceChip(
                    label: Text('$v'),
                    selected: _rating == v,
                    onSelected: (_) {
                      setState(() => _rating = v);
                      if (v <= 2) _loadReasons();
                    },
                  ),
              ],
            ),
            if (_rating > 0 && _rating <= 2) ...[
              const SizedBox(height: AppSpacing.md),
              Text('Low Rating Reason', style: AppTextStyles.caption),
              const SizedBox(height: 4),
              if (_loadingReasons)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              else if (options.isEmpty || (options.length == 1 && options.first == 'Other'))
                TextField(
                  controller: _reasonText,
                  decoration: const InputDecoration(hintText: 'Reason', isDense: true),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final o in options)
                      ChoiceChip(
                        label: Text(o),
                        selected: _selectedReason == o,
                        onSelected: (_) => setState(() => _selectedReason = o),
                      ),
                  ],
                ),
              if (_selectedReason == 'Other' && options.length > 1) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _reasonText,
                  decoration: const InputDecoration(hintText: 'Other reason', isDense: true),
                ),
              ],
            ],
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _remarks,
              maxLines: 2,
              decoration: const InputDecoration(hintText: 'Remarks / suggestions', isDense: true),
            ),
            const SizedBox(height: AppSpacing.md),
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
                    : Text('Submit Rating', style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
