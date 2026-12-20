import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/academic_models.dart';
import '../services/academic_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Sample papers — mobileapi `GET /api/Student/GetSamplePaper`
/// → `{item1: [{semester, semesterName, courseCode, courseTitle, fileUrl}]}`
/// grouped by semester like the official screen (`6933.…js`).
class SamplePapersScreen extends StatefulWidget {
  const SamplePapersScreen({super.key});

  @override
  State<SamplePapersScreen> createState() => _SamplePapersScreenState();
}

class _SamplePapersScreenState extends State<SamplePapersScreen> {
  final AcademicService _service = AcademicService();
  bool _loading = true;
  String? _error;
  List<SamplePaperRow> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final rows = await _service.fetchSamplePapers(forceRefresh: forceRefresh);
      if (mounted) setState(() { _rows = rows; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Group by semester preserving order (same as official groupCoursesBySemester).
    final order = <String>[];
    final groups = <String, List<SamplePaperRow>>{};
    for (final r in _rows) {
      final key = r.semesterName.isNotEmpty ? r.semesterName : (r.semester.isNotEmpty ? r.semester : '—');
      if (!groups.containsKey(key)) {
        groups[key] = [];
        order.add(key);
      }
      groups[key]!.add(r);
    }

    final children = <Widget>[];
    for (final sem in order) {
      children.add(RecordSectionTitle('Semester $sem'));
      for (final c in groups[sem]!) {
        children.add(RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${c.courseCode}${c.courseTitle.isNotEmpty ? ' :: ${c.courseTitle}' : ''}',
                style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
              ),
              if (c.fileUrl.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.fileUrl,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(fontSize: 10),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: c.fileUrl));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Sample paper link copied'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('Copy link'),
                    ),
                  ],
                ),
              ],
              DynamicFields(
                data: c.raw,
                excludeKeys: const {
                  'semester', 'semesterName', 'SemesterName', 'courseCode', 'courseTitle', 'fileUrl', 'FileUrl',
                },
              ),
            ],
          ),
        ));
      }
    }

    return SubPageScaffold(
      title: 'Sample Papers',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No sample papers available.',
        children: children,
      ),
    );
  }
}
