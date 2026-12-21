import 'package:flutter/material.dart';

import '../core/submission/finance/finance_safety.dart';
import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/fee_models.dart';
import '../models/model_utils.dart';
import '../services/auth_service.dart';
import '../services/fee_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/sub_page_scaffold.dart';

enum _UncertainAction { cancel, checkStatus, continueAnyway }

/// Undertaking for pending fee + fee consent.
///
/// Endpoints (mobileapi, Bearer NToken):
///  - `GET  /api/Student/GetFeeBalance` → `{item1: [{balance, lastDate, term}]}`
///  - `POST /api/Student/FeeUndertaking` body `{FeeBalance, Remarks}`
///  - `POST /api/Student/SaveFeeConsent` body `{feePayDate, feeBalance}`
class FeeUndertakingScreen extends StatefulWidget {
  const FeeUndertakingScreen({super.key});

  @override
  State<FeeUndertakingScreen> createState() => _FeeUndertakingScreenState();
}

class _FeeUndertakingScreenState extends State<FeeUndertakingScreen> {
  final FeeService _service = FeeService();
  final AuthService _auth = AuthService();
  final TextEditingController _otherCtrl = TextEditingController();

  final SubmissionController _undertakingController = SubmissionController();
  final SubmissionController _consentController = SubmissionController();

  bool _loading = true;
  String? _error;

  FeeBalanceInfo? _balance;
  Map<String, dynamic> _user = const {};

  String? _remarks;
  bool _agreed = false;
  String? _resultMessage;
  SubmissionOutcomeKind? _resultKind;
  String? _consentMessage;
  SubmissionOutcomeKind? _consentKind;

  final Set<String> _submittedUndertakingKeys = {};
  final Set<String> _confirmedConsentKeys = {};
  int _balanceGeneration = 0;

  /// Exact options from the official undertaking template (`8892.…js`).
  static const List<(String, String)> _reasons = [
    ('paid_but_not_updated', 'Fee paid but not updated'),
    ('scholarship_not_updated', 'Scholarship not updated'),
    ('sports_cultural', 'Sports / Cultural Category'),
    ('term-off', 'Applied for Term off'),
    ('scholarship_cancelled', 'Scholarship cancelled (UMC / Indiscipline case)'),
    ('pep_fee_pending', 'Pep Fee pending only'),
    ('other', 'Any Other Reason'),
  ];

  @override
  void initState() {
    super.initState();
    _undertakingController.addListener(_onControllerChanged);
    _consentController.addListener(_onControllerChanged);
    _load();
  }

