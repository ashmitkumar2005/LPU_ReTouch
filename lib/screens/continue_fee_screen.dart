import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

/// DEApp continue-fee (ODL / distance education) —
///  - `POST https://apps.lpuonline.com/webapi/api/DEApp/GetDEContinueFee`
///    body `{regno}` → `{feeDetails: {message, lst: {programFee, examFee,
///    latefee, registrationNumber, studentName, admissionSession, …}},
///    userPaids: [...]}` (`6549.…js`)
///  - `GET …/DEApp/GetDEPaymentLink?RegistrationNumber=&StudentName=&Email=&Mobile=&caTotalFee=&frmcontinuefee_Session=`
///    → `{feeDetails: {message, paymentLink}}`
class ContinueFeeScreen extends StatefulWidget {
  const ContinueFeeScreen({super.key});

  @override
  State<ContinueFeeScreen> createState() => _ContinueFeeScreenState();
}

class _ContinueFeeScreenState extends State<ContinueFeeScreen> {
  final FeeService _service = FeeService();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _mobileCtrl = TextEditingController();

  bool _loading = true;
  String? _error;
  ContinueFeeData? _data;
  bool _linkLoading = false;
  String? _linkMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _mobileCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final data = await _service.fetchContinueFee(forceRefresh: forceRefresh);
      if (mounted) setState(() { _data = data; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _generateLink() async {
    final d = _data;
    if (d == null) return;
    final email = _emailCtrl.text.trim();
    final mobile = _mobileCtrl.text.trim();
    if (email.isEmpty || mobile.isEmpty) {
      _snack('Enter both email and mobile number.');
      return;
    }
    final reg = asString(d.lst['registrationNumber'], asString(d.lst['RegistrationNumber']));
    final name = asString(d.lst['studentName'], asString(d.lst['StudentName']));
    final session = asString(d.lst['admissionSession'], asString(d.lst['AdmissionSession']));
    final total = d.computedTotalFee?.toString() ?? asString(d.lst['caTotalFee']);

    setState(() { _linkLoading = true; _linkMessage = null; });
    try {
      final res = await _service.fetchContinueFeePaymentLink(
        registrationNumber: reg,
        studentName: name,
        email: email,
        mobile: mobile,
        caTotalFee: total,
        session: session,
      );
      final msg = asString(res?['message']);
      final link = asString(res?['paymentLink']);
      if (!mounted) return;
      setState(() {
        _linkLoading = false;
        _linkMessage = msg.isNotEmpty ? msg : (link.isNotEmpty ? link : 'No payment link returned.');
      });
      if (link.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: link));
        _snack('Payment link copied to clipboard');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _linkLoading = false; _linkMessage = 'Failed: $e'; });
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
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
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(hintText: 'Email', isDense: true),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _mobileCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(hintText: 'Mobile number', isDense: true),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton(
                        onPressed: _linkLoading ? null : _generateLink,
                        child: _linkLoading
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Pay Now / Get Link'),
                      ),
                    ),
                    if (_linkMessage != null) ...[
                      const SizedBox(height: 8),
                      SelectableText(
                        _linkMessage!,
                        style: AppTextStyles.caption.copyWith(color: AppColors.textPrimary),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      'The payment link opens in the browser. Copy it to continue the payment.',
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
