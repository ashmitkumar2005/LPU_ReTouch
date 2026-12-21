import 'package:flutter/material.dart';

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
import 'fee_extension_screen.dart';
import 'fee_receipt_screen.dart';
import 'fee_undertaking_screen.dart';

/// Fee hub — 4 tabs over Phase C endpoints:
///  - Statement   → GetFinYearReceipt + StudentAccountStatmentForServiceNew/{year}
///  - Head Wise   → StudentAccountStatmentHeadWise
///  - Balance     → mobileapi Student/GetFeeBalance (+ consent + undertaking links)
///  - Receipts    → GetFinYearReceipt.receiptNumbers → GetFeeReceipt
class FeesScreen extends StatefulWidget {
  final int initialTab;
  const FeesScreen({super.key, this.initialTab = 0});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> {
  final FeeService _service = FeeService();

  bool _loading = true;
  String? _error;
  FeeYearData? _yearData;
  List<FeeHeadWiseRow> _headWise = const [];
  FeeBalanceInfo? _balance;
  String? _selectedYear;
  List<FeeStatementRow> _statement = const [];
  bool _statementLoading = false;
  int _statementGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (_) {
          return null;
        }
      }

      final yearData = await safe(() => _service.fetchFeeYears(forceRefresh: forceRefresh));
      final results = await Future.wait<dynamic>([
        safe(() => _service.fetchFeeHeadWise(forceRefresh: forceRefresh)),
        safe(() => _service.fetchFeeBalance(forceRefresh: forceRefresh)),
      ]);

      final years = yearData?.yearNames ?? const <String>[];
      String? year = _selectedYear;
      if (year == null || !years.contains(year)) {
        year = years.isNotEmpty ? years.first : null;
      }

      List<FeeStatementRow> statement = const [];
      if (year != null) {
        statement = await safe(() => _service.fetchFeeStatement(year!, forceRefresh: forceRefresh)) ??
            const [];
      }

      if (yearData == null && results[0] == null && results[1] == null) {
        throw StateError('fee_load_failed');
      }

