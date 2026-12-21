import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/submission/finance/finance_safety.dart';
import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/fee_models.dart';
import '../models/model_utils.dart';
import '../services/fee_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/sub_page_scaffold.dart';

enum _LinkUncertainAction { cancel, checkStatus, continueAnyway }

/// DEApp continue-fee (ODL / distance education) —
///  - `POST https://apps.lpuonline.com/webapi/api/DEApp/GetDEContinueFee`
///    body `{regno}` → `{feeDetails: {message, lst: {programFee, examFee,
///    latefee, registrationNumber, studentName, admissionSession, …}},
///    userPaids: [...]}` (`6549.…js`)
///  - `GET …/DEApp/GetDEPaymentLink?RegistrationNumber=&StudentName=&Email=&Mobile=&caTotalFee=&frmcontinuefee_Session=`
///    → `{feeDetails: {message, paymentLink}}`
class ContinueFeeScreen extends StatefulWidget {
  /// Testable external-browser launcher. Defaults to [launchExternalPaymentLink].
  final PaymentLinkLauncher? paymentLinkLauncher;

  const ContinueFeeScreen({super.key, this.paymentLinkLauncher});

  @override
  State<ContinueFeeScreen> createState() => _ContinueFeeScreenState();
}

class _ContinueFeeScreenState extends State<ContinueFeeScreen> {
  final FeeService _service = FeeService();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _mobileCtrl = TextEditingController();
  final SubmissionController _linkController = SubmissionController();

