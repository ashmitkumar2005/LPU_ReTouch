import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/engagement_models.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Teachers on leave — mobileapi `GET /api/Student/OnLeaveFaculty`
/// (`[{courseCode, teacherName, section}]`, `8452.…js`).
class TeacherOnLeaveScreen extends StatefulWidget {
  const TeacherOnLeaveScreen({super.key});

  @override
  State<TeacherOnLeaveScreen> createState() => _TeacherOnLeaveScreenState();
}

class _TeacherOnLeaveScreenState extends State<TeacherOnLeaveScreen> {
  final EngagementService _service = EngagementService();
  bool _loading = true;
  String? _error;
  List<TeacherOnLeave> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final items = await _service.fetchTeachersOnLeave(forceRefresh: forceRefresh);
      if (mounted) setState(() { _items = items; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SubPageScaffold(
      title: 'Teacher on Leave',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No teachers on leave.',
        children: [
          for (final t in _items)
            RecordCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.teacherName.isNotEmpty ? t.teacherName : 'Teacher',
                          style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (t.courseCode.isNotEmpty) InfoChip(t.courseCode),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (t.section.isNotEmpty) InfoChip('Section : ${t.section}', color: AppColors.primaryBlue),
                    ],
                  ),
                  DynamicFields(
                    data: t.raw,
                    excludeKeys: const {'courseCode', 'CourseCode', 'teacherName', 'TeacherName', 'section', 'Section'},
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
