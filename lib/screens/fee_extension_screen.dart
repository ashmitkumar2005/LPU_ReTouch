import 'package:flutter/material.dart';

import '../core/submission/finance/finance_safety.dart';
import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/fee_models.dart';
import '../models/model_utils.dart';
import '../services/api_client.dart';
import '../services/fee_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/sub_page_scaffold.dart';

enum _ExtensionUncertainAction { cancel, checkRecords, continueAnyway }

/// Fee date extension — mobileapi `/api/FeeExt/*` (Bearer NToken):
///  - GetFeeExtensionCategory → `[{id, name}]`
///  - GetFeeBalance/{regNo} → fee-head balances
///  - GetFeeSchedule/{regNo} → schedule rows
///  - GetFeeDateExtensionRecord/{regNo} → previous requests
///  - GetFeeExtensionStudentDetails/{regNo} → student + fee heads
///  - GetFeeDateExtensionPopup
///  - SaveStudentFeeExtension (POST)
///  - UpdateStudentFeeExtensionConsent (POST)
class FeeExtensionScreen extends StatefulWidget {
  const FeeExtensionScreen({super.key});

  @override
  State<FeeExtensionScreen> createState() => _FeeExtensionScreenState();
}

class _FeeExtensionScreenState extends State<FeeExtensionScreen> {
  final FeeService _service = FeeService();
  final TextEditingController _regNoCtrl = TextEditingController();
  final TextEditingController _reasonCtrl = TextEditingController();

  final SubmissionController _submitController = SubmissionController();
  final SubmissionController _consentController = SubmissionController();

  bool _loading = true;
  bool _searching = false;
  String? _error;

  List<FeeExtensionCategory> _categories = const [];
  dynamic _popup;
  FeeExtStudentDetails? _details;
  List<FeeExtBalanceRow> _balances = const [];
  List<FeeExtScheduleRow> _schedule = const [];
  List<FeeExtRecordRow> _records = const [];

  String? _categoryId;
  int _feeIndex = 0;
  DateTime _feeExtDate = DateTime.now();
  String? _lastMessage;
  SubmissionOutcomeKind? _lastKind;
  String? _pendingConsentId;

