import 'package:flutter/material.dart';

import '../core/submission/campus/campus_submission_support.dart';
import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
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
  int _loadGeneration = 0;

  // Mess scan form (SendingObject: {MealName, MessName, DeviceId})
  static const _mealOptions = ['BreakFast', 'Lunch', 'Dinner', 'Tea'];
  String _mealName = 'Lunch';
  final TextEditingController _messNameCtrl = TextEditingController();
  final SubmissionController _messController = SubmissionController();
  String? _messResult;
  String? _lastMessScanFingerprint;

  final Map<String, SubmissionController> _laundryCancelControllers = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _messController.dispose();
    _messNameCtrl.dispose();
    for (final controller in _laundryCancelControllers.values) {
      controller.dispose();
    }
    _laundryCancelControllers.clear();
    super.dispose();
  }

  SubmissionController _laundryCancelControllerFor(String id) {
    return _laundryCancelControllers.putIfAbsent(id, SubmissionController.new);
  }

  void _snack(String msg, {SnackBarAction? action}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        action: action,
      ),
    );
  }

  Future<void> _submitMessScan() async {
    final priorUncertain = _messController.outcome?.isUncertain ?? false;
    if (!_messController.beginValidation()) return;

    // Snapshot the scan and meal selection before any asynchronous work.
    final messName = _messNameCtrl.text.trim();
    final mealName = _mealName;
    final fingerprint = messScanFingerprint(messName);
    var keepGuard = true;

    try {
      if (messName.isEmpty) {
        _messController.cancelValidation();
        keepGuard = false;
        _snack('Enter the mess name / QR value.');
        return;
      }
      if (mealName.isEmpty) {
        _messController.cancelValidation();
        keepGuard = false;
        _snack('Select a meal before submitting.');
        return;
      }

      final sameScan = _lastMessScanFingerprint == fingerprint;
      if (priorUncertain && sameScan) {
        final action = await showDialog<_MessRescanAction>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Previous scan unconfirmed'),
            content: const Text(
              'The previous meal scan was not confirmed. Scanning the same code again may create a duplicate entry.',
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, _MessRescanAction.cancel),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, _MessRescanAction.check),
                child: const Text('Check mess history'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, _MessRescanAction.scanAnyway),
                child: const Text('Scan anyway'),
              ),
            ],
          ),
        );
        if (action == null || action == _MessRescanAction.cancel) {
          _messController.cancelValidation();
          keepGuard = false;
          return;
        }
        if (action == _MessRescanAction.check) {
          await _checkMessHistory();
          _messController.cancelValidation();
          keepGuard = false;
          return;
        }
      }

      if (!_messController.startSubmission()) {
        keepGuard = false;
        return;
      }
      _lastMessScanFingerprint = fingerprint;
      if (mounted) {
        setState(() => _messResult = null);
      }

      SubmissionOutcome outcome;
      try {
        final deviceId = await ApiClient().deviceId;
        if (!mounted) {
          if (!_messController.isDisposed) {
            _messController.complete(const SubmissionOutcome.uncertain(
                CampusSubmissionMessages.messUncertain));
          }
          keepGuard = false;
          return;
        }
        final resp = await _service.submitMessScan(
          mealName: mealName,
          messName: messName,
          deviceId: deviceId,
        );
        outcome = classifyMessScanResponse(resp);
      } catch (error) {
        outcome = classifyCampusSubmissionError(
          error,
          rejectionFallback: CampusSubmissionMessages.messRejection,
          uncertainMessage: CampusSubmissionMessages.messUncertain,
          preDispatchMessage: CampusSubmissionMessages.signInAgain,
        );
      }

      _messController.complete(outcome);
      keepGuard = false;
      if (!mounted) return;

      setState(() => _messResult = outcome.message);
      _snack(
        outcome.message,
        action: outcome.isUncertain
            ? SnackBarAction(
                label: 'Check mess history',
                onPressed: () => _checkMessHistory(),
              )
            : null,
      );
      if (outcome.isSuccess) {
        await _refreshMessHistory();
      }
    } finally {
      if (keepGuard &&
          !_messController.isDisposed &&
          _messController.isBusy) {
        _messController.complete(const SubmissionOutcome.uncertain(
            CampusSubmissionMessages.messUncertain));
      }
    }
  }

  Future<void> _checkMessHistory() async {
    try {
      final rows = await _service.fetchMessHistory(forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _messLog = rows;
        _messResult =
            'Mess history refreshed. Review it before scanning the same code again.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messResult = 'Could not refresh mess history. Please try again.';
      });
    }
  }

  Future<void> _refreshMessHistory() async {
    try {
      final rows = await _service.fetchMessHistory(forceRefresh: true);
      if (!mounted) return;
      setState(() => _messLog = rows);
    } catch (_) {
      // Best-effort read-only refresh; a failed refresh never re-sends a scan.
    }
  }

  Future<void> _cancelLaundry(LaundryRecord r) async {
    final id = laundryRecordId(r.raw);
    if (id == null) {
      _snack('No laundry id on this record.');
      return;
    }
    final controller = _laundryCancelControllerFor(id);
    final priorUncertain = controller.outcome?.isUncertain ?? false;
    if (!controller.beginValidation()) return;

    final recordId = id;
    final tokenNo = r.tokenNo;
    var keepGuard = true;
    try {
      final _UncertainLaundryCancelAction? choice =
          await showDialog<_UncertainLaundryCancelAction>(
        context: context,
        builder: (ctx) {
          if (priorUncertain) {
            return AlertDialog(
              title: const Text('Previous cancellation unconfirmed'),
              content: Text(
                'The previous cancellation for laundry token $tokenNo was not confirmed. Trying again may send a duplicate request.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(
                      ctx, _UncertainLaundryCancelAction.cancel),
                  child: const Text('No'),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, _UncertainLaundryCancelAction.check),
                  child: const Text('Check laundry'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(
                      ctx, _UncertainLaundryCancelAction.cancelAnyway),
                  child: const Text('Cancel anyway'),
                ),
              ],
            );
          }
          return AlertDialog(
            title: const Text('Cancel laundry?'),
            content: Text('Token $tokenNo will be cancelled.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(
                    ctx, _UncertainLaundryCancelAction.cancel),
                child: const Text('No'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, _UncertainLaundryCancelAction.confirm),
                child: const Text('Yes'),
              ),
            ],
          );
        },
      );

      if (choice == null || choice == _UncertainLaundryCancelAction.cancel) {
        controller.cancelValidation();
        keepGuard = false;
        return;
      }
      if (choice == _UncertainLaundryCancelAction.check) {
        controller.cancelValidation();
        keepGuard = false;
        await _checkLaundryHistory();
        return;
      }
      if (priorUncertain && choice != _UncertainLaundryCancelAction.cancelAnyway) {
        controller.cancelValidation();
        keepGuard = false;
        return;
      }
      if (!priorUncertain && choice != _UncertainLaundryCancelAction.confirm) {
        controller.cancelValidation();
        keepGuard = false;
        return;
      }

      if (!controller.startSubmission()) {
        keepGuard = false;
        return;
      }

      SubmissionOutcome outcome;
      try {
        final resp = await _service.cancelLaundry(
          id: recordId,
          remarks: 'Cancelled from LPU ReTouch',
        );
        outcome = classifyLaundryCancelResponse(resp);
      } catch (error) {
        outcome = classifyCampusSubmissionError(
          error,
          rejectionFallback: CampusSubmissionMessages.laundryCancelRejection,
          uncertainMessage: CampusSubmissionMessages.laundryCancelUncertain,
          preDispatchMessage: CampusSubmissionMessages.signInAgain,
        );
      }

      controller.complete(outcome);
      keepGuard = false;
      if (!mounted) return;

      if (outcome.isSuccess) {
        _snack(outcome.message);
        try {
          await _load(forceRefresh: true);
        } catch (_) {
          if (mounted) _snack(CampusSubmissionMessages.listRefreshFailed);
        }
      } else if (outcome.isUncertain) {
        _snack(
          outcome.message,
          action: SnackBarAction(
            label: 'Check laundry',
            onPressed: () => _checkLaundryHistory(),
          ),
        );
      } else {
        _snack(outcome.message);
      }
    } finally {
      if (keepGuard &&
          !controller.isDisposed &&
          controller.isBusy) {
        controller.complete(const SubmissionOutcome.uncertain(
            CampusSubmissionMessages.laundryCancelUncertain));
      }
    }
  }

  Future<void> _checkLaundryHistory() async {
    try {
      final rows = await _service.fetchLaundryRecords(forceRefresh: true);
      if (!mounted) return;
      _loadGeneration++;
      setState(() {
        _laundryRecords = rows;
        _loading = false;
        _error = null;
      });
      _snack('Laundry history refreshed.');
    } catch (_) {
      if (!mounted) return;
      _snack('Could not refresh laundry history. Please try again.');
    }
  }

  Future<void> _openNewLaundry() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NewLaundrySheet(
        items: _laundryItems,
        onRecordsRefreshed: (records) {
          if (!mounted) return;
          _loadGeneration++;
          setState(() {
            _laundryRecords = records;
            _loading = false;
            _error = null;
          });
        },
      ),
    );
    if (ok == true) {
      await _load(forceRefresh: true);
    }
  }

  Future<void> _load({bool forceRefresh = false}) async {
    final generation = ++_loadGeneration;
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
        } catch (e) {
          debugPrint('[MESS_LAUNDRY] partial failure: ${e.runtimeType}');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchMeals(forceRefresh: forceRefresh)),
        safe(() => _service.fetchMessHistory(forceRefresh: forceRefresh)),
        safe(() => _service.fetchLaundryItems(forceRefresh: forceRefresh)),
        safe(() => _service.fetchLaundryRecords(forceRefresh: forceRefresh)),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _meals = (r[0] as List<Map<String, dynamic>>?) ?? _meals;
        _messLog = (r[1] as List<Map<String, dynamic>>?) ?? _messLog;
        _laundryItems = (r[2] as List<Map<String, dynamic>>?) ?? _laundryItems;
        _laundryRecords = (r[3] as List<LaundryRecord>?) ?? _laundryRecords;
        _loading = false;
        if (r.every((x) => x == null)) {
          _error = 'Could not load mess / laundry data.';
        }
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = 'Could not load mess / laundry data.';
        _loading = false;
      });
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
      ListenableBuilder(
        listenable: _messController,
        builder: (context, _) {
          final busy = _messController.isBusy;
          return RecordCard(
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
                        onSelected: busy
                            ? null
                            : (_) => setState(() => _mealName = m),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messNameCtrl,
                        decoration: const InputDecoration(
                            hintText: 'Mess name / QR value', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: busy ? null : _submitMessScan,
                      child: busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Submit'),
                    ),
                  ],
                ),
                if (_messResult != null) ...[
                  const SizedBox(height: 8),
                  Text(_messResult!,
                      style: AppTextStyles.caption
                          .copyWith(color: AppColors.textPrimary)),
                ],
              ],
            ),
          );
        },
      ),
      const RecordSectionTitle('Mess History'),
      if (_messLog.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('No mess history.', style: AppTextStyles.caption),
        )
      else
        for (final m in _messLog) RecordCard(child: DynamicFields(data: m)),
      const RecordSectionTitle('Meals'),
      if (_meals.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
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
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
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
                        style: AppTextStyles.subhead
                            .copyWith(fontWeight: FontWeight.w800),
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
                    if (r.totalItems.isNotEmpty)
                      InfoChip('Clothes : ${r.totalItems}'),
                    if (r.laundryDate.isNotEmpty)
                      InfoChip('Laundry Date : ${r.laundryDate}',
                          color: AppColors.primaryBlue),
                    if (r.tokenNo.isNotEmpty)
                      InfoChip('Token No : ${r.tokenNo}',
                          color: AppColors.warning),
                  ],
                ),
                DynamicFields(
                  data: r.raw,
                  excludeKeys: const {
                    'name',
                    'Name',
                    'hostel',
                    'Hostel',
                    'totalItems',
                    'TotalItems',
                    'laundryDate',
                    'LaundryDate',
                    'tokenNo',
                    'TokenNo',
                    'status',
                    'Status',
                  },
                ),
                _buildLaundryCancelAction(r),
              ],
            ),
          ),
      const RecordSectionTitle('Laundry Items'),
      if (_laundryItems.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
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

  Widget _buildLaundryCancelAction(LaundryRecord r) {
    final id = laundryRecordId(r.raw);
    if (id == null) return const SizedBox.shrink();
    final controller = _laundryCancelControllerFor(id);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final busy = controller.isBusy;
        return Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: busy ? null : () => _cancelLaundry(r),
            child: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Cancel laundry'),
          ),
        );
      },
    );
  }
}