  @override
  void dispose() {
    _undertakingController.removeListener(_onControllerChanged);
    _consentController.removeListener(_onControllerChanged);
    _undertakingController.dispose();
    _consentController.dispose();
    _otherCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool forceRefresh = false}) async {
    final generation = ++_balanceGeneration;
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final user = await _auth.getUser() ?? const <String, dynamic>{};
      FeeBalanceInfo? bal;
      try {
        bal = await _service.fetchFeeBalance(forceRefresh: forceRefresh);
      } catch (_) {
        // Balance refresh is read-only; keep the existing local state.
      }
      if (!mounted || generation != _balanceGeneration) return;
      setState(() {
        _user = user;
        _balance = bal;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _balanceGeneration) return;
      setState(() {
        _error = 'Could not load fee details. Please try again.';
        _loading = false;
      });
    }
  }

  /// Best-effort read-only status refresh. Returns false only when the refresh
  /// failed; it never changes a settled submission outcome.
  Future<bool> _refreshBalanceSilent() async {
    final generation = _balanceGeneration;
    try {
      final bal = await _service.fetchFeeBalance(forceRefresh: true);
      if (!mounted || generation != _balanceGeneration) return true;
      if (bal != null) setState(() => _balance = bal);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _checkFeeStatus() async {
    final ok = await _refreshBalanceSilent();
    if (!mounted) return;
    _snack(ok
        ? 'Fee status refreshed.'
        : "Couldn't refresh fee status. Please try again later.");
  }

  String get _studentName => asString(
      _user['StudentName'], asString(_user['Name'], asString(_user['ExtractedName'], 'Student')));
  String get _fatherName =>
      asString(_user['FatherName'], asString(_user['Fathername'], ''));
  String get _regNo => asString(
      _user['RegisterationNumber'], asString(_user['RegistrationNumber'], asString(_user['RegNo'], '')));
  String get _balanceStr => _balance?.balance ?? asString(_user['CurrentBalance'], '0');
  String get _dateStr {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}-${now.month.toString().padLeft(2, '0')}-${now.year}';
  }

  Future<_UncertainAction> _showUncertainDialog() async {
    final result = await showDialog<_UncertainAction>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Previous submission unconfirmed'),
        content: const Text(
          'Your previous fee submission could not be verified. Submitting again may '
          'create a duplicate record. Check your fee status first, or submit anyway.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, _UncertainAction.cancel),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, _UncertainAction.checkStatus),
            child: const Text('Check fee status'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, _UncertainAction.continueAnyway),
            child: const Text('Submit anyway'),
          ),
        ],
      ),
    );
    return result ?? _UncertainAction.cancel;
  }

  Future<bool> _showConsentConfirmation(
    String feePayDate,
    String feeBalance,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm fee payment date'),
        content: Text(
          'Confirm that your pending fee of Rs. $feeBalance will be paid by $feePayDate.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _submit() async {
    if (!mounted) return;
    final controller = _undertakingController;
    final previous = controller.outcome;
    if (!controller.beginValidation()) return;

    final reason = _remarks;
    if (reason == null) {
      controller.cancelValidation();
      _snack('Please select reason for pending fee.');
      return;
    }
    final text = reason == 'other' ? _otherCtrl.text.trim() : reason;
    if (reason == 'other' && text.isEmpty) {
      controller.cancelValidation();
      _snack('Please enter reason for pending fee.');
      return;
    }
    if (!_agreed) {
      controller.cancelValidation();
      _snack('Please confirm that you agree to the undertaking statement.');
      return;
    }

    final balanceSnapshot = _balanceStr;
    final keySnapshot = '$balanceSnapshot|$text';
    if (_submittedUndertakingKeys.contains(keySnapshot)) {
      controller.cancelValidation();
      _snack(
        'This fee undertaking was already submitted. Check your fee status before submitting again.',
      );
      return;
    }

    if (previous?.isUncertain == true) {
      final action = await _showUncertainDialog();
      if (!mounted) {
        controller.cancelValidation();
        return;
      }
      if (action == _UncertainAction.cancel) {
        controller.cancelValidation();
        return;
      }
      if (action == _UncertainAction.checkStatus) {
        controller.cancelValidation();
        await _checkFeeStatus();
        return;
      }
    }

    if (!controller.startSubmission()) return;

    SubmissionOutcome outcome;
    try {
      final response = await _service.submitFeeUndertakingRaw(
        feeBalance: balanceSnapshot,
        remarks: text,
      );
      outcome = classifyFinanceResponse(
        response,
        successMessage: kFeeUndertakingSuccessMessage,
        rejectionFallback: kFeeUndertakingRejectionFallback,
        uncertainMessage: kFeeUndertakingUncertainMessage,
      );
    } catch (e) {
      outcome = classifyFinanceError(
        e,
        rejectionFallback: kFeeUndertakingRejectionFallback,
        uncertainMessage: kFeeUndertakingUncertainMessage,
      );
    }
    if (controller.isBusy) controller.complete(outcome);
    if (!mounted) return;

    setState(() {
      _resultMessage = outcome.message;
      _resultKind = outcome.kind;
    });

    if (!outcome.isSuccess) {
      _snack(outcome.message);
      return;
    }

    _submittedUndertakingKeys.add(keySnapshot);
    _snack(outcome.message);
    final refreshed = await _refreshBalanceSilent();
    if (!mounted) return;
    if (!refreshed) {
      _snack(
        '$kFeeUndertakingSuccessMessage Fee status could not be refreshed; pull to refresh to check it.',
      );
    }
  }

  Future<void> _saveConsent() async {
    if (!mounted) return;
    final controller = _consentController;
    final previous = controller.outcome;
    if (!controller.beginValidation()) return;

    final b = _balance;
    if (b == null || b.lastDate.trim().isEmpty || b.balance.trim().isEmpty) {
      controller.cancelValidation();
      _snack('No fee due date available.');
      return;
    }
    final balanceSnapshot = b.balance;
    final dateSnapshot = b.lastDate;
    final keySnapshot = '$balanceSnapshot|$dateSnapshot';
    if (_confirmedConsentKeys.contains(keySnapshot)) {
      controller.cancelValidation();
      _snack('Fee payment date is already confirmed.');
      return;
    }

    if (previous?.isUncertain == true) {
      final action = await _showUncertainDialog();
      if (!mounted) {
        controller.cancelValidation();
        return;
      }
      if (action == _UncertainAction.cancel) {
        controller.cancelValidation();
        return;
      }
      if (action == _UncertainAction.checkStatus) {
        controller.cancelValidation();
        await _checkFeeStatus();
        return;
      }
    } else {
      final confirmed = await _showConsentConfirmation(
        dateSnapshot,
        balanceSnapshot,
      );
      if (!mounted) {
        controller.cancelValidation();
        return;
      }
      if (!confirmed) {
        controller.cancelValidation();
        return;
      }
    }

    if (!controller.startSubmission()) return;

    SubmissionOutcome outcome;
    try {
      final response = await _service.saveFeeConsentRaw(
        feePayDate: dateSnapshot,
        feeBalance: balanceSnapshot,
      );
      outcome = classifyFinanceResponse(
        response,
        successMessage: kFeeConsentSuccessMessage,
        rejectionFallback: kFeeConsentRejectionFallback,
        uncertainMessage: kFeeConsentUncertainMessage,
      );
    } catch (e) {
      outcome = classifyFinanceError(
        e,
        rejectionFallback: kFeeConsentRejectionFallback,
        uncertainMessage: kFeeConsentUncertainMessage,
      );
    }
    if (controller.isBusy) controller.complete(outcome);
    if (!mounted) return;

    setState(() {
      _consentMessage = outcome.message;
      _consentKind = outcome.kind;
    });

    if (!outcome.isSuccess) {
      _snack(outcome.message);
      return;
    }

    _confirmedConsentKeys.add(keySnapshot);
    _snack(outcome.message);
    final refreshed = await _refreshBalanceSilent();
    if (!mounted) return;
    if (!refreshed) {
      _snack(
        '$kFeeConsentSuccessMessage Fee status could not be refreshed; pull to refresh to check it.',
      );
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
    final undertakingBusy = _undertakingController.isBusy;
    final undertakingSubmitting = _undertakingController.isSubmitting;
    final consentBusy = _consentController.isBusy;
    final consentSubmitting = _consentController.isSubmitting;
    Widget body;

    if (_loading) {
      body = ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: List.generate(
          4,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: ShimmerLoading(width: double.infinity, height: 88, borderRadius: AppRadius.lg),
          ),
        ),
      );
    } else if (_error != null) {
      body = Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(_error!),
          onRetry: _load,
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.dockBuffer + AppSpacing.xl,
          ),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
            _card(
              dark,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pending Fee', style: AppTextStyles.caption),
                  const SizedBox(height: 4),
                  Text('Rs. $_balanceStr', style: AppTextStyles.headline.copyWith(fontSize: 24)),
                  if (_balance?.lastDate.isNotEmpty ?? false)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Last Date : ${_balance!.lastDate}', style: AppTextStyles.caption),
                    ),
                  if (_balance != null) ...[
                    const SizedBox(height: 4),
                    DynamicFields(
                      data: _balance!.raw,
                      excludeKeys: const {'balance', 'Balance', 'lastDate', 'LastDate', 'term', 'Term'},
                    ),
                  ],
                  if (_balance != null && _balance!.lastDate.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: consentBusy ? null : _saveConsent,
                        icon: consentSubmitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.verified_outlined, size: 18),
                        label: Text('Confirm fee payment date (${_balance!.lastDate})'),
                      ),
                    ),
                    if (_consentMessage != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _consentMessage!,
                        style: AppTextStyles.caption.copyWith(
                          color: _outcomeColor(_consentKind),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            _card(
              dark,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Undertaking For Pending Fee',
                      style: AppTextStyles.headline.copyWith(fontSize: 16)),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      style: AppTextStyles.body.copyWith(fontSize: 14, height: 1.5),
                      children: [
                        const TextSpan(text: 'I, '),
                        TextSpan(text: _studentName, style: const TextStyle(fontWeight: FontWeight.w800)),
                        TextSpan(text: ' S/o/D/o '),
                        TextSpan(
                            text: _fatherName.isNotEmpty ? _fatherName : '—',
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                        const TextSpan(text: ' bearing Registration No. '),
                        TextSpan(text: _regNo, style: const TextStyle(fontWeight: FontWeight.w800)),
                        const TextSpan(
                            text: ' studying in Lovely Professional University is having a pending fee of Rs: '),
                        TextSpan(text: _balanceStr, style: const TextStyle(fontWeight: FontWeight.w800)),
                        const TextSpan(text: ' as on '),
                        TextSpan(text: _dateStr, style: const TextStyle(fontWeight: FontWeight.w800)),
                        const TextSpan(text: ' due to the following reason: '),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _card(
              dark,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Reason for Pending Fee',
                      style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  for (final r in _reasons)
                    RadioListTile<String>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: r.$1,
                      groupValue: _remarks,
                      onChanged: undertakingBusy
                          ? null
                          : (v) => setState(() => _remarks = v),
                      title: Text(r.$2, style: AppTextStyles.body.copyWith(fontSize: 13)),
                    ),
                  if (_remarks == 'other')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: TextField(
                        controller: _otherCtrl,
                        enabled: !undertakingBusy,
                        maxLines: 3,
                        decoration: const InputDecoration(hintText: 'Enter your reason here'),
                      ),
                    ),
                ],
              ),
            ),
            _card(
              dark,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Undertaking', style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(
                    'I hereby affirm that I will deposit my total outstanding dues immediately, '
                    'failing which I undertake the repercussions for the respective term / semester '
                    'as notified by the University.',
                    style: AppTextStyles.caption.copyWith(height: 1.4),
                  ),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _agreed,
                    onChanged: undertakingBusy
                        ? null
                        : (v) => setState(() => _agreed = v ?? false),
                    title: Text(
                      'I have read and agree to the undertaking statement.',
                      style: AppTextStyles.caption.copyWith(fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: undertakingBusy ? null : _submit,
                      child: undertakingSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text('Submit Undertaking',
                              style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
                    ),
                  ),
                  if (_resultMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _resultMessage!,
                      style: AppTextStyles.caption.copyWith(
                        color: _outcomeColor(_resultKind),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    return SubPageScaffold(title: 'Fee Undertaking', child: body);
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