  final Set<String> _submittedExtensionKeys = {};
  final Set<String> _confirmedConsentIds = {};
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    _submitController.addListener(_onControllerChanged);
    _consentController.addListener(_onControllerChanged);
    _init();
  }

  @override
  void dispose() {
    _submitController.removeListener(_onControllerChanged);
    _consentController.removeListener(_onControllerChanged);
    _submitController.dispose();
    _consentController.dispose();
    _regNoCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  static String _fmtDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _init() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final userId = await ApiClient().userId;
      if (_regNoCtrl.text.trim().isEmpty) {
        _regNoCtrl.text = userId;
      }

      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (_) {
          return null;
        }
      }

      final results = await Future.wait<dynamic>([
        safe(() => _service.fetchFeeExtensionCategories()),
        safe(() => _service.fetchFeeExtensionPopup()),
      ]);
      final cats = (results[0] as List<FeeExtensionCategory>?) ?? const <FeeExtensionCategory>[];

      if (!mounted) return;
      setState(() {
        _categories = cats;
        _popup = results[1];
        if (_categoryId == null && cats.isNotEmpty) _categoryId = cats.first.id;
        _loading = false;
      });

      await _search(_regNoCtrl.text.trim());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load fee extension data. Please try again.';
        _loading = false;
      });
    }
  }

  Future<bool> _search(String regNo) async {
    final reg = regNo.trim();
    if (reg.isEmpty) return false;
    final generation = ++_searchGeneration;
    if (mounted) setState(() { _searching = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (_) {
          return null;
        }
      }

      final results = await Future.wait<dynamic>([
        safe(() => _service.fetchFeeExtensionStudentDetails(reg)),
        safe(() => _service.fetchFeeExtensionBalance(reg)),
        safe(() => _service.fetchFeeExtensionSchedule(reg)),
        safe(() => _service.fetchFeeExtensionRecords(reg)),
      ]);

      if (!mounted || generation != _searchGeneration) return false;
      final anySuccess = results.any((r) => r != null);
      setState(() {
        if (results[0] != null) _details = results[0] as FeeExtStudentDetails?;
        if (results[1] != null) {
          _balances = (results[1] as List<FeeExtBalanceRow>?) ?? const [];
        }
        if (results[2] != null) {
          _schedule = (results[2] as List<FeeExtScheduleRow>?) ?? const [];
        }
        if (results[3] != null) {
          _records = (results[3] as List<FeeExtRecordRow>?) ?? const [];
        }
        if (_feeIndex >= _balances.length) _feeIndex = 0;
        _searching = false;
      });
      return anySuccess;
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return false;
      setState(() {
        _error = 'Could not load fee extension requests. Please try again.';
        _searching = false;
      });
      return false;
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day);
    final last = first.add(const Duration(days: 15)); // official window: today..+15d
    final initial = _feeExtDate.isBefore(first) ? first : (_feeExtDate.isAfter(last) ? last : _feeExtDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null && mounted) setState(() => _feeExtDate = picked);
  }

  Future<_ExtensionUncertainAction> _showUncertainDialog() async {
    final result = await showDialog<_ExtensionUncertainAction>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Previous submission unconfirmed'),
        content: const Text(
          'Your previous fee extension action could not be verified. Submitting '
          'again may create a duplicate request. Check your fee extension requests '
          'first, or submit anyway.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, _ExtensionUncertainAction.cancel),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, _ExtensionUncertainAction.checkRecords),
            child: const Text('Check requests'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, _ExtensionUncertainAction.continueAnyway),
            child: const Text('Submit anyway'),
          ),
        ],
      ),
    );
    return result ?? _ExtensionUncertainAction.cancel;
  }

  Future<void> _checkRequests(String reg) async {
    final ok = await _search(reg);
    if (!mounted) return;
    _snack(ok
        ? 'Fee extension requests refreshed.'
        : "Couldn't refresh fee extension requests. Please try again later.");
  }

  Future<void> _submit() async {
    if (!mounted) return;
    final controller = _submitController;
    final previous = controller.outcome;
    if (!controller.beginValidation()) return;

    final reg = _regNoCtrl.text.trim();
    final reason = _reasonCtrl.text.trim();
    if (reg.isEmpty) {
      controller.cancelValidation();
      _snack('Enter registration number.');
      return;
    }
    if (_categoryId == null || _categoryId!.isEmpty) {
      controller.cancelValidation();
      _snack('Select a category.');
      return;
    }
    if (_balances.isEmpty) {
      controller.cancelValidation();
      _snack('No fee head / account code available to apply for.');
      return;
    }
    if (_feeIndex >= _balances.length) {
      controller.cancelValidation();
      _snack('Select a valid fee head.');
      return;
    }
    if (reason.isEmpty) {
      controller.cancelValidation();
      _snack('Write your reason.');
      return;
    }

    final head = _balances[_feeIndex];
    final categorySnapshot = _categoryId!;
    final dateSnapshot = _fmtDate(_feeExtDate);
    final feeAccountCodeSnapshot = head.feeAccountCode;
    final termSnapshot = head.term;
    final keySnapshot =
        '$reg|$dateSnapshot|$feeAccountCodeSnapshot|$termSnapshot|$reason|$categorySnapshot';

    if (_submittedExtensionKeys.contains(keySnapshot)) {
      controller.cancelValidation();
      _snack(
        'This fee extension request was already submitted. Check your fee extension requests before submitting again.',
      );
      return;
    }

    if (previous?.isUncertain == true) {
      final action = await _showUncertainDialog();
      if (!mounted) {
        controller.cancelValidation();
        return;
      }
      if (action == _ExtensionUncertainAction.cancel) {
        controller.cancelValidation();
        return;
      }
      if (action == _ExtensionUncertainAction.checkRecords) {
        controller.cancelValidation();
        await _checkRequests(reg);
        return;
      }
    }

    if (!controller.startSubmission()) return;

    SubmissionOutcome outcome;
    try {
      final resp = await _service.submitFeeExtension(
        regNo: reg,
        feeExtDate: dateSnapshot,
        feeAccountCode: feeAccountCodeSnapshot,
        termId: termSnapshot,
        reason: reason,
        category: categorySnapshot,
      );
      outcome = classifyFinanceResponse(
        resp,
        successMessage: kFeeExtensionSuccessMessage,
        rejectionFallback: kFeeExtensionRejectionFallback,
        uncertainMessage: kFeeExtensionUncertainMessage,
      );
    } catch (e) {
      outcome = classifyFinanceError(
        e,
        rejectionFallback: kFeeExtensionRejectionFallback,
        uncertainMessage: kFeeExtensionUncertainMessage,
      );
    }
    if (controller.isBusy) controller.complete(outcome);
    if (!mounted) return;

    setState(() {
      _lastMessage = outcome.message;
      _lastKind = outcome.kind;
    });

    if (!outcome.isSuccess) {
      _snack(outcome.message);
      return;
    }

    _submittedExtensionKeys.add(keySnapshot);
    _snack(outcome.message);

    if (_regNoCtrl.text.trim() == reg) {
      final refreshed = await _search(reg);
      if (!mounted) return;
      if (!refreshed) {
        const partialMessage =
            'Fee extension request submitted successfully, but requests could not be refreshed. Pull to refresh to check the completed stage.';
        setState(() {
          _lastMessage = partialMessage;
          _lastKind = SubmissionOutcomeKind.confirmedSuccess;
        });
        _snack(partialMessage);
      }
    }
  }

  Future<void> _consent(String feeExtensionId) async {
    if (!mounted) return;
    final controller = _consentController;
    final previous = controller.outcome;
    if (!controller.beginValidation()) return;

    final id = feeExtensionId.trim();
    if (id.isEmpty) {
      controller.cancelValidation();
      _snack('No fee extension request is available to confirm.');
      return;
    }
    final eligible =
        _records.any((r) => r.requestId == id && r.approvalStatus.isEmpty);
    if (!eligible) {
      controller.cancelValidation();
      _snack('This fee extension request is no longer awaiting confirmation.');
      return;
    }
    if (_confirmedConsentIds.contains(id)) {
      controller.cancelValidation();
      _snack('This extension request is already confirmed.');
      return;
    }

    final regSnapshot = _regNoCtrl.text.trim();
    if (previous?.isUncertain == true) {
      final action = await _showUncertainDialog();
      if (!mounted) {
        controller.cancelValidation();
        return;
      }
      if (action == _ExtensionUncertainAction.cancel) {
        controller.cancelValidation();
        return;
      }
      if (action == _ExtensionUncertainAction.checkRecords) {
        controller.cancelValidation();
        await _checkRequests(regSnapshot);
        return;
      }
    }

    if (!controller.startSubmission()) return;
    setState(() => _pendingConsentId = id);

    SubmissionOutcome outcome;
    try {
      final resp = await _service.updateFeeExtensionConsent(id);
      outcome = classifyFinanceResponse(
        resp,
        successMessage: kFeeExtensionConsentSuccessMessage,
        rejectionFallback: kFeeExtensionConsentRejectionFallback,
        uncertainMessage: kFeeExtensionConsentUncertainMessage,
      );
    } catch (e) {
      outcome = classifyFinanceError(
        e,
        rejectionFallback: kFeeExtensionConsentRejectionFallback,
        uncertainMessage: kFeeExtensionConsentUncertainMessage,
      );
    }
    if (controller.isBusy) controller.complete(outcome);
    if (!mounted) return;

    setState(() => _pendingConsentId = null);
    _snack(outcome.message);

    if (!outcome.isSuccess) return;

    _confirmedConsentIds.add(id);
    if (_regNoCtrl.text.trim() == regSnapshot) {
      final refreshed = await _search(regSnapshot);
      if (!mounted) return;
      if (!refreshed) {
        _snack(
          '$kFeeExtensionConsentSuccessMessage Requests could not be refreshed; pull to refresh to check the completed stage.',
        );
      }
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

  Color _outcomeColor(SubmissionOutcomeKind? kind) {
    switch (kind) {
      case SubmissionOutcomeKind.confirmedSuccess:
        return AppColors.success;
      case SubmissionOutcomeKind.uncertain:
        return AppColors.warning;
      case SubmissionOutcomeKind.confirmedRejection:
      case SubmissionOutcomeKind.preDispatchFailure:
      case null:
        return AppColors.error;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final submitBusy = _submitController.isBusy;
    final submitSubmitting = _submitController.isSubmitting;
    final consentBusy = _consentController.isBusy;
    Widget body;

    if (_loading) {
      body = ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: List.generate(
          5,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: ShimmerLoading(width: double.infinity, height: 84, borderRadius: AppRadius.lg),
          ),
        ),
      );
    } else if (_error != null) {
      body = Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(_error!),
          onRetry: _init,
        ),
      );
    } else {
      final head = _balances.isNotEmpty ? _balances[_feeIndex] : null;
      body = RefreshIndicator(
        onRefresh: () async {
          await _init();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.dockBuffer + AppSpacing.xl,
          ),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
            if (_popup != null && asMapList(_popup).isNotEmpty)
              _card(
                dark,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Fee Extension Notice', style: AppTextStyles.headline.copyWith(fontSize: 15)),
                    const SizedBox(height: 4),
                    DynamicFields(data: _popup),
                  ],
                ),
              ),

            // ── Registration lookup ─────────────────────────────────
            _card(
              dark,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Student', style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _regNoCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Registration number',
                            isDense: true,
                          ),
                          onSubmitted: _search,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _searching ? null : () => _search(_regNoCtrl.text),
                        child: _searching
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Load'),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            if (_details != null) ...[
              _card(
                dark,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _details!.name.isNotEmpty ? _details!.name : 'Student details',
                      style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (_details!.feeHead.isNotEmpty) InfoChip(_details!.feeHead),
                        if (_details!.term.isNotEmpty) InfoChip('Term ${_details!.term}'),
                        if (_details!.feeAccountCode.isNotEmpty)
                          InfoChip('A/C ${_details!.feeAccountCode}', color: AppColors.primaryBlue),
                      ],
                    ),
                    DynamicFields(
                      data: _details!.raw,
                      excludeKeys: const {'name', 'feeHead', 'term', 'feeAccountCode', 'feeHeads', 'data'},
                    ),
                  ],
                ),
              ),
            ],

            // ── Apply form ──────────────────────────────────────────
            _card(
              dark,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Apply for Fee Extension', style: AppTextStyles.headline.copyWith(fontSize: 15)),
                  const SizedBox(height: AppSpacing.md),

                  Text('Category', style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _categories.any((c) => c.id == _categoryId) ? _categoryId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true),
                    items: [
                      for (final c in _categories)
                        DropdownMenuItem(
                          value: c.id,
                          child: Text(c.name.isNotEmpty ? c.name : c.id, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  Text('Fee Head / Account Code', style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  if (_balances.isEmpty)
                    Text('No fee head available for this registration number.',
                        style: AppTextStyles.caption)
                  else
                    DropdownButtonFormField<int>(
                      initialValue: _feeIndex.clamp(0, _balances.length - 1),
                      isExpanded: true,
                      decoration: const InputDecoration(isDense: true),
                      items: [
                        for (var i = 0; i < _balances.length; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text(
                              '${_balances[i].feeHead} · Term ${_balances[i].term} · ${_balances[i].feeAccountCode}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _feeIndex = v);
                      },
                    ),
                  const SizedBox(height: AppSpacing.md),

                  Text('Extension Date', style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: _pickDate,
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.brandOrangeGlow),
                        const SizedBox(width: 8),
                        Text(_fmtDate(_feeExtDate), style: AppTextStyles.body.copyWith(fontSize: 14)),
                        const Spacer(),
                        const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  Text('Reason', style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _reasonCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Write your reason...',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: submitBusy ? null : _submit,
                      child: submitSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text('Submit', style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
                    ),
                  ),
                  if (_lastMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _lastMessage!,
                      style: AppTextStyles.caption.copyWith(
                        color: _outcomeColor(_lastKind),
                      ),
                    ),
                  ],
                  if (head != null) const SizedBox.shrink(),
                ],
              ),
            ),

            // ── Fee balances ────────────────────────────────────────
            if (_balances.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6, top: 4),
                child: Text('Fee Balance', style: AppTextStyles.title3.copyWith(fontSize: 16)),
              ),
              for (final b in _balances)
                _card(
                  dark,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(b.feeHead, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                          ),
                          if (b.term.isNotEmpty) InfoChip('Term ${b.term}'),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          InfoChip('Debit ${b.debitAmount}'),
                          InfoChip('Credit ${b.creditAmount}', color: AppColors.success),
                          InfoChip('Balance ${b.balanceAmount}', color: AppColors.error),
                          InfoChip('Net ${b.netBalance}', color: AppColors.primaryBlue),
                        ],
                      ),
                      if (b.feeAccountCode.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('Fee Account Code : ${b.feeAccountCode}', style: AppTextStyles.caption),
                        ),
                      DynamicFields(
                        data: b.raw,
                        excludeKeys: const {
                          'feeHead', 'term', 'feeAccountCode', 'debitAmount', 'creditAmount',
                          'creditAmountPer', 'balanceAmount', 'netBalance',
                        },
                      ),
                    ],
                  ),
                ),
            ],

            // ── Fee schedule ────────────────────────────────────────
            if (_schedule.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6, top: 4),
                child: Text('Fee Schedule', style: AppTextStyles.title3.copyWith(fontSize: 16)),
              ),
              for (final s in _schedule)
                _card(
                  dark,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(s.feeHead, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                          ),
                          if (s.termType.isNotEmpty) InfoChip(s.termType),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${s.startDate}  →  ${s.lastDate}', style: AppTextStyles.caption),
                      if (s.lateFeeCharges.isNotEmpty)
                        Text('Late Fee Charges : ${s.lateFeeCharges}',
                            style: AppTextStyles.caption.copyWith(color: AppColors.error)),
                      DynamicFields(
                        data: s.raw,
                        excludeKeys: const {'feeHead', 'startDate', 'lastDate', 'lateFeeCharges', 'termType'},
                      ),
                    ],
                  ),
                ),
            ],

            // ── Previous requests ───────────────────────────────────
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6, top: 4),
              child: Text('Previous Requests', style: AppTextStyles.title3.copyWith(fontSize: 16)),
            ),
            if (_records.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text('No extension requests.',
                      style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
                ),
              )
            else
              for (final r in _records)
                _card(
                  dark,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('${r.feeHead}${r.term.isNotEmpty ? ' · Term ${r.term}' : ''}',
                                style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                          ),
                          if (r.approvalStatus.isNotEmpty) InfoChip(r.approvalStatus),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (r.requestId.isNotEmpty) InfoChip('ID ${r.requestId}'),
                          if (r.category.isNotEmpty) InfoChip(r.category, color: AppColors.primaryBlue),
                          if (r.feeExtensionDate.isNotEmpty)
                            InfoChip('Requested ${r.feeExtensionDate}', color: AppColors.warning),
                          if (r.approvedFeeExtensionDate.isNotEmpty)
                            InfoChip('Approved ${r.approvedFeeExtensionDate}', color: AppColors.success),
                        ],
                      ),
                      DynamicFields(
                        data: r.raw,
                        excludeKeys: const {
                          'requestID', 'requestId', 'feeHead', 'term', 'feeExtensionDate', 'category',
                          'requestBy', 'approvalStatus', 'approvedBy', 'approvedFeeExtensionDate',
                        },
                      ),
                      if (r.requestId.isNotEmpty && r.approvalStatus.isEmpty)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed:
                                consentBusy ? null : () => _consent(r.requestId),
                            child: _pendingConsentId == r.requestId
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Text('Confirm extension'),
                          ),
                        ),
                    ],
                  ),
                ),
          ],
        ),
      );
    }

    return SubPageScaffold(title: 'Fee Extension', child: body);
  }
}

Widget _card(bool dark, Widget child) {
  return Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: NeumorphicSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
      child: child,
    ),
  );
}
