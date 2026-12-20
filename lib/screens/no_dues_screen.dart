import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// No-dues —
///  - `GET /GetStudentNoDues/{userId}/{token}/{deviceId}` → `{NoDueId: [...]}`
///  - `GET /GetStudentNoDueDetails/{token}/{deviceId}/{userId}/{noDueId}`
///    → `{Clearance, ResponsilbeDepartment, AuthorityName, AuthorityRemarks,
///        RemarksBy, RemarksTimestamp, Status, ResponsiblePerson, Name,
///        ContactNo, NoDueSheet, Additional}`
class NoDuesScreen extends StatefulWidget {
  const NoDuesScreen({super.key});

  @override
  State<NoDuesScreen> createState() => _NoDuesScreenState();
}

class _NoDuesScreenState extends State<NoDuesScreen> {
  final CampusService _service = CampusService();

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _ids = const [];
  final Map<String, NoDueDetail?> _details = {};
  final Set<String> _detailLoading = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final rows = await _service.fetchNoDuesList(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _ids = rows;
        _details.clear();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static String? _idOf(Map<String, dynamic> row) {
    for (final k in ['NoDueId', 'NoDueID', 'noDueId', 'Id', 'ID']) {
      final v = row[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  Future<void> _openDetail(String id) async {
    if (_detailLoading.contains(id)) return;
    setState(() => _detailLoading.add(id));
    try {
      final d = await _service.fetchNoDueDetail(id);
      if (!mounted) return;
      setState(() {
        _details[id] = d;
        _detailLoading.remove(id);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _detailLoading.remove(id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load details: $e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (final row in _ids) {
      final id = _idOf(row);
      final detail = id != null ? _details[id] : null;
      final loading = id != null && _detailLoading.contains(id);

      children.add(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: id == null ? null : () => _openDetail(id),
          child: RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        id != null ? 'No Dues #$id' : 'No Dues',
                        style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (loading)
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    else
                      Icon(
                        detail != null ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: AppColors.textTertiary,
                      ),
                  ],
                ),
                DynamicFields(
                  data: row,
                  excludeKeys: const {'NoDueId', 'NoDueID', 'noDueId', 'Id', 'ID'},
                ),
                if (detail != null) ...[
                  const Divider(height: 20),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (detail.clearance.isNotEmpty) InfoChip('Clearance : ${detail.clearance}'),
                      if (detail.status.isNotEmpty) InfoChip(detail.status, color: AppColors.primaryBlue),
                      if (detail.department.isNotEmpty) InfoChip(detail.department),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (detail.authorityName.isNotEmpty)
                    _line('Authority Name', detail.authorityName),
                  if (detail.authorityRemarks.isNotEmpty)
                    _line('Authority Remarks', detail.authorityRemarks),
                  if (detail.remarksBy.isNotEmpty) _line('Remarks By', detail.remarksBy),
                  if (detail.remarksTimestamp.isNotEmpty)
                    _line('Time', detail.remarksTimestamp),
                  if (detail.responsiblePerson.isNotEmpty || detail.name.isNotEmpty)
                    _line('Responsible', '${detail.responsiblePerson}${detail.name.isNotEmpty ? ' : ${detail.name}' : ''}'),
                  if (detail.contactNo.isNotEmpty) _line('Contact No', detail.contactNo),
                  if (detail.noDueSheet.isNotEmpty) _line('NoDueSheet', detail.noDueSheet),
                  if (detail.additional.isNotEmpty) _line('Additional', detail.additional),
                  DynamicFields(
                    data: detail.raw,
                    excludeKeys: const {
                      'Clearance', 'ResponsilbeDepartment', 'ResponsibleDepartment', 'AuthorityName',
                      'AuthorityRemarks', 'RemarksBy', 'RemarksTimestamp', 'Status',
                      'ResponsiblePerson', 'Name', 'ContactNo', 'NoDueSheet', 'Additional',
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return SubPageScaffold(
      title: 'No Dues',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No no-dues records.',
        children: children,
      ),
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Text(
          '$label : $value',
          style: AppTextStyles.caption.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}
