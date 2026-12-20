import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/engagement_models.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// TenToThrive — mobileapi `/api/TenToThrive/*` (Bearer NToken):
///  - GetTodaysDialogueForStudent
///  - GetDialogueForStudent
///  - GetPreviousDialoguesForStudent → rows with lectureDate, lectureTime,
///    courseCode, section, dialogueType, studentYear, dialogue, objective
///  - GetTenToThriveDialogue
class ThriveScreen extends StatefulWidget {
  const ThriveScreen({super.key});

  @override
  State<ThriveScreen> createState() => _ThriveScreenState();
}

class _ThriveScreenState extends State<ThriveScreen> {
  final EngagementService _service = EngagementService();

  bool _loading = true;
  String? _error;
  dynamic _today;
  dynamic _current;
  List<ThriveDialogue> _previous = const [];
  List<Map<String, dynamic>> _dialogue = const [];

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
        } catch (e) {
          debugPrint('[THRIVE] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchThriveTodayStudent(forceRefresh: forceRefresh)),
        safe(() => _service.fetchThriveCurrentStudent(forceRefresh: forceRefresh)),
        safe(() => _service.fetchThrivePreviousStudent(forceRefresh: forceRefresh)),
        safe(() => _service.fetchThriveDialogue(forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      setState(() {
        _today = r[0];
        _current = r[1];
        _previous = (r[2] as List<ThriveDialogue>?) ?? const [];
        _dialogue = (r[3] as List<Map<String, dynamic>>?) ?? const [];
        _loading = false;
        if (r.every((x) => x == null)) _error = 'Could not load TenToThrive data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static bool _isBlank(dynamic v) =>
      v == null || (v is Map && v.isEmpty) || (v is List && v.isEmpty);

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      const RecordSectionTitle("Today's Dialogue"),
      if (_isBlank(_today))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('No dialogue for today.', style: AppTextStyles.caption),
        )
      else
        RecordCard(child: DynamicFields(data: _today)),
      if (!_isBlank(_current)) ...[
        const RecordSectionTitle('Current Dialogue'),
        RecordCard(child: DynamicFields(data: _current)),
      ],
      const RecordSectionTitle('Previous Dialogues'),
      if (_previous.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('No previous dialogues.', style: AppTextStyles.caption),
        )
      else
        for (final d in _previous)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (d.lectureDate.isNotEmpty)
                      InfoChip('Date : ${d.lectureDate}', color: AppColors.primaryBlue),
                    if (d.lectureTime.isNotEmpty) InfoChip('Time : ${d.lectureTime}'),
                    if (d.courseCode.isNotEmpty) InfoChip('Course : ${d.courseCode}'),
                    if (d.section.isNotEmpty) InfoChip('Section : ${d.section}'),
                    if (d.dialogueType.isNotEmpty)
                      InfoChip('${d.dialogueType}${d.studentYear.isNotEmpty ? ' [${d.studentYear}]' : ''}'),
                  ],
                ),
                if (d.dialogue.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(d.dialogue, style: AppTextStyles.body.copyWith(fontSize: 14)),
                  ),
                if (d.objective.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Objective : ${d.objective}', style: AppTextStyles.caption),
                  ),
                DynamicFields(
                  data: d.raw,
                  excludeKeys: const {
                    'lectureDate', 'lectureTime', 'courseCode', 'section', 'dialogueType',
                    'studentYear', 'dialogue', 'objective',
                  },
                ),
              ],
            ),
          ),
      if (_dialogue.isNotEmpty) ...[
        const RecordSectionTitle('Dialogue List'),
        for (final d in _dialogue) RecordCard(child: DynamicFields(data: d)),
      ],
    ];

    return SubPageScaffold(
      title: 'TenToThrive',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No TenToThrive data.',
        children: children,
      ),
    );
  }
}
