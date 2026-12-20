import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/model_utils.dart';
import '../services/academic_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Examination tasks —
///  - `GET /GetExminationTasks/{token}/{deviceId}/{userId}` → rows
///    `{Title, Value, Total, Option}` (`2407.…js`)
///  - `GET /GetExminationData/{token}/{deviceId}/{userId}/{duty}` → detail
///    rows `{Title, Value}`.
class ExamTasksScreen extends StatefulWidget {
  const ExamTasksScreen({super.key});

  @override
  State<ExamTasksScreen> createState() => _ExamTasksScreenState();
}

class _ExamTasksScreenState extends State<ExamTasksScreen> {
  final AcademicService _service = AcademicService();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _tasks = const [];
  String? _selectedKey;
  List<Map<String, dynamic>> _detail = const [];
  bool _detailLoading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final rows = await _service.fetchExamTasks(forceRefresh: forceRefresh);
      if (mounted) setState(() { _tasks = rows; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _openTask(Map<String, dynamic> row) async {
    final value = asString(row['Value']);
    final title = asString(row['Title']);
    final key = value.isNotEmpty ? value : title;
    if (_selectedKey == key) {
      setState(() { _selectedKey = null; _detail = const []; });
      return;
    }
    setState(() { _selectedKey = key; _detailLoading = true; _detail = const []; });
    try {
      var detail = await _service.fetchExamTaskData(key);
      // Tolerant fallback: some setups key the detail by Title instead of Value.
      if (detail.isEmpty && title.isNotEmpty && title != key) {
        detail = await _service.fetchExamTaskData(title);
      }
      if (!mounted) return;
      setState(() { _detail = detail; _detailLoading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _detailLoading = false; });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Detail failed: $e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _tasks.isNotEmpty ? asString(_tasks.first['Total']) : '';
    final children = <Widget>[
      if (total.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: InfoChip('Total : $total', color: AppColors.primaryBlue),
        ),
      for (final t in _tasks) ...[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openTask(t),
          child: RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(asString(t['Title'], 'Task'),
                          style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    if (asString(t['Value']).isNotEmpty) InfoChip(asString(t['Value'])),
                    const SizedBox(width: 4),
                    Icon(
                      _selectedKey == asString(t['Value'], asString(t['Title']))
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: AppColors.textTertiary,
                    ),
                  ],
                ),
                if (asString(t['Option']).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(asString(t['Option']), style: AppTextStyles.caption),
                  ),
                DynamicFields(
                  data: t,
                  excludeKeys: const {'Title', 'Value', 'Total', 'Option'},
                ),
              ],
            ),
          ),
        ),
        if (_selectedKey == asString(t['Value'], asString(t['Title']))) ...[
          if (_detailLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_detail.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 16, bottom: AppSpacing.md),
              child: Text('No detail rows.', style: AppTextStyles.caption),
            )
          else
            for (final d in _detail)
              Padding(
                padding: const EdgeInsets.only(left: 16, bottom: AppSpacing.md),
                child: RecordCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (asString(d['Title']).isNotEmpty)
                        Text(asString(d['Title']),
                            style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w700)),
                      if (asString(d['Value']).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(asString(d['Value']),
                              style: AppTextStyles.body.copyWith(fontSize: 14)),
                        ),
                      DynamicFields(data: d, excludeKeys: const {'Title', 'Value'}),
                    ],
                  ),
                ),
              ),
        ],
      ],
    ];

    return SubPageScaffold(
      title: 'Exam Tasks',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No exam tasks.',
        children: children,
      ),
    );
  }
}