      if (!mounted) return;
      setState(() {
        _yearData = yearData;
        _headWise = (results[0] as List<FeeHeadWiseRow>?) ?? const [];
        _balance = results[1] as FeeBalanceInfo?;
        _selectedYear = year;
        _statement = statement;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load fee data. Check your connection and try again.';
        _loading = false;
      });
    }
  }

  Future<void> _selectYear(String year) async {
    if (year == _selectedYear) return;
    final generation = ++_statementGeneration;
    setState(() {
      _selectedYear = year;
      _statementLoading = true;
    });
    try {
      final rows = await _service.fetchFeeStatement(year);
      if (!mounted || generation != _statementGeneration) return;
      setState(() {
        _statement = rows;
        _statementLoading = false;
      });
    } catch (_) {
      if (!mounted || generation != _statementGeneration) return;
      setState(() {
        _statement = const [];
        _statementLoading = false;
      });
      _snack('Could not load fee statement. Please try again.');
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
    if (_loading) {
      return const SubPageScaffold(title: 'Fees', child: _FeesSkeleton());
    }
    if (_error != null) {
      return SubPageScaffold(
        title: 'Fees',
        child: Center(
          child: ErrorRetryWidget(
            message: ErrorRetryWidget.friendlyMessage(_error!),
            onRetry: _load,
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 4,
      initialIndex: widget.initialTab.clamp(0, 3),
      child: SubPageScaffold(
        title: 'Fees',
        child: Column(
          children: [
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelStyle: TextStyle(fontFamily: 'SF Pro Text', fontSize: 12, fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: 'Statement'),
                Tab(text: 'Head Wise'),
                Tab(text: 'Balance'),
                Tab(text: 'Receipts'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildStatementTab(),
                  _buildHeadWiseTab(),
                  _buildBalanceTab(),
                  _buildReceiptsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Statement ─────────────────────────────────────────────────────────────

  Widget _buildStatementTab() {
    final years = _yearData?.yearNames ?? const <String>[];
    final dark = Theme.of(context).brightness == Brightness.dark;
    final children = <Widget>[];

    if (years.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final y in years)
                ChoiceChip(
                  label: Text(y),
                  selected: y == _selectedYear,
                  onSelected: (_) => _selectYear(y),
                ),
            ],
          ),
        ),
      );
    }

    if (_statementLoading) {
      children.add(const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ));
    } else if (_statement.isEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Text('No statement entries for this year.',
              style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
        ),
      ));
    } else {
      for (final r in _statement) {
        children.add(_card(
          dark,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (r.date.isNotEmpty) InfoChip(friendlyDate(r.date)),
                  const SizedBox(width: 6),
                  if (r.type.isNotEmpty) InfoChip(r.type, color: AppColors.primaryBlue),
                  const Spacer(),
                  if (r.amount.isNotEmpty)
                    Text(r.amount, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                ],
              ),
              if (r.narration.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(r.narration, style: AppTextStyles.body.copyWith(fontSize: 13)),
              ],
              if (r.balance.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Bal: ${r.balance}', style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w700)),
                ),
              DynamicFields(
                data: r.raw,
                excludeKeys: const {'YearName', 'Narration', 'Balance', 'Date', 'Amount', 'Type'},
              ),
            ],
          ),
        ));
      }
    }

    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView(
        padding: _bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: children,
      ),
    );
  }

  // ── Head wise ─────────────────────────────────────────────────────────────

  Widget _buildHeadWiseTab() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final terms = FeeTermSummary.group(_headWise);
    if (terms.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text('No head-wise fee data.',
                  style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView(
        padding: _bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          for (final t in terms) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(t.termName,
                        style: AppTextStyles.title3.copyWith(fontSize: 16)),
                  ),
                  InfoChip('Balance : ${_fmt(t.totalBalance)}',
                      color: t.totalBalance == 0 ? AppColors.success : AppColors.error),
                ],
              ),
            ),
            _card(
              dark,
              Column(
                children: [
                  _kv('Due', _fmt(t.totalDue)),
                  _kv('Paid', _fmt(t.totalPaid)),
                  _kv('Scholarship', _fmt(t.totalScholarship)),
                  _kv('Balance', _fmt(t.totalBalance)),
                ],
              ),
            ),
            for (final r in t.items)
              _card(
                dark,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(r.feeHead,
                              style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                        ),
                        InfoChip(r.isPaid ? 'Paid' : 'Pending',
                            color: r.isPaid ? AppColors.success : AppColors.error),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        InfoChip('Due ${_fmt(r.dueAmount)}'),
                        InfoChip('Paid ${_fmt(r.paidAmount)}', color: AppColors.primaryBlue),
                        InfoChip('Scholarship ${_fmt(r.scholarship)}'),
                        InfoChip('Balance ${_fmt(r.balanceAmount)}',
                            color: r.isPaid ? AppColors.success : AppColors.warning),
                      ],
                    ),
                    DynamicFields(
                      data: r.raw,
                      excludeKeys: const {
                        'Term', 'FeeHead', 'DueAmount', 'PaidAmount', 'Scholarship', 'BalanceAmount',
                      },
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: AppTextStyles.caption),
            Text(v, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w700)),
          ],
        ),
      );

  // ── Balance ───────────────────────────────────────────────────────────────

  Widget _buildBalanceTab() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final b = _balance;
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView(
        padding: _bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          if (b == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text('No fee balance available.',
                    style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
              ),
            )
          else
            _card(
              dark,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Fee Balance', style: AppTextStyles.headline.copyWith(fontSize: 16)),
                  const SizedBox(height: 8),
                  Text('Rs. ${b.balance}', style: AppTextStyles.headline.copyWith(fontSize: 26)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (b.term.isNotEmpty) InfoChip('Term ${b.term}'),
                      if (b.lastDate.isNotEmpty) InfoChip('Last Date ${b.lastDate}', color: AppColors.error),
                    ],
                  ),
                  DynamicFields(data: b.raw, excludeKeys: const {'balance', 'Balance', 'lastDate', 'LastDate', 'term', 'Term'}),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const FeeUndertakingScreen()),
                      ),
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('Undertaking for pending fee'),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          _card(
            dark,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Fee Extension', style: AppTextStyles.headline.copyWith(fontSize: 16)),
                const SizedBox(height: 4),
                Text('Apply for a fee-date extension and view previous requests.',
                    style: AppTextStyles.caption),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const FeeExtensionScreen()),
                    ),
                    icon: const Icon(Icons.event_repeat_rounded, size: 18),
                    label: const Text('Open Fee Extension'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Receipts ──────────────────────────────────────────────────────────────

  Widget _buildReceiptsTab() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final receipts = _yearData?.receipts ?? const <FeeReceiptNumber>[];
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: receipts.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 120),
                Center(
                  child: Text('No fee receipts found.',
                      style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
                ),
              ],
            )
          : ListView.builder(
              padding: _bottomPad,
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              itemCount: receipts.length,
              itemBuilder: (context, i) {
                final r = receipts[i];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => FeeReceiptScreen(receipt: r)),
                  ),
                  child: _card(
                    dark,
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Receipt ${r.receiptNo}',
                                  style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  if (r.finYear.isNotEmpty) InfoChip(r.finYear),
                                  if (r.accountCode.isNotEmpty) InfoChip('A/C ${r.accountCode}', color: AppColors.primaryBlue),
                                ],
                              ),
                              DynamicFields(
                                data: r.raw,
                                excludeKeys: const {'FinYear', 'AccountCode', 'ReceiptNo', 'ReceiptNumber'},
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

const _bottomPad = EdgeInsets.fromLTRB(
  AppSpacing.lg,
  AppSpacing.sm,
  AppSpacing.lg,
  AppSpacing.dockBuffer + AppSpacing.xl,
);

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

class _FeesSkeleton extends StatelessWidget {
  const _FeesSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      physics: const NeverScrollableScrollPhysics(),
      children: List.generate(
        5,
        (_) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: ShimmerLoading(width: double.infinity, height: 92, borderRadius: AppRadius.lg),
        ),
      ),
    );
  }
}
