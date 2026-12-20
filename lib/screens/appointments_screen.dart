import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/model_utils.dart';
import '../services/academic_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Scheduled appointments with university staff —
/// `GET /GetScheduleAppointment/{token}/{deviceId}/{userId}/{search}` →
/// rows `{PersonName, DateOfAppointment, AppointmentWith, Purpose, EntryDate,
/// TimeRequested, Status}` (`4435.…js`).
class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  final AcademicService _service = AcademicService();
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loading = false;
  bool _searched = false;
  String? _error;
  List<Map<String, dynamic>> _rows = const [];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a name / employee code to search appointments.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() { _loading = true; _error = null; _searched = true; });
    try {
      final rows = await _service.fetchScheduleAppointments(q);
      if (!mounted) return;
      setState(() { _rows = rows; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(hintText: 'Appointment with (name / code)', isDense: true),
              onSubmitted: (_) => _search(),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: _loading ? null : _search,
            child: _loading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Search'),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      if (_searched && !_loading && _error == null && _rows.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text('No appointments found.',
                style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
          ),
        ),
      for (final r in _rows)
        RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(asString(r['PersonName'], asString(r['Name'], 'Appointment')),
                        style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  if (asString(r['Status']).isNotEmpty) InfoChip(asString(r['Status'])),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (asString(r['AppointmentWith']).isNotEmpty)
                    InfoChip('With : ${r['AppointmentWith']}', color: AppColors.primaryBlue),
                  if (asString(r['DateOfAppointment']).isNotEmpty)
                    InfoChip('Date : ${r['DateOfAppointment']}'),
                  if (asString(r['TimeRequested']).isNotEmpty)
                    InfoChip('Time : ${r['TimeRequested']}'),
                  if (asString(r['Purpose']).isNotEmpty) InfoChip('Purpose : ${r['Purpose']}'),
                  if (asString(r['EntryDate']).isNotEmpty) InfoChip('Entry : ${r['EntryDate']}'),
                ],
              ),
              DynamicFields(
                data: r,
                excludeKeys: const {
                  'PersonName', 'Name', 'DateOfAppointment', 'AppointmentWith', 'Purpose',
                  'EntryDate', 'TimeRequested', 'Status',
                },
              ),
            ],
          ),
        ),
    ];

    return SubPageScaffold(
      title: 'Appointments',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _search,
        onRefresh: _search,
        emptyText: 'Search to see scheduled appointments.',
        children: children,
      ),
    );
  }
}
