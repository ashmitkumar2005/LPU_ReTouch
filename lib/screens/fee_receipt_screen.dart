import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/fee_models.dart';
import '../services/fee_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/sub_page_scaffold.dart';

/// One fee receipt —
/// `GET /GetFeeReceipt/{token}/{deviceId}/{userId}/{AccountCode}/{FinYear}/{ReceiptNo}`.
/// Renders every receipt field from the official template (`8272.…js`).
class FeeReceiptScreen extends StatefulWidget {
  final FeeReceiptNumber receipt;
  const FeeReceiptScreen({super.key, required this.receipt});

  @override
  State<FeeReceiptScreen> createState() => _FeeReceiptScreenState();
}

class _FeeReceiptScreenState extends State<FeeReceiptScreen> {
  final FeeService _service = FeeService();
  FeeReceipt? _receipt;
  bool _loading = true;
  String? _error;

  static const _known = {
    'ReceiptNumber', 'ReceiptDate', 'RegisterationNumber', 'RegistrationNumber',
    'Paymentmode', 'PaymentMode', 'TotalReceiptAmount', 'WordAmount', 'ProgramName',
    'OfficialCode', 'Name', 'FatherName', 'Feeaccountcode', 'FeeAccountCode',
    'Term', 'Year', 'Dddate', 'Drawnon', 'PayableAt',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final r = await _service.fetchFeeReceipt(
        accountCode: widget.receipt.accountCode,
        finYear: widget.receipt.finYear,
        receiptNo: widget.receipt.receiptNo,
      );
      if (mounted) setState(() { _receipt = r; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget body;
    if (_loading) {
      body = ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: List.generate(
          5,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: ShimmerLoading(width: double.infinity, height: 70, borderRadius: AppRadius.lg),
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
    } else if (_receipt == null) {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text('Receipt not found.',
                  style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
            ),
          ],
        ),
      );
    } else {
      final r = _receipt!;
      final rows = <(String, String)>[
        if (r.receiptNumber.isNotEmpty) ('Receipt Number', r.receiptNumber),
        if (r.receiptDate.isNotEmpty) ('Receipt Date', r.receiptDate),
        if (r.registrationNumber.isNotEmpty) ('Registration No', r.registrationNumber),
        if (r.name.isNotEmpty) ('Name', r.name),
        if (r.fatherName.isNotEmpty) ('Father Name', r.fatherName),
        if (r.programName.isNotEmpty) ('Program', r.programName),
        if (r.term.isNotEmpty) ('Term', r.term),
        if (r.year.isNotEmpty) ('Year', r.year),
        if (r.feeAccountCode.isNotEmpty) ('Fee Account Code', r.feeAccountCode),
        if (r.paymentMode.isNotEmpty) ('Payment Mode', r.paymentMode),
        if (r.totalAmount.isNotEmpty) ('Total Amount', 'Rs. ${r.totalAmount}'),
        if (r.wordAmount.isNotEmpty) ('Amount in Words', r.wordAmount),
        if (r.officialCode.isNotEmpty) ('Official Code', r.officialCode),
        if (r.ddDate.isNotEmpty) ('DD Date', r.ddDate),
        if (r.drawnOn.isNotEmpty) ('Drawn On', r.drawnOn),
        if (r.payableAt.isNotEmpty) ('Payable At', r.payableAt),
      ];

      body = RefreshIndicator(
        onRefresh: _load,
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
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 130,
                            child: Text(row.$1, style: AppTextStyles.caption),
                          ),
                          Expanded(
                            child: Text(
                              row.$2,
                              style: AppTextStyles.caption.copyWith(
                                color: dark ? Colors.white : AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  DynamicFields(data: r.raw, excludeKeys: _known),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return SubPageScaffold(
      title: 'Fee Receipt',
      subtitle: widget.receipt.receiptNo.isNotEmpty ? 'Receipt ${widget.receipt.receiptNo}' : null,
      child: body,
    );
  }
}
