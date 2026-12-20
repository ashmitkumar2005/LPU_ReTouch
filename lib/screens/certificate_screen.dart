import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../models/model_utils.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Certificates — `GET /GetCertificateRequest/{token}/{deviceId}/{userId}` →
/// `{user: {Name, FatherName, MotherName, DegreeName, ProgramName},
///   Grades: [...], GradeCount, Defaulters: [{Grade, DefaulterReason,
///   MarkedDate}]}` (`3291.…js`).
class CertificateScreen extends StatefulWidget {
  const CertificateScreen({super.key});

  @override
  State<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends State<CertificateScreen> {
  final CampusService _service = CampusService();
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final data = await _service.fetchCertificateRequests(forceRefresh: forceRefresh);
      if (mounted) setState(() { _data = data; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final user = asMap(data?['user']) ?? <String, dynamic>{};
    final grades = asMapList(data?['Grades']);
    final defaulters = asMapList(data?['Defaulters']).map(CertificateDefaulter.fromJson).toList();
    final gradeCount = data?['GradeCount']?.toString() ?? '';

    final children = <Widget>[
      if (user.isNotEmpty) ...[
        const RecordSectionTitle('Student'),
        RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (asString(user['Name']).isNotEmpty)
                Text(asString(user['Name']), style: AppTextStyles.headline.copyWith(fontSize: 17)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (asString(user['FatherName']).isNotEmpty) InfoChip('Father : ${user['FatherName']}'),
                  if (asString(user['MotherName']).isNotEmpty) InfoChip('Mother : ${user['MotherName']}'),
                  if (asString(user['DegreeName']).isNotEmpty) InfoChip(asString(user['DegreeName'])),
                  if (asString(user['ProgramName']).isNotEmpty)
                    InfoChip(asString(user['ProgramName']), color: AppColors.primaryBlue),
                ],
              ),
              DynamicFields(
                data: user,
                excludeKeys: const {'Name', 'FatherName', 'MotherName', 'DegreeName', 'ProgramName'},
              ),
            ],
          ),
        ),
      ],
      if (gradeCount.isNotEmpty || grades.isNotEmpty) ...[
        RecordSectionTitle('Grades${gradeCount.isNotEmpty ? ' ($gradeCount)' : ''}'),
        if (grades.isEmpty)
          Text('No grades.', style: AppTextStyles.caption)
        else
          for (final g in grades) RecordCard(child: DynamicFields(data: g)),
      ],
      const RecordSectionTitle('Defaulters'),
      if (defaulters.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: Text('No defaulters.',
                style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
          ),
        )
      else
        for (final d in defaulters)
          RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (d.grade.isNotEmpty)
                  Text(d.grade, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                if (d.defaulterReason.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Reason : ${d.defaulterReason}',
                        style: AppTextStyles.caption.copyWith(color: AppColors.error)),
                  ),
                if (d.markedDate.isNotEmpty)
                  Text('Marked : ${d.markedDate}', style: AppTextStyles.caption),
                DynamicFields(
                  data: d.raw,
                  excludeKeys: const {'Grade', 'DefaulterReason', 'MarkedDate'},
                ),
              ],
            ),
          ),
      if (data != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: RecordCard(
            child: DynamicFields(
              data: data,
              excludeKeys: const {'user', 'Grades', 'GradeCount', 'Defaulters'},
            ),
          ),
        ),
    ];

    return SubPageScaffold(
      title: 'Certificates',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No certificate data.',
        children: children,
      ),
    );
  }
}