enum _MessRescanAction { cancel, check, scanAnyway }

enum _UncertainLaundryCancelAction {
  cancel,
  confirm,
  check,
  cancelAnyway,
}

/// New laundry request — POST /api/Vendor/SaveLaundry body
/// `{deviceId, items: [{itemId, itemCount}]}` (`7320.…js`).
class _NewLaundrySheet extends StatefulWidget {
  final List<Map<String, dynamic>> items;
  final ValueChanged<List<LaundryRecord>>? onRecordsRefreshed;
  const _NewLaundrySheet({
    required this.items,
    this.onRecordsRefreshed,
  });

  @override
  State<_NewLaundrySheet> createState() => _NewLaundrySheetState();
}

class _NewLaundrySheetState extends State<_NewLaundrySheet> {
  final CampusService _service = CampusService();
  final SubmissionController _controller = SubmissionController();
  final Map<String, TextEditingController> _controllers = {};
  String? _error;
  String? _historyNote;
  bool _historyChecking = false;

  static String _idOf(Map<String, dynamic> m) {
    for (final k in ['id', 'Id', 'ID', 'itemId', 'ItemId']) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  static String _labelOf(Map<String, dynamic> m) {
    for (final k in [
      'name',
      'Name',
      'itemName',
      'ItemName',
      'description',
      'Description'
    ]) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return 'Item ${_idOf(m)}';
  }

  @override
  void dispose() {
    _controller.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _checkLaundryHistory() async {
    if (_historyChecking) return;
    setState(() {
      _historyChecking = true;
      _historyNote = null;
    });
    try {
      final rows = await _service.fetchLaundryRecords(forceRefresh: true);
      if (!mounted) return;
      widget.onRecordsRefreshed?.call(rows);
      setState(() {
        _historyNote =
            'Laundry history refreshed. Review it before submitting again.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _historyNote = 'Could not refresh laundry history. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _historyChecking = false);
      }
    }
  }

  Future<void> _submit() async {
    final priorUncertain = _controller.outcome?.isUncertain ?? false;
    if (!_controller.beginValidation()) return;
    var keepGuard = true;

    // Snapshot all current quantity inputs before validation/dispatch.
    final rawQuantities = <String, String>{
      for (final entry in _controllers.entries) entry.key: entry.value.text,
    };
    final built = buildLaundryItems(rawQuantities);

    try {
      if (built.error != null) {
        setState(() => _error = built.error);
        _controller.cancelValidation();
        keepGuard = false;
        return;
      }
      final items = built.items;

      if (priorUncertain) {
        final action = await showDialog<_UncertainLaundryCreateAction>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Previous laundry request unconfirmed'),
            content: const Text(
              'The previous laundry request was not confirmed. Submitting again may create a duplicate request.',
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, _UncertainLaundryCreateAction.cancel),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, _UncertainLaundryCreateAction.check),
                child: const Text('Check laundry history'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(
                    ctx, _UncertainLaundryCreateAction.submitAnyway),
                child: const Text('Submit anyway'),
              ),
            ],
          ),
        );
        if (action == null ||
            action == _UncertainLaundryCreateAction.cancel) {
          _controller.cancelValidation();
          keepGuard = false;
          return;
        }
        if (action == _UncertainLaundryCreateAction.check) {
          await _checkLaundryHistory();
          _controller.cancelValidation();
          keepGuard = false;
          return;
        }
      }