  bool _loading = true;
  String? _error;
  ContinueFeeData? _data;
  String? _linkMessage;
  SubmissionOutcomeKind? _linkKind;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _linkController.addListener(_onControllerChanged);
    _load();
  }

  @override
  void dispose() {
    _linkController.removeListener(_onControllerChanged);
    _linkController.dispose();
    _emailCtrl.dispose();
    _mobileCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool forceRefresh = false}) async {
    final generation = ++_loadGeneration;
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final data = await _service.fetchContinueFee(forceRefresh: forceRefresh);
      if (!mounted || generation != _loadGeneration) return;
      setState(() { _data = data; _loading = false; });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = 'Could not load continue-fee details. Please try again.';
        _loading = false;
      });
    }
  }

  Future<void> _checkFeeStatus() async {
    try {
      final data = await _service.fetchContinueFee(forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loadGeneration++;
      });
      _snack('Fee status refreshed.');
    } catch (_) {
      if (!mounted) return;
      _snack("Couldn't refresh fee status. Please try again later.");
    }
  }

  Future<_LinkUncertainAction> _showUncertainDialog() async {
    final result = await showDialog<_LinkUncertainAction>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Previous payment link request unconfirmed'),
        content: const Text(
          "We couldn't verify your previous payment link request. No payment is "
          'confirmed. Generating another link may create a duplicate link. Check '
          'your fee status first, or generate a new link anyway.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, _LinkUncertainAction.cancel),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, _LinkUncertainAction.checkStatus),
            child: const Text('Check fee status'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, _LinkUncertainAction.continueAnyway),
            child: const Text('Generate anyway'),
          ),
        ],
      ),
    );
    return result ?? _LinkUncertainAction.cancel;
  }

  Future<void> _generateLink() async {
    if (!mounted) return;
    final controller = _linkController;
    final previous = controller.outcome;
    if (!controller.beginValidation()) return;

    final d = _data;
    if (d == null) {
      controller.cancelValidation();
      return;
    }
    final email = _emailCtrl.text.trim();
    final mobile = _mobileCtrl.text.trim();
    if (email.isEmpty || mobile.isEmpty) {
      controller.cancelValidation();
      _snack('Enter both email and mobile number.');
      return;
    }

    final reg = asString(d.lst['registrationNumber'], asString(d.lst['RegistrationNumber']));
    final name = asString(d.lst['studentName'], asString(d.lst['StudentName']));
    final session = asString(d.lst['admissionSession'], asString(d.lst['AdmissionSession']));
    final total = d.computedTotalFee?.toString() ?? asString(d.lst['caTotalFee']);
    final dataSnapshot = d;
    final generationSnapshot = _loadGeneration;

    if (previous?.isUncertain == true) {
      final action = await _showUncertainDialog();
      if (!mounted) {
        controller.cancelValidation();
        return;
      }
      if (action == _LinkUncertainAction.cancel) {
        controller.cancelValidation();
        return;
      }
      if (action == _LinkUncertainAction.checkStatus) {
        controller.cancelValidation();
        await _checkFeeStatus();
        return;
      }
    }

    if (!controller.startSubmission()) return;

    SubmissionOutcome outcome = const SubmissionOutcome.uncertain(
      kPaymentLinkUncertainMessage,
    );
    Uri? paymentUri;
    try {
      final res = await _service.fetchContinueFeePaymentLink(
        registrationNumber: reg,
        studentName: name,
        email: email,
        mobile: mobile,
        caTotalFee: total,
        session: session,
      );
      final classification = classifyPaymentLinkResponse(
        res,
        successMessage: kPaymentLinkReadyMessage,
        rejectionFallback: kPaymentLinkRejectionFallback,
        uncertainMessage: kPaymentLinkUncertainMessage,
        invalidLinkMessage: kPaymentLinkInvalidMessage,
      );
      outcome = classification.outcome;
      paymentUri = classification.uri;

      if (paymentUri != null &&
          (generationSnapshot != _loadGeneration ||
              !identical(_data, dataSnapshot))) {
        // Fee details were refreshed while the link was being generated.
        // Never launch a link for stale fee data.
        paymentUri = null;
        outcome = const SubmissionOutcome.uncertain(kPaymentLinkStaleMessage);
      }

      if (paymentUri != null && mounted) {
        final uri = paymentUri;
        var copied = false;
        try {
          await Clipboard.setData(ClipboardData(text: uri.toString()));
          copied = true;
        } catch (_) {
          copied = false;
        }
        if (!mounted) return;
        var launched = false;
        try {
          final launcher =
              widget.paymentLinkLauncher ?? launchExternalPaymentLink;
          launched = await launcher(uri);
        } catch (_) {
          launched = false;
        }
        if (!mounted) return;
        if (launched) {
          outcome = const SubmissionOutcome.confirmedSuccess(
            kPaymentLinkReadyMessage,
          );
        } else {
          outcome = SubmissionOutcome.confirmedSuccess(
            copied
                ? kPaymentLinkLaunchFailedMessage
                : 'Payment link generated, but it could not be copied or opened. Please try again later. After paying, check your fee status for confirmation.',
          );
        }
      }
    } catch (e) {
      outcome = classifyFinanceError(
        e,
        rejectionFallback: kPaymentLinkRejectionFallback,
        uncertainMessage: kPaymentLinkUncertainMessage,
      );
    }
    if (controller.isBusy) controller.complete(outcome);
    if (!mounted) return;

    setState(() {
      _linkMessage = outcome.message;
      _linkKind = outcome.kind;
    });
    _snack(outcome.message);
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
    final linkBusy = _linkController.isBusy;
    final linkSubmitting = _linkController.isSubmitting;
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
      final d = _data;
      final lst = d?.lst ?? const <String, dynamic>{};
      final total = d?.computedTotalFee;
      final paidFields = <String>['registrationNumber', 'RegistrationNumber', 'studentName', 'StudentName', 'admissionSession', 'AdmissionSession', 'programFee', 'examFee', 'latefee'];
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
            NeumorphicSurface(
              padding: const EdgeInsets.all(AppSpacing.md),
              lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Continue Fee', style: AppTextStyles.headline.copyWith(fontSize: 16)),
                  const SizedBox(height: 6),
                  if (d?.message.isNotEmpty ?? false)
                    Text(d!.message, style: AppTextStyles.body.copyWith(fontSize: 14)),
                  if (lst.isEmpty && (d == null || d.raw.isEmpty))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text('No continue-fee details available.',
                          style: AppTextStyles.caption),
                    )
                  else ...[
                    if (total != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 6),
                        child: Text(
                          'Total Fee : Rs. ${total == total.roundToDouble() ? total.toInt() : total.toStringAsFixed(2)}',
                          style: AppTextStyles.headline.copyWith(fontSize: 20, color: AppColors.primaryBlue),
                        ),
                      ),
                    DynamicFields(data: lst, excludeKeys: paidFields.toSet()),
                    DynamicFields(
                      data: d?.raw ?? const {},
                      excludeKeys: const {'feeDetails', 'userPaids'},
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Payment link form (only meaningful when lst has student data)
            if (lst.isNotEmpty)
              NeumorphicSurface(
                padding: const EdgeInsets.all(AppSpacing.md),
                lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Generate Payment Link', style: AppTextStyles.headline.copyWith(fontSize: 15)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _emailCtrl,
                      enabled: !linkBusy,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(hintText: 'Email', isDense: true),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _mobileCtrl,
                      enabled: !linkBusy,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(hintText: 'Mobile number', isDense: true),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton(
                        onPressed: linkBusy ? null : _generateLink,
                        child: linkSubmitting
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Pay Now / Get Link'),
                      ),
                    ),
                    if (_linkMessage != null) ...[
                      const SizedBox(height: 8),
                      SelectableText(
                        _linkMessage!,
                        style: AppTextStyles.caption.copyWith(
                          color: _outcomeColor(_linkKind),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      'Opening or copying the payment link does not confirm payment. After paying, refresh to check your fee status.',
                      style: AppTextStyles.caption.copyWith(fontSize: 10),
                    ),
                  ],
                ),
              ),

            if (d != null && d.userPaids.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Text('Previous Fee Payments', style: AppTextStyles.title3.copyWith(fontSize: 16)),
              const SizedBox(height: 8),
              for (final p in d.userPaids)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: NeumorphicSurface(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
                    child: DynamicFields(data: p),
                  ),
                ),
            ],
          ],
        ),
      );
    }

    return SubPageScaffold(title: 'Continue Fee', child: body);
  }
}
