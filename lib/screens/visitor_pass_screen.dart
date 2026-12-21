import 'package:flutter/material.dart';

import '../core/submission/campus/campus_submission_support.dart';
import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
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
  final String _loginType = 'S';
  int _loadGeneration = 0;
  int _categoryRequestId = 0;
  final Map<String, SubmissionController> _cancelControllers = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in _cancelControllers.values) {
      controller.dispose();
    }
    _cancelControllers.clear();
    super.dispose();
  }

  SubmissionController _cancelControllerFor(String id) {
    return _cancelControllers.putIfAbsent(id, SubmissionController.new);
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
          debugPrint('[VISITOR] partial failure: ${e.runtimeType}');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchVisitorPasses(forceRefresh: forceRefresh)),
        safe(() => _service.fetchVisitorCategories(loginType: _loginType)),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _passes = (r[0] as List<VisitorPassRow>?) ?? _passes;
        _categories =
            (r[1] as List<Map<String, dynamic>>?) ?? _categories;
        _loading = false;
        if (r[0] == null && r[1] == null) {
          _error = 'Could not load visitor pass data.';
        }
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = 'Could not load visitor pass data.';
        _loading = false;
      });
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
      _categoryRequestId++;
      setState(() {
        _selectedCategoryId = null;
        _subCategories = const [];
        _subLoading = false;
      });
      return;
    }
    final requestId = ++_categoryRequestId;
    setState(() {
      _selectedCategoryId = id;
      _subLoading = true;
      _subCategories = const [];
    });
    try {
      final subs = await _service.fetchVisitorSubCategories(id);
      if (!mounted || requestId != _categoryRequestId) return;
      setState(() {
        _subCategories = subs;
        _subLoading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _categoryRequestId) return;
      setState(() => _subLoading = false);
      _snack('Could not load sub-categories. Please try again.');
    }
  }

  Future<void> _cancel(VisitorPassRow p) async {
    final id = visitorPassRecordId(p.raw);
    if (id == null) {
      _snack('No visitor pass id on this record.');
      return;
    }
    if (isVisitorPassCancelled(p.raw)) {
      _snack('This gate pass is already cancelled.');
      return;
    }
    final controller = _cancelControllerFor(id);
    final priorUncertain = controller.outcome?.isUncertain ?? false;
    if (!controller.beginValidation()) return;

    final recordId = id;
    final label = p.gatePassNo;
    var keepGuard = true;
    try {
      final _UncertainVisitorAction? choice = await showDialog<_UncertainVisitorAction>(
        context: context,
        builder: (ctx) {
          if (priorUncertain) {
            return AlertDialog(
              title: const Text('Previous cancellation unconfirmed'),
              content: Text(
                'The previous cancellation for gate pass $label was not confirmed. Cancelling again may send a duplicate request.',
              ),
              actions: [
                TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, _UncertainVisitorAction.cancel),
                  child: const Text('No'),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, _UncertainVisitorAction.check),
                  child: const Text('Check gate passes'),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, _UncertainVisitorAction.cancelAnyway),
                  child: const Text('Cancel anyway'),
                ),
              ],
            );
          }
          return AlertDialog(
            title: const Text('Cancel gate pass?'),
            content: Text('Gate pass $label will be cancelled.'),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, _UncertainVisitorAction.cancel),
                child: const Text('No'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, _UncertainVisitorAction.confirm),
                child: const Text('Yes'),
              ),
            ],
          );
        },
      );

      if (choice == null || choice == _UncertainVisitorAction.cancel) {
        controller.cancelValidation();
        keepGuard = false;
        return;
      }
      if (choice == _UncertainVisitorAction.check) {
        controller.cancelValidation();
        keepGuard = false;
        await _checkCancellationStatus(recordId);
        return;
      }
      if (priorUncertain && choice != _UncertainVisitorAction.cancelAnyway) {
        controller.cancelValidation();
        keepGuard = false;
        return;
      }
      if (!priorUncertain && choice != _UncertainVisitorAction.confirm) {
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
        final token = await ApiClient().token;
        final userId = await ApiClient().userId;
        if (!mounted) {
          keepGuard = false;
          return;
        }
        if (token.isEmpty || userId.isEmpty) {
          outcome = classifyCampusSubmissionError(
            kCampusNotLoggedInError,
            rejectionFallback: CampusSubmissionMessages.visitorCancelRejection,
            uncertainMessage: CampusSubmissionMessages.visitorCancelUncertain,
            preDispatchMessage: CampusSubmissionMessages.signInAgain,
          );
        } else {
          final resp = await _service.cancelVisitorPass(recordId);
          outcome = classifyVisitorPassCancellationResponse(resp);
        }
      } catch (error) {
        outcome = classifyCampusSubmissionError(
          error,
          rejectionFallback: CampusSubmissionMessages.visitorCancelRejection,
          uncertainMessage: CampusSubmissionMessages.visitorCancelUncertain,
          preDispatchMessage: CampusSubmissionMessages.signInAgain,
        );
      }

      controller.complete(outcome);
      keepGuard = false;
      if (!mounted) return;

      if (outcome.isSuccess) {
        _snack(outcome.message);
        await _load(forceRefresh: true);
      } else if (outcome.isUncertain) {
        _snack(
          outcome.message,
          action: SnackBarAction(
            label: 'Check gate passes',
            onPressed: () => _checkCancellationStatus(recordId),
          ),
        );
      } else {
        _snack(outcome.message);
      }
    } finally {
      if (keepGuard &&
          !controller.isDisposed &&
          controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(
              CampusSubmissionMessages.visitorCancelUncertain),
        );
      }
    }
  }

  Future<void> _checkCancellationStatus(String id) async {
    try {
      final rows = await _service.fetchVisitorPasses(forceRefresh: true);
      if (!mounted) return;
      _loadGeneration++;
      setState(() {
        _passes = rows;
        _loading = false;
        _error = null;
      });
      final matches = rows.where(
        (p) => visitorPassRecordId(p.raw) == id,
      );
      if (matches.isNotEmpty &&
          isVisitorPassCancelled(matches.first.raw)) {
        _snack(CampusSubmissionMessages.visitorCancelled);
      } else if (matches.isNotEmpty) {
        _snack('Cancellation is not reflected in gate pass history yet.');
      } else {
        _snack('Gate pass was not found in history. Please refresh and check again.');
      }
    } catch (_) {
      if (!mounted) return;
      _snack('Could not check gate passes. Please try again.');
    }
  }

  Future<void> _openNewPass() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NewGatePassSheet(
        categories: _categories,
        onPassesRefreshed: (rows) {
          if (!mounted) return;
          _loadGeneration++;
          setState(() {
            _passes = rows;
            _loading = false;
            _error = null;
          });
        },
      ),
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
                style: AppTextStyles.body
                    .copyWith(color: AppColors.textTertiary)),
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
                        style: AppTextStyles.subhead
                            .copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (p.isCancelled.isNotEmpty)
                      InfoChip('Cancelled: ${p.isCancelled}',
                          color: AppColors.error),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (p.name.isNotEmpty) InfoChip('Name : ${p.name}'),
                    if (p.numberOfPersons.isNotEmpty)
                      InfoChip('Persons : ${p.numberOfPersons}'),
                    if (p.scheduledDate.isNotEmpty)
                      InfoChip('Date : ${p.scheduledDate}',
                          color: AppColors.primaryBlue),
                    if (p.scheduledTime.isNotEmpty)
                      InfoChip('Time : ${p.scheduledTime}'),
                    if (p.purposeOfVisit.isNotEmpty)
                      InfoChip('Purpose : ${p.purposeOfVisit}'),
                    if (p.phone.isNotEmpty) InfoChip('Phone : ${p.phone}'),
                    if (p.vehicleType.isNotEmpty)
                      InfoChip('Vehicle : ${p.vehicleType}'),
                    if (p.vehicleNo.isNotEmpty)
                      InfoChip('Vehicle No : ${p.vehicleNo}'),
                    if (p.address.isNotEmpty) InfoChip('Address : ${p.address}'),
                    if (p.earlierVisit.isNotEmpty)
                      InfoChip('Earlier Visit : ${p.earlierVisit}'),
                    if (p.dateTimeOut.isNotEmpty)
                      InfoChip('Out : ${p.dateTimeOut}',
                          color: AppColors.warning),
                  ],
                ),
                DynamicFields(
                  data: p.raw,
                  excludeKeys: const {
                    'GatePassNo',
                    'ScheduledDate',
                    'Name',
                    'NumberOfPersons',
                    'Address',
                    'Phone',
                    'EarlierVisit',
                    'VehicleType',
                    'VehicleNo',
                    'PurposeOfVisit',
                    'ScheduledTime',
                    'DatetimeOut',
                    'IsCancelled',
                    'CategoryName',
                    'Hostel',
                    'room',
                  },
                ),
                if (!isVisitorPassCancelled(p.raw))
                  _buildCancelAction(p),
              ],
            ),
          ),
      const RecordSectionTitle('Categories'),
      if (_categories.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('No categories.', style: AppTextStyles.caption),
        )
      else
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final c in _categories)
              ChoiceChip(
                label: Text(
                    (c['CategoryName'] ?? c['Name'] ?? 'Category').toString()),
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
          const Text('No sub-categories.', style: AppTextStyles.caption)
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

  Widget _buildCancelAction(VisitorPassRow p) {
    final id = visitorPassRecordId(p.raw);
    if (id == null) return const SizedBox.shrink();
    final controller = _cancelControllerFor(id);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final busy = controller.isBusy;
        return Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: busy ? null : () => _cancel(p),
            child: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Cancel pass'),
          ),
        );
      },
    );
  }
}

