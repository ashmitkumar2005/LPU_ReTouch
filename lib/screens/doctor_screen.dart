import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../models/model_utils.dart';
import '../services/auth_service.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Doctor appointment —
///  - `GET /GetDoctors/{token}/{deviceId}/{userId}` → `[{Specialization,
///    SpecializationId, DoctorName, Name, UmsId}]`
///  - `GET /GetDoctorData/{token}/{deviceId}/{userId}/{doctorId}/{M-D-YYYY}`
///    → slots `[{Day, FromTime, ToTime, Name}]`
///  - `POST /SaveAppointment` body `{AccessToken, deviceId, LoginName, Name,
///    DoctorName, SelectedDate, DoctorId, SelectedSlot, Description}`
class DoctorScreen extends StatefulWidget {
  const DoctorScreen({super.key});

  @override
  State<DoctorScreen> createState() => _DoctorScreenState();
}

class _DoctorScreenState extends State<DoctorScreen> {
  final CampusService _service = CampusService();
  final AuthService _auth = AuthService();

  bool _loading = true;
  String? _error;
  List<Doctor> _doctors = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final docs = await _service.fetchDoctors(forceRefresh: forceRefresh);
      if (mounted) setState(() { _doctors = docs; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static String _fmtDate(DateTime d) => '${d.month}-${d.day}-${d.year}';

  Future<void> _openDoctor(Doctor doc) async {
    final now = DateTime.now();
    DateTime date = DateTime(now.year, now.month, now.day);
    final doctorId = doc.umsId.isNotEmpty ? doc.umsId : doc.name;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            Future<List<DoctorSlot>>? slotsFuture;
            slotsFuture ??= _service.fetchDoctorSlots(doctorId: doctorId, date: date);

            Future<void> pickDate() async {
              final picked = await showDatePicker(
                context: ctx,
                initialDate: date,
                firstDate: DateTime(now.year, now.month, now.day),
                lastDate: now.add(const Duration(days: 60)),
              );
              if (picked != null) {
                setSheet(() {
                  date = picked;
                  slotsFuture = _service.fetchDoctorSlots(doctorId: doctorId, date: date);
                });
              }
            }

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  16 + MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: SizedBox(
                  height: MediaQuery.of(ctx).size.height * 0.7,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(doc.doctorName.isNotEmpty ? doc.doctorName : 'Doctor',
                          style: AppTextStyles.headline.copyWith(fontSize: 17)),
                      if (doc.specialization.isNotEmpty)
                        Text(doc.specialization, style: AppTextStyles.caption),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: Text('Date : ${_fmtDate(date)}', style: AppTextStyles.caption)),
                          TextButton.icon(
                            onPressed: pickDate,
                            icon: const Icon(Icons.calendar_today_rounded, size: 16),
                            label: const Text('Change date'),
                          ),
                        ],
                      ),
                      const Divider(),
                      Expanded(
                        child: FutureBuilder<List<DoctorSlot>>(
                          future: slotsFuture,
                          builder: (ctx, snap) {
                            if (snap.connectionState != ConnectionState.done) {
                              return const Center(child: CircularProgressIndicator());
                            }
                            if (snap.hasError) {
                              return Center(
                                child: Text('Could not load slots: ${snap.error}',
                                    textAlign: TextAlign.center),
                              );
                            }
                            final slots = snap.data ?? const [];
                            if (slots.isEmpty) {
                              return Center(
                                child: Text('No slots available for this date.',
                                    style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
                              );
                            }
                            return ListView.builder(
                              itemCount: slots.length,
                              itemBuilder: (ctx, i) {
                                final s = slots[i];
                                final slotLabel = '${s.fromTime} - ${s.toTime}'.trim();
                                return RecordCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              s.day.isNotEmpty ? s.day : 'Slot',
                                              style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                                            ),
                                          ),
                                          if (slotLabel != '-')
                                            InfoChip('${s.fromTime} - ${s.toTime}', color: AppColors.primaryBlue),
                                        ],
                                      ),
                                      if (s.name.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 4),
                                          child: Text(s.name, style: AppTextStyles.caption),
                                        ),
                                        DynamicFields(
                                          data: s.raw,
                                          excludeKeys: const {'Day', 'FromTime', 'ToTime', 'Name'},
                                        ),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton(
                                          onPressed: () => _book(doc, date, slotLabel),
                                          child: const Text('Book'),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _book(Doctor doc, DateTime date, String slotLabel) async {
    final descCtrl = TextEditingController();
    final user = await _auth.getUser() ?? const <String, dynamic>{};
    final userName = asString(user['StudentName'], asString(user['Name'], asString(user['ExtractedName'], '')));

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Book Appointment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${doc.doctorName} · ${_fmtDate(date)} · $slotLabel',
                style: AppTextStyles.caption.copyWith(color: AppColors.textPrimary)),
            const SizedBox(height: 8),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Description / reason'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Book')),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      final resp = await _service.saveAppointment(
        userName: userName,
        doctorName: doc.doctorName,
        selectedDate: _fmtDate(date),
        doctorId: doc.umsId.isNotEmpty ? doc.umsId : doc.name,
        selectedSlot: slotLabel,
        description: descCtrl.text.trim(),
      );
      final map = asMap(resp);
      final res = asMap(map?['SaveAppointmentResult']);
      final rv = res?['ReturnValue'];
      final ok = rv == true || rv == 1 || rv == '1' || rv == 'true' || rv == 'True';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Appointment booked' : (res?.toString() ?? 'Response: $resp')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Booking failed: $e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      for (final d in _doctors)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openDoctor(d),
          child: RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(d.doctorName.isNotEmpty ? d.doctorName : 'Doctor',
                          style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (d.specialization.isNotEmpty) InfoChip(d.specialization),
                    if (d.name.isNotEmpty) InfoChip(d.name, color: AppColors.primaryBlue),
                  ],
                ),
                DynamicFields(
                  data: d.raw,
                  excludeKeys: const {'Specialization', 'SpecializationId', 'DoctorName', 'Name', 'UmsId', 'DoctorId'},
                ),
              ],
            ),
          ),
        ),
    ];

    return SubPageScaffold(
      title: 'Doctor Appointment',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No doctors available.',
        children: children,
      ),
    );
  }
}