      if (!_controller.startSubmission()) {
        keepGuard = false;
        return;
      }
      setState(() {
        _error = null;
        _historyNote = null;
      });

      SubmissionOutcome outcome;
      try {
        final deviceId = await ApiClient().deviceId;
        if (!mounted) {
          if (!_controller.isDisposed) {
            _controller.complete(const SubmissionOutcome.uncertain(
                CampusSubmissionMessages.laundryUncertain));
          }
          keepGuard = false;
          return;
        }
        final resp = await _service.saveLaundry(
          deviceId: deviceId,
          items: items,
        );
        outcome = classifyLaundrySaveResponse(resp);
      } catch (error) {
        outcome = classifyCampusSubmissionError(
          error,
          rejectionFallback: CampusSubmissionMessages.laundryRejection,
          uncertainMessage: CampusSubmissionMessages.laundryUncertain,
          preDispatchMessage: CampusSubmissionMessages.signInAgain,
        );
      }

      _controller.complete(outcome);
      keepGuard = false;
      if (!mounted) return;

      if (outcome.isSuccess) {
        _showRootSnack(outcome.message);
        Navigator.pop(context, true);
        return;
      }
      setState(() {
        _error = outcome.message;
        _historyNote = null;
      });
    } finally {
      if (keepGuard &&
          !_controller.isDisposed &&
          _controller.isBusy) {
        _controller.complete(const SubmissionOutcome.uncertain(
            CampusSubmissionMessages.laundryUncertain));
      }
    }
  }

  void _showRootSnack(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final busy = _controller.isBusy || _historyChecking;
            final lastUncertain = _controller.outcome?.isUncertain ?? false;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('New Laundry',
                    style: AppTextStyles.headline.copyWith(fontSize: 17)),
                const SizedBox(height: 10),
                Expanded(
                  child: widget.items.isEmpty
                      ? Center(
                          child: Text('No laundry items available.',
                              style: AppTextStyles.body
                                  .copyWith(color: AppColors.textTertiary)),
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
                                          style: AppTextStyles.body
                                              .copyWith(fontSize: 14)),
                                    ),
                                    SizedBox(
                                      width: 80,
                                      child: TextField(
                                        controller:
                                            _controllers.putIfAbsent(
                                                _idOf(item),
                                                () => TextEditingController()),
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                            hintText: 'Qty', isDense: true),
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
                    child: Text(_error!,
                        style: AppTextStyles.caption
                            .copyWith(color: AppColors.error)),
                  ),
                if (_historyNote != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_historyNote!,
                        style: AppTextStyles.caption),
                  ),
                if (lastUncertain || _historyNote != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: busy ? null : _checkLaundryHistory,
                      icon: const Icon(Icons.history_rounded, size: 16),
                      label: const Text('Check laundry history'),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: busy ? null : _submit,
                    child: _controller.isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Text('Submit Laundry',
                            style: AppTextStyles.buttonLabel
                                .copyWith(color: Colors.white)),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

enum _UncertainLaundryCreateAction {
  cancel,
  check,
  submitAnyway,
}