enum _UncertainVisitorAction {
  cancel,
  confirm,
  check,
  cancelAnyway,
}

/// Create visitor gate pass — body mirrors the official `gatepassdata` object
/// (`3437.…js`): {AccessToken, deviceId, LoginID, ScheduledDate, VisitorName,
/// VisitorAddress, VisitorPhone, VehicleType, VehicleNo, PurposeVisit,
/// ScheduledTime, ToWhomVisit, EarlierVisit, VehicleModel, NumberOfPersons,
/// SubCategoryId, MiscCategoryDetail, MiscSubCategoryDetail, VisitorEmail,
/// UserType, ValidUpTo, IsGuestRoom, GuestRoomDetail}.
class _NewGatePassSheet extends StatefulWidget {
  final List<Map<String, dynamic>> categories;
  final ValueChanged<List<VisitorPassRow>>? onPassesRefreshed;
  const _NewGatePassSheet({
    required this.categories,
    this.onPassesRefreshed,
  });

  @override
  State<_NewGatePassSheet> createState() => _NewGatePassSheetState();
}

class _NewGatePassSheetState extends State<_NewGatePassSheet> {
  final CampusService _service = CampusService();
  final ApiClient _api = ApiClient();
  final SubmissionController _controller = SubmissionController();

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
  String? _error;
  String? _historyNote;
  bool _historyChecking = false;
  List<Map<String, dynamic>> _subs = const [];
  bool _subsLoading = false;
  int _subsRequestId = 0;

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
    _controller.dispose();
    for (final c in [
      _name,
      _address,
      _phone,
      _email,
      _vehicleNo,
      _vehicleModel,
      _purpose,
      _toWhom,
      _earlierVisit,
      _persons,
      _miscCat,
      _miscSub,
      _guestRoom,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _selectCategory(String? id) async {
    if (id == null) return;
    final requestId = ++_subsRequestId;
    setState(() {
      _categoryId = id;
      _subCategoryId = null;
      _subs = const [];
      _subsLoading = true;
    });
    try {
      final subs = await _service.fetchVisitorSubCategories(id);
      if (!mounted || requestId != _subsRequestId) return;
      setState(() {
        _subs = subs;
        _subsLoading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _subsRequestId) return;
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
    final picked =
        await showTimePicker(context: context, initialTime: _scheduledTime);
    if (picked != null && mounted) {
      setState(() => _scheduledTime = picked);
    }
  }

  Future<void> _checkPasses() async {
    if (_historyChecking) return;
    setState(() {
      _historyChecking = true;
      _historyNote = null;
    });
    try {
      final rows = await _service.fetchVisitorPasses(forceRefresh: true);
      if (!mounted) return;
      widget.onPassesRefreshed?.call(rows);
      setState(() {
        _historyNote =
            'Gate pass history refreshed. Review My Gate Passes before submitting again.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _historyNote = 'Could not check gate passes. Please try again.';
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

    final name = _name.text.trim();
    final address = _address.text.trim();
    final phone = _phone.text.trim();
    final email = _email.text.trim();
    final vehicleNo = _vehicleNo.text.trim();
    final vehicleModel = _vehicleModel.text.trim();
    final purpose = _purpose.text.trim();
    final toWhom = _toWhom.text.trim();
    final earlierVisit = _earlierVisit.text.trim();
    final persons = _persons.text.trim();
    final miscCat = _miscCat.text.trim();
    final miscSub = _miscSub.text.trim();
    final guestRoom = _guestRoom.text.trim();
    final subCategoryId = _subCategoryId;
    final vehicleType = _vehicleType ?? '';
    final scheduledDate = _date(_scheduledDate);
    final validUpTo = _date(_validUpTo);
    final time =
        '${_scheduledTime.hour.toString().padLeft(2, '0')}:${_scheduledTime.minute.toString().padLeft(2, '0')}';
    final isGuestRoom = _isGuestRoom;

    try {
      if (name.isEmpty || phone.isEmpty) {
        setState(() => _error = 'Visitor name and phone are required.');
        _controller.cancelValidation();
        keepGuard = false;
        return;
      }
      if (subCategoryId == null || subCategoryId.isEmpty) {
        setState(() => _error = 'Select category and sub-category.');
        _controller.cancelValidation();
        keepGuard = false;
        return;
      }
      if (purpose.isEmpty) {
        setState(() => _error = 'Purpose of visit is required.');
        _controller.cancelValidation();
        keepGuard = false;
        return;
      }

      if (priorUncertain) {
        final action = await showDialog<_UncertainVisitorCreateAction>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Previous gate pass unconfirmed'),
            content: const Text(
              'The previous gate pass request was not confirmed. Submitting again may create a duplicate request.',
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, _UncertainVisitorCreateAction.cancel),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, _UncertainVisitorCreateAction.check),
                child: const Text('Check gate passes'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(
                    ctx, _UncertainVisitorCreateAction.submitAnyway),
                child: const Text('Submit anyway'),
              ),
            ],
          ),
        );
        if (action == null ||
            action == _UncertainVisitorCreateAction.cancel) {
          _controller.cancelValidation();
          keepGuard = false;
          return;
        }
        if (action == _UncertainVisitorCreateAction.check) {
          await _checkPasses();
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
        final token = await AuthService().fetchBearerToken() ?? '';
        final deviceId = await _api.deviceId;
        final userId = await _api.userId;
        if (!mounted) {
          if (!_controller.isDisposed) {
            _controller.complete(const SubmissionOutcome.uncertain(
                CampusSubmissionMessages.visitorUncertain));
          }
          keepGuard = false;
          return;
        }
        if (token.isEmpty) {
          throw const ApiException(
            'Could not obtain mobile API token',
            statusCode: 401,
            isSessionExpired: true,
            failureKind: ApiFailureKind.unauthorized,
          );
        }
        if (userId.isEmpty) {
          throw kCampusNotLoggedInError;
        }
        final body = <String, dynamic>{
          'AccessToken': token,
          'deviceId': deviceId,
          'LoginID': userId,
          'ScheduledDate': scheduledDate,
          'VisitorName': name,
          'VisitorAddress': address,
          'VisitorPhone': phone,
          'VehicleType': vehicleType,
          'VehicleNo': vehicleNo,
          'PurposeVisit': purpose,
          'ScheduledTime': time,
          'ToWhomVisit': toWhom,
          'EarlierVisit': earlierVisit,
          'VehicleModel': vehicleModel,
          'NumberOfPersons': persons,
          'SubCategoryId': subCategoryId,
          'MiscCategoryDetail': miscCat,
          'MiscSubCategoryDetail': miscSub,
          'VisitorEmail': email,
          'UserType': 'S',
          'ValidUpTo': validUpTo,
          'IsGuestRoom': isGuestRoom ? 'Yes' : 'No',
          'GuestRoomDetail': guestRoom,
        };
        final resp = await _service.saveVisitorPass(body);
        outcome = classifyVisitorPassCreationResponse(resp);
      } catch (error) {
        outcome = classifyCampusSubmissionError(
          error,
          rejectionFallback: CampusSubmissionMessages.visitorRejection,
          uncertainMessage: CampusSubmissionMessages.visitorUncertain,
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
      if (outcome.isUncertain) {
        _showRootSnack(outcome.message);
      }
    } finally {
      if (keepGuard &&
          !_controller.isDisposed &&
          _controller.isBusy) {
        _controller.complete(const SubmissionOutcome.uncertain(
            CampusSubmissionMessages.visitorUncertain));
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

  Widget _field(TextEditingController c, String hint,
      {int maxLines = 1, TextInputType? kb}) {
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
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final busy = _controller.isBusy || _historyChecking;
            final lastUncertain = _controller.outcome?.isUncertain ?? false;
            return ListView(
              children: [
                Text('New Visitor Gate Pass',
                    style: AppTextStyles.headline.copyWith(fontSize: 17)),
                const SizedBox(height: 12),
                const Text('Category', style: AppTextStyles.caption),
                DropdownButtonFormField<String>(
                  initialValue: _categoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(isDense: true),
                  items: [
                    for (final c in widget.categories)
                      DropdownMenuItem(
                        value: _idOf(c),
                        child: Text(
                            (c['CategoryName'] ?? c['Name'] ?? 'Category')
                                .toString(),
                            overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: busy ? null : _selectCategory,
                ),
                const SizedBox(height: 10),
                const Text('Sub Category', style: AppTextStyles.caption),
                if (_subsLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (_subs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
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
                          child: Text(
                              (sc['SubCategoryName'] ??
                                      sc['Name'] ??
                                      sc['SubCategory'] ??
                                      'Sub category')
                                  .toString(),
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (v) => setState(() => _subCategoryId = v),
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
                          for (final v in _vehicleTypes)
                            DropdownMenuItem(value: v, child: Text(v)),
                        ],
                        onChanged: busy
                            ? null
                            : (v) => setState(() => _vehicleType = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _field(_vehicleNo, 'Vehicle No'),
                _field(_vehicleModel, 'Vehicle Model'),
                _field(_purpose, 'Purpose of Visit', maxLines: 2),
                _field(_toWhom, 'To Whom Visit'),
                _field(_persons, 'Number of Persons',
                    kb: TextInputType.number),
                _field(_earlierVisit, 'Earlier Visit'),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => _pickDate(validUpTo: false),
                        icon: const Icon(Icons.calendar_today_rounded, size: 16),
                        label: Text('Date: ${_date(_scheduledDate)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : _pickTime,
                        icon: const Icon(Icons.schedule_rounded, size: 16),
                        label: Text(
                            'Time: ${_scheduledTime.format(context)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => _pickDate(validUpTo: true),
                  icon: const Icon(Icons.event_available_rounded, size: 16),
                  label: Text('Valid Up To: ${_date(_validUpTo)}'),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text('Is Guest Room',
                      style: AppTextStyles.body.copyWith(fontSize: 14)),
                  value: _isGuestRoom,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => _isGuestRoom = v),
                ),
                if (_isGuestRoom) _field(_guestRoom, 'Guest Room Detail'),
                _field(_miscCat, 'Misc Category Detail'),
                _field(_miscSub, 'Misc Sub Category Detail'),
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
                      onPressed: busy ? null : _checkPasses,
                      icon: const Icon(Icons.history_rounded, size: 16),
                      label: const Text('Check gate passes'),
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
                        : Text('Submit Request',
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

enum _UncertainVisitorCreateAction {
  cancel,
  check,
  submitAnyway,
}
