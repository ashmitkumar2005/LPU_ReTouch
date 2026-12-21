import 'package:flutter/material.dart';

import '../core/submission/engagement/engagement_submission.dart';
import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/engagement_models.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

enum _RmsUncertainAction { cancel, checkHistory, submitAnyway }

/// Shared deliberate confirmation for a resubmission after an unconfirmed
/// RMS mutation. Choosing "Check history" performs a read-only history fetch
/// and then requires the user to make the same deliberate choice again;
/// history is never treated as definitive proof of acceptance.
Future<bool> _confirmRmsUncertainResubmit({
  required BuildContext context,
  required String message,
  required Future<void> Function() onCheckHistory,
}) async {
  while (true) {
    if (!context.mounted) return false;
    final action = await showDialog<_RmsUncertainAction>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Previous submission unconfirmed'),
        content: Text(
          '$message\n\nSubmitting again may create a duplicate request. '
          'Check the read-only request history or submit again deliberately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(_RmsUncertainAction.cancel),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(ctx).pop(_RmsUncertainAction.checkHistory),
            child: const Text('Check history'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(ctx).pop(_RmsUncertainAction.submitAnyway),
            child: const Text('Submit anyway'),
          ),
        ],
      ),
    );
    if (action == _RmsUncertainAction.submitAnyway) return true;
    if (action != _RmsUncertainAction.checkHistory) return false;
    await onCheckHistory();
  }
}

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

  bool _newRequestSheetOpen = false;
  bool _ratingSheetOpen = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (_) {
          // Partial read failures are handled with local UI state only; never
          // log raw exceptions, IDs, descriptions or payloads.
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchRmsRequests(forceRefresh: forceRefresh)),
        safe(() => _service.fetchRmsHistory(forceRefresh: forceRefresh)),
        safe(() => _service.fetchRmsCategories(forceRefresh: forceRefresh)),
        safe(
          () => _service.fetchRmsMasterCategories(forceRefresh: forceRefresh),
        ),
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
        if (r.every((x) => x == null)) {
          _error = 'Could not load RMS data.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load RMS data.';
        _loading = false;
      });
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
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
      _snack('No message id on this request.');
      return;
    }
    // Synchronous sheet-open guard prevents duplicate sheets from rapid taps.
    if (_ratingSheetOpen || !mounted) return;
    setState(() => _ratingSheetOpen = true);
    try {
      final successMessage = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _RateRmsSheet(messageId: r.id),
      );
      if (!mounted || successMessage == null) return;
      _snack(successMessage);
      await _load(forceRefresh: true);
    } finally {
      if (mounted) {
        setState(() => _ratingSheetOpen = false);
      } else {
        _ratingSheetOpen = false;
      }
    }
  }

  Future<void> _openNewRequest() async {
    if (_newRequestSheetOpen || !mounted) return;
    setState(() => _newRequestSheetOpen = true);
    try {
      final successMessage = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _NewRmsSheet(categories: _masterCategories),
      );
      if (!mounted || successMessage == null) return;
      _snack(successMessage);
      await _load(forceRefresh: true);
    } finally {
      if (mounted) {
        setState(() => _newRequestSheetOpen = false);
      } else {
        _newRequestSheetOpen = false;
      }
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
            onPressed: _newRequestSheetOpen ? null : _openNewRequest,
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
                        style: AppTextStyles.subhead.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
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
                    child: Text(
                      r.description,
                      style: AppTextStyles.body.copyWith(fontSize: 13),
                    ),
                  ),
                if (r.remarks.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Remarks : ${r.remarks}',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                DynamicFields(
                  data: r.raw,
                  excludeKeys: const {
                    'Id',
                    'ID',
                    'MessageId',
                    'Subject',
                    'Description',
                    'Remarks',
                    'OrginDate',
                    'OriginDate',
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _ratingSheetOpen ? null : () => _openRating(r),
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
      children: [
        for (final h in _history) RecordCard(child: DynamicFields(data: h)),
      ],
    );
  }

  Widget _buildCategoriesTab() {
    final children = <Widget>[];
    void section(String title, List<Map<String, dynamic>> rows) {
      children.add(RecordSectionTitle(title));
      if (rows.isEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('No records.', style: AppTextStyles.caption),
          ),
        );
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
  final SubmissionController _submission = SubmissionController();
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
  int _subCategoryGeneration = 0;
  String? _error;

  static String _idOf(Map<String, dynamic> m) {
    for (final k in [
      'Id',
      'ID',
      'id',
      'Value',
      'CategoryId',
      'SubCategoryId',
    ]) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  static String _labelOf(Map<String, dynamic> m) {
    for (final k in [
      'Name',
      'CategoryName',
      'Description',
      'Category',
      'SubCategoryName',
      'Title',
      'Value',
    ]) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return _idOf(m);
  }

  @override
  void initState() {
    super.initState();
    _submission.addListener(_onSubmissionChanged);
  }

  void _onSubmissionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _submission.removeListener(_onSubmissionChanged);
    _submission.dispose();
    _subject.dispose();
    _description.dispose();
    _messageType.dispose();
    _contactNo.dispose();
    _block.dispose();
    _roomNo.dispose();
    super.dispose();
  }

  Future<void> _selectCategory(String? id) async {
    if (id == null || _submission.isBusy) return;
    final generation = ++_subCategoryGeneration;
    setState(() {
      _categoryId = id;
      _subCategoryId = null;
      _subCategories = const [];
      _subsLoading = true;
      _error = null;
    });
    try {
      final subs = await _service.fetchRmsSubCategories(id);
      if (!mounted ||
          generation != _subCategoryGeneration ||
          _categoryId != id) {
        return;
      }
      setState(() {
        _subCategories = subs;
        _subsLoading = false;
      });
    } catch (_) {
      if (!mounted ||
          generation != _subCategoryGeneration ||
          _categoryId != id) {
        return;
      }
      setState(() => _subsLoading = false);
    }
  }

  Future<void> _showReadOnlyHistory() async {
    List<Map<String, dynamic>> rows;
    try {
      rows = await _service.fetchRmsHistory(forceRefresh: true);
    } catch (_) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Request history unavailable'),
          content: const Text(
            'Could not refresh request history. You can still cancel or '
            'deliberately submit again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Request history'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text(
                'History is read-only and does not prove whether a request '
                'was accepted.',
              ),
              const SizedBox(height: 8),
              if (rows.isEmpty)
                const Text('No history records available.')
              else
                for (final row in rows.take(5))
                  RecordCard(child: DynamicFields(data: row)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (!mounted) return;
    final controller = _submission;
    // Synchronous guard acquired before validation, confirmation dialogs and
    // any request dispatch; direct handler re-entry is ignored.
    if (!controller.beginValidation()) return;

    try {
      final messageType = _messageType.text.trim();
      final subject = _subject.text.trim();
      final description = _description.text.trim();
      final contactNo = _contactNo.text.trim();
      final block = _block.text.trim();
      final roomNo = _roomNo.text.trim();
      final categoryId = _categoryId?.trim() ?? '';
      final subCategoryId = _subCategoryId?.trim() ?? '';
      final priority = _priority;

      final categoryValid = categoryId.isNotEmpty &&
          (widget.categories.isEmpty ||
              widget.categories.any((c) => _idOf(c) == categoryId));
      final subCategoryValid = subCategoryId.isNotEmpty &&
          (_subCategories.isEmpty ||
              _subCategories.any((sc) => _idOf(sc) == subCategoryId));
      final priorityValid =
          priority == 'L' || priority == 'M' || priority == 'H';

      if (messageType.isEmpty ||
          contactNo.isEmpty ||
          subject.isEmpty ||
          description.isEmpty ||
          !categoryValid ||
          !subCategoryValid ||
          !priorityValid) {
        controller.cancelValidation();
        if (mounted) {
          setState(() => _error = 'Please fill in all required fields.');
        }
        return;
      }

      final previousOutcome = controller.outcome;
      if (previousOutcome?.isUncertain == true) {
        final confirmed = await _confirmRmsUncertainResubmit(
          context: context,
          message: kRmsUncertainMessage,
          onCheckHistory: _showReadOnlyHistory,
        );
        if (!mounted) {
          controller.cancelValidation();
          return;
        }
        if (!confirmed) {
          controller.cancelValidation();
          if (mounted) setState(() {});
          return;
        }
      }

      if (!mounted || !controller.startSubmission()) {
        controller.cancelValidation();
        return;
      }
      final outcome = await _runCreate(
        messageType: messageType,
        subject: subject,
        description: description,
        contactNo: contactNo,
        categoryId: categoryId,
        catSubCatId: subCategoryId,
        block: block,
        roomNo: roomNo,
        priority: priority,
      );
      controller.complete(outcome);
      if (!mounted) return;
      if (outcome.isSuccess) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        Navigator.of(context).pop(outcome.message);
        return;
      }
      setState(() => _error = outcome.message);
    } finally {
      if (controller.isBusy) {
        // Unexpected early exits settle to uncertain so a possibly processed
        // request is never silently retried.
        controller.complete(
          const SubmissionOutcome.uncertain(kRmsUncertainMessage),
        );
      }
    }
  }

  Future<SubmissionOutcome> _runCreate({
    required String messageType,
    required String subject,
    required String description,
    required String contactNo,
    required String categoryId,
    required String catSubCatId,
    required String block,
    required String roomNo,
    required String priority,
  }) async {
    try {
      return await _service.createRmsRequestOutcome(
        messageType: messageType,
        subject: subject,
        description: description,
        contactNo: contactNo,
        categoryId: categoryId,
        catSubCatId: catSubCatId,
        block: block,
        roomNo: roomNo,
        priority: priority,
      );
    } catch (e) {
      return classifySubmissionError(
        e,
        rejectionFallback: kRmsRejectionMessage,
        uncertainMessage: kRmsUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kRmsPreDispatchMessage,
      );
    }
  }

  Widget _field(
    TextEditingController c,
    String hint, {
    int maxLines = 1,
    TextInputType? kb,
    bool enabled = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        enabled: enabled,
        maxLines: maxLines,
        keyboardType: kb,
        decoration: InputDecoration(hintText: hint, isDense: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _submission.isBusy;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: ListView(
          children: [
            Text(
              'New RMS Request',
              style: AppTextStyles.headline.copyWith(fontSize: 17),
            ),
            const SizedBox(height: 12),
            _field(_messageType, 'Message Type *', enabled: !busy),
            _field(_subject, 'Subject *', enabled: !busy),
            _field(_description, 'Description *', maxLines: 3, enabled: !busy),
            _field(
              _contactNo,
              'Contact No *',
              kb: TextInputType.phone,
              enabled: !busy,
            ),
            Text('Category *', style: AppTextStyles.caption),
            DropdownButtonFormField<String>(
              initialValue: _categoryId,
              isExpanded: true,
              decoration: const InputDecoration(isDense: true),
              items: [
                for (final c in widget.categories)
                  DropdownMenuItem(
                    value: _idOf(c),
                    child: Text(_labelOf(c), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: busy ? null : _selectCategory,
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
                child: Text(
                  'Select a category to load sub-categories.',
                  style: AppTextStyles.caption,
                ),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _subCategoryId,
                isExpanded: true,
                decoration: const InputDecoration(isDense: true),
                items: [
                  for (final sc in _subCategories)
                    DropdownMenuItem(
                      value: _idOf(sc),
                      child: Text(
                        _labelOf(sc),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged:
                    busy ? null : (v) => setState(() => _subCategoryId = v),
              ),
            const SizedBox(height: 10),
            _field(_block, 'Block', enabled: !busy),
            _field(_roomNo, 'Room No', enabled: !busy),
            Text('Priority', style: AppTextStyles.caption),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final p in const [
                  ('L', 'Low'),
                  ('M', 'Medium'),
                  ('H', 'High'),
                ])
                  ChoiceChip(
                    label: Text(p.$2),
                    selected: _priority == p.$1,
                    onSelected:
                        busy ? null : (_) => setState(() => _priority = p.$1),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: AppTextStyles.caption.copyWith(color: AppColors.error),
                ),
              ),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: busy ? null : _submit,
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Submit Request',
                        style: AppTextStyles.buttonLabel.copyWith(
                          color: Colors.white,
                        ),
                      ),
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
  final SubmissionController _submission = SubmissionController();
  final _reasonText = TextEditingController();
  final _remarks = TextEditingController();

  int _rating = 0;
  List<String> _reasons = const [];
  String? _selectedReason;
  bool _loadingReasons = false;
  bool _reasonsAttempted = false;
  String? _error;

  static String _labelOf(Map<String, dynamic> m) {
    for (final k in [
      'Name',
      'Reason',
      'Description',
      'LowRatingReason',
      'ReasonName',
      'Value',
      'Text',
    ]) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return m.values
        .map((e) => e.toString())
        .firstWhere((e) => e.trim().isNotEmpty, orElse: () => '');
  }

  static bool _isOther(String value) => value.trim().toLowerCase() == 'other';

  @override
  void initState() {
    super.initState();
    _submission.addListener(_onSubmissionChanged);
    if (_rating > 0) _loadReasons();
  }

  void _onSubmissionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _submission.removeListener(_onSubmissionChanged);
    _submission.dispose();
    _reasonText.dispose();
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _loadReasons() async {
    if (_reasonsAttempted || _loadingReasons) return;
    setState(() {
      _loadingReasons = true;
      _reasonsAttempted = true;
    });
    try {
      final rows = await _service.fetchRmsLowRatingReasons();
      if (!mounted) return;
      setState(() {
        _reasons = rows.map(_labelOf).where((e) => e.isNotEmpty).toList();
        _loadingReasons = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingReasons = false;
        _reasonsAttempted = false;
      });
    }
  }

  Future<void> _showReadOnlyHistory() async {
    List<Map<String, dynamic>> rows;
    try {
      rows = await _service.fetchRmsHistory(forceRefresh: true);
    } catch (_) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Request history unavailable'),
          content: const Text(
            'Could not refresh request history. You can still cancel or '
            'deliberately submit again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Request history'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text(
                'History is read-only and does not prove whether this rating '
                'was accepted.',
              ),
              const SizedBox(height: 8),
              if (rows.isEmpty)
                const Text('No history records available.')
              else
                for (final row in rows.take(5))
                  RecordCard(child: DynamicFields(data: row)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (!mounted) return;
    final controller = _submission;
    if (!controller.beginValidation()) return;

    try {
      final rating = _rating;
      final remarks = _remarks.text.trim();
      if (rating < 1 || rating > 5) {
        controller.cancelValidation();
        if (mounted) setState(() => _error = 'Select a rating first.');
        return;
      }

      String lowReason = '';
      if (rating <= 2) {
        final options = [..._reasons, if (!_reasons.any(_isOther)) 'Other'];
        final hasServerReasons = options.any((option) => !_isOther(option));
        if (!hasServerReasons) {
          // No server low-rating reasons were returned: the only available
          // input is the local "Other" free-text field.
          final text = _reasonText.text.trim();
          if (text.isEmpty) {
            controller.cancelValidation();
            if (mounted) {
              setState(() => _error = 'Select a low rating reason.');
            }
            return;
          }
          lowReason = text;
        } else {
          final selected = _selectedReason;
          if (selected == null || selected.isEmpty) {
            controller.cancelValidation();
            if (mounted) {
              setState(() => _error = 'Select a low rating reason.');
            }
            return;
          }
          if (_isOther(selected)) {
            final text = _reasonText.text.trim();
            if (text.isEmpty) {
              controller.cancelValidation();
              if (mounted) {
                setState(() => _error = 'Please enter a reason for Other.');
              }
              return;
            }
            lowReason = text;
          } else {
            lowReason = selected;
          }
        }
      }

      final previousOutcome = controller.outcome;
      if (previousOutcome?.isUncertain == true) {
        final confirmed = await _confirmRmsUncertainResubmit(
          context: context,
          message: kRmsRatingUncertainMessage,
          onCheckHistory: _showReadOnlyHistory,
        );
        if (!mounted) {
          controller.cancelValidation();
          return;
        }
        if (!confirmed) {
          controller.cancelValidation();
          if (mounted) setState(() {});
          return;
        }
      }

      if (!mounted || !controller.startSubmission()) {
        controller.cancelValidation();
        return;
      }
      final outcome = await _runSubmit(
        messageId: widget.messageId,
        rating: rating,
        lowReason: lowReason,
        remarks: remarks,
      );
      controller.complete(outcome);
      if (!mounted) return;
      if (outcome.isSuccess) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        Navigator.of(context).pop(outcome.message);
        return;
      }
      setState(() => _error = outcome.message);
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kRmsRatingUncertainMessage),
        );
      }
    }
  }

  Future<SubmissionOutcome> _runSubmit({
    required String messageId,
    required int rating,
    required String lowReason,
    required String remarks,
  }) async {
    try {
      return await _service.saveRmsFeedbackOutcome(
        messageId: messageId,
        rating: rating,
        lowReason: lowReason,
        remarks: remarks,
      );
    } catch (e) {
      return classifySubmissionError(
        e,
        rejectionFallback: kRmsRatingRejectionMessage,
        uncertainMessage: kRmsRatingUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kRmsRatingPreDispatchMessage,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _submission.isBusy;
    final options = [..._reasons, if (!_reasons.any(_isOther)) 'Other'];
    final implicitOtherOnly = options.isNotEmpty && options.every(_isOther);
    final selectedIsOther =
        _selectedReason != null && _isOther(_selectedReason!);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Rate Request #${widget.messageId}',
              style: AppTextStyles.headline.copyWith(fontSize: 17),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (var v = 1; v <= 5; v++)
                  ChoiceChip(
                    label: Text('$v'),
                    selected: _rating == v,
                    onSelected: busy
                        ? null
                        : (_) {
                            setState(() {
                              _rating = v;
                              _error = null;
                            });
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
              else if (implicitOtherOnly)
                TextField(
                  controller: _reasonText,
                  enabled: !busy,
                  decoration: const InputDecoration(
                    hintText: 'Reason',
                    isDense: true,
                  ),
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
                        onSelected: busy
                            ? null
                            : (_) => setState(() {
                                  _selectedReason = o;
                                  _error = null;
                                }),
                      ),
                  ],
                ),
              if (selectedIsOther && !implicitOtherOnly) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _reasonText,
                  enabled: !busy,
                  decoration: const InputDecoration(
                    hintText: 'Other reason',
                    isDense: true,
                  ),
                ),
              ],
            ],
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _remarks,
              enabled: !busy,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Remarks / suggestions',
                isDense: true,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: AppTextStyles.caption.copyWith(color: AppColors.error),
                ),
              ),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: busy ? null : _submit,
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Submit Rating',
                        style: AppTextStyles.buttonLabel.copyWith(
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
