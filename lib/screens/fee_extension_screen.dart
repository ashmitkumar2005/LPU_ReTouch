import 'package:flutter/material.dart';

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

  bool _loading = true;
  bool _searching = false;
  bool _submitting = false;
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

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _regNoCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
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
        } catch (e) {
          debugPrint('[FEE_EXT] partial failure: $e');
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
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _search(String regNo) async {
    final reg = regNo.trim();
    if (reg.isEmpty) return;
    if (mounted) setState(() { _searching = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (e) {
          debugPrint('[FEE_EXT] search failure: $e');
          return null;
        }
      }

      final results = await Future.wait<dynamic>([
        safe(() => _service.fetchFeeExtensionStudentDetails(reg)),
        safe(() => _service.fetchFeeExtensionBalance(reg)),
        safe(() => _service.fetchFeeExtensionSchedule(reg)),
        safe(() => _service.fetchFeeExtensionRecords(reg)),
      ]);

      if (!mounted) return;
      setState(() {
        _details = results[0] as FeeExtStudentDetails?;
        _balances = (results[1] as List<FeeExtBalanceRow>?) ?? const [];
        _schedule = (results[2] as List<FeeExtScheduleRow>?) ?? const [];
        _records = (results[3] as List<FeeExtRecordRow>?) ?? const [];
        if (_feeIndex >= _balances.length) _feeIndex = 0;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _searching = false; });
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

  Future<void> _submit() async {
    final reg = _regNoCtrl.text.trim();
    final reason = _reasonCtrl.text.trim();
    if (reg.isEmpty) {
      _snack('Enter registration number.');
      return;
    }
    if (_categoryId == null || _categoryId!.isEmpty) {
      _snack('Select a category.');
      return;
    }
    if (_balances.isEmpty) {
      _snack('No fee head / account code available to apply for.');
      return;
    }
    if (reason.isEmpty) {
      _snack('Write your reason.');
      return;
    }

    final head = _balances[_feeIndex];
    setState(() { _submitting = true; _lastMessage = null; });
    try {
      final resp = await _service.submitFeeExtension(
        regNo: reg,
        feeExtDate: _fmtDate(_feeExtDate),
        feeAccountCode: head.feeAccountCode,
        termId: head.term,
        reason: reason,
        category: _categoryId!,
      );
      final map = asMap(resp);
      final msg = asString(map?['message'], asString(map?['Message'], 'Submitted'));
      if (!mounted) return;
      setState(() { _lastMessage = msg; });
      _snack(msg);
      await _search(reg);
    } catch (e) {
      _snack('Submit failed: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _consent(String feeExtensionId) async {
    try {
      final resp = await _service.updateFeeExtensionConsent(feeExtensionId);
      final map = asMap(resp);
      _snack(asString(map?['message'], asString(map?['Message'], 'Saved')));
      await _search(_regNoCtrl.text.trim());
    } catch (e) {
      _snack('Failed: $e');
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
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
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
                    Text(_lastMessage!, style: AppTextStyles.caption.copyWith(color: AppColors.success)),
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
                            onPressed: () => _consent(r.requestId),
                            child: const Text('Confirm extension'),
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
