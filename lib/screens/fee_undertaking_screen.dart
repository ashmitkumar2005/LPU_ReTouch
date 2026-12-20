import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/fee_models.dart';
import '../models/model_utils.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/fee_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/sub_page_scaffold.dart';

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

  bool _loading = true;
  bool _submitting = false;
  String? _error;

  FeeBalanceInfo? _balance;
  Map<String, dynamic> _user = const {};

  String? _remarks;
  String? _resultMessage;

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
    _load();
  }

  @override
  void dispose() {
    _otherCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final user = await _auth.getUser() ?? const <String, dynamic>{};
      FeeBalanceInfo? bal;
      try {
        bal = await _service.fetchFeeBalance(forceRefresh: forceRefresh);
      } catch (e) {
        debugPrint('[UNDERTAKING] balance fetch failed: $e');
      }
      if (!mounted) return;
      setState(() {
        _user = user;
        _balance = bal;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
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

  Future<void> _submit() async {
    final reason = _remarks;
    if (reason == null) {
      _snack('Please select reason for pending fee.');
      return;
    }
    final text = reason == 'other' ? _otherCtrl.text.trim() : reason;
    if (reason == 'other' && text.isEmpty) {
      _snack('Please enter reason for pending fee.');
      return;
    }

    setState(() { _submitting = true; _resultMessage = null; });
    try {
      final msg = await _service.submitFeeUndertaking(
        feeBalance: _balanceStr,
        remarks: text,
      );
      if (!mounted) return;
      setState(() { _resultMessage = msg; });
      _snack(msg);
    } catch (e) {
      _snack('Submit failed: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _saveConsent() async {
    final b = _balance;
    if (b == null || b.lastDate.isEmpty) {
      _snack('No fee due date available.');
      return;
    }
    try {
      final msg = await _service.saveFeeConsent(feePayDate: b.lastDate, feeBalance: b.balance);
      _snack(msg);
    } catch (e) {
      _snack('Consent failed: $e');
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
                        onPressed: _saveConsent,
                        icon: const Icon(Icons.verified_outlined, size: 18),
                        label: Text('Confirm fee payment date (${_balance!.lastDate})'),
                      ),
                    ),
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
                      onChanged: (v) => setState(() => _remarks = v),
                      title: Text(r.$2, style: AppTextStyles.body.copyWith(fontSize: 13)),
                    ),
                  if (_remarks == 'other')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: TextField(
                        controller: _otherCtrl,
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
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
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
                    Text(_resultMessage!, style: AppTextStyles.caption.copyWith(color: AppColors.success)),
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
