import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/model_utils.dart';
import '../services/academic_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Phone directory — `GET /GetPhoneDirectory/{token}/{deviceId}/{userId}`
/// (`[{Name, PhoneNumbers, …}]`, `3219.…js`).
class DirectoryScreen extends StatefulWidget {
  const DirectoryScreen({super.key});

  @override
  State<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends State<DirectoryScreen> {
  final AcademicService _service = AcademicService();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = const [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final rows = await _service.fetchPhoneDirectory(forceRefresh: forceRefresh);
      if (mounted) setState(() { _rows = rows; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static String _phonesOf(Map<String, dynamic> row) {
    final v = row['PhoneNumbers'] ?? row['PhoneNumber'] ?? row['Phone'] ?? row['ContactNo'];
    if (v == null) return '';
    if (v is List) return v.map((e) => e.toString()).where((e) => e.isNotEmpty).join(', ');
    return v.toString();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final rows = q.isEmpty
        ? _rows
        : _rows.where((r) => r.values.any((v) => v.toString().toLowerCase().contains(q))).toList();

    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: TextField(
          decoration: const InputDecoration(hintText: 'Search name / number / department', isDense: true),
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      for (final r in rows)
        RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(asString(r['Name'], 'Contact'),
                  style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
              if (_phonesOf(r).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(_phonesOf(r),
                      style: AppTextStyles.body.copyWith(fontSize: 14, color: AppColors.primaryBlue)),
                ),
              DynamicFields(
                data: r,
                excludeKeys: const {'Name', 'PhoneNumbers', 'PhoneNumber', 'Phone', 'ContactNo'},
              ),
            ],
          ),
        ),
    ];

    return SubPageScaffold(
      title: 'Phone Directory',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No directory contacts.',
        children: children,
      ),
    );
  }
}
