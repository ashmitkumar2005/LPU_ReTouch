import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/model_utils.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Holiday list — mobileapi `GET /api/Student/Holidays`
/// → `{item1: [{holiday, holidayDate}]}` (`1853.…js`).
class HolidaysScreen extends StatefulWidget {
  const HolidaysScreen({super.key});

  @override
  State<HolidaysScreen> createState() => _HolidaysScreenState();
}

class _HolidaysScreenState extends State<HolidaysScreen> {
  final EngagementService _service = EngagementService();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final rows = await _service.fetchHolidays(forceRefresh: forceRefresh);
      if (mounted) setState(() { _rows = rows; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SubPageScaffold(
      title: 'Holidays',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No holidays listed.',
        children: [
          for (var i = 0; i < _rows.length; i++)
            RecordCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 30,
                    child: Text('${i + 1}.',
                        style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(asString(_rows[i]['holiday'], 'Holiday'),
                            style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                        if (asString(_rows[i]['holidayDate']).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(asString(_rows[i]['holidayDate']),
                                style: AppTextStyles.caption.copyWith(color: AppColors.primaryBlue)),
                          ),
                        DynamicFields(data: _rows[i], excludeKeys: const {'holiday', 'holidayDate'}),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
