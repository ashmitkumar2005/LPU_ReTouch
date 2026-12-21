import 'package:flutter/material.dart';

import '../core/submission/campus/campus_submission_support.dart';
import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../models/model_utils.dart';
import '../services/academic_service.dart';
import '../services/api_client.dart';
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
  final SubmissionController _bookingController = SubmissionController();

  bool _loading = true;
  String? _error;
  List<Doctor> _doctors = const [];
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _bookingController.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    final generation = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final docs = await _service.fetchDoctors(forceRefresh: forceRefresh);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _doctors = docs;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = 'Could not load doctors. Please try again.';
        _loading = false;
      });
    }
  }

  static String _fmtDate(DateTime d) => '${d.month}-${d.day}-${d.year}';

  void _showMessage(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        action: action,
      ),
    );
  }

  Future<void> _openDoctor(Doctor doc) async {
    final doctorId = doc.umsId.isNotEmpty ? doc.umsId : doc.name;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DoctorSlotsSheet(
        key: ValueKey<String>('doctor-sheet-$doctorId'),
        doctor: doc,
        doctorId: doctorId,
        service: _service,
        bookingController: _bookingController,
        onBook: _book,
      ),
    );
  }

  Future<bool> _book(Doctor doc, DateTime date, String slotLabel) async {
    final hadUncertain = _bookingController.outcome?.isUncertain ?? false;
    if (!_bookingController.beginValidation()) return false;

    // Snapshot the immutable selection before any asynchronous work or dialog.
    final doctorId = doc.umsId.isNotEmpty ? doc.umsId : doc.name;
    final doctorName = doc.doctorName;
    final selectedDate = _fmtDate(date);
    final selectedSlot = slotLabel;
    final descCtrl = TextEditingController();
    var keepGuard = true;

    try {
      if (doctorId.trim().isEmpty ||
          doctorName.trim().isEmpty ||
          selectedDate.trim().isEmpty ||
          selectedSlot.trim().isEmpty) {
        _bookingController.cancelValidation();
        keepGuard = false;
        _showMessage(CampusSubmissionMessages.appointmentRejection);
        return false;
      }

      final user = await _auth.getUser() ?? const <String, dynamic>{};
      final userName = asString(user['StudentName'],
          asString(user['Name'], asString(user['ExtractedName'], '')));
      final token = await ApiClient().token;
      final userId = await ApiClient().userId;
      if (!mounted) {
        _bookingController.cancelValidation();
        keepGuard = false;
        return false;
      }
      if (token.isEmpty || userId.isEmpty) {
        final outcome = classifyCampusSubmissionError(
          kCampusNotLoggedInError,
          rejectionFallback: CampusSubmissionMessages.appointmentRejection,
          uncertainMessage: CampusSubmissionMessages.appointmentUncertain,
          preDispatchMessage: CampusSubmissionMessages.signInAgain,
        );
        _bookingController.complete(outcome);
        keepGuard = false;
        _showMessage(outcome.message);
        return false;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Book Appointment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${doc.doctorName} · $selectedDate · $selectedSlot',
                  style: AppTextStyles.caption
                      .copyWith(color: AppColors.textPrimary)),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration:
                    const InputDecoration(hintText: 'Description / reason'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Book')),
          ],
        ),
      );
      if (confirmed != true || !mounted) {
        _bookingController.cancelValidation();
        keepGuard = false;
        return false;
      }
      final description = descCtrl.text.trim();

      if (hadUncertain) {
        final action = await showDialog<_UncertainBookingAction>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Previous booking unconfirmed'),
            content: const Text(
              'The previous appointment request was not confirmed. Booking again may create a duplicate appointment.',
            ),
            actions: [
              TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, _UncertainBookingAction.cancel),
                  child: const Text('Cancel')),
              TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, _UncertainBookingAction.check),
                  child: const Text('Check appointments')),
              TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, _UncertainBookingAction.bookAnyway),
                  child: const Text('Book anyway')),
            ],
          ),
        );
        if (action != _UncertainBookingAction.bookAnyway) {
          _bookingController.cancelValidation();
          keepGuard = false;
          if (action == _UncertainBookingAction.check && mounted) {
            await _checkAppointments(doctorName);
          }
          return false;
        }
      }

      if (!_bookingController.startSubmission()) {
        keepGuard = false;
        return false;
      }

      SubmissionOutcome outcome;
      try {
        final resp = await _service.saveAppointment(
          userName: userName,
          doctorName: doctorName,
          selectedDate: selectedDate,
          doctorId: doctorId,
          selectedSlot: selectedSlot,
          description: description,
        );
        outcome = classifyAppointmentResponse(resp);
      } catch (error) {
        outcome = classifyCampusSubmissionError(
          error,
          rejectionFallback: CampusSubmissionMessages.appointmentRejection,
          uncertainMessage: CampusSubmissionMessages.appointmentUncertain,
          preDispatchMessage: CampusSubmissionMessages.signInAgain,
        );
      }

      _bookingController.complete(outcome);
      keepGuard = false;
      if (!mounted) return false;

      if (outcome.isUncertain) {
        _showMessage(
          outcome.message,
          action: SnackBarAction(
            label: 'Check appointments',
            onPressed: () => _checkAppointments(doctorName),
          ),
        );
      } else {
        _showMessage(outcome.message);
      }
      return outcome.isSuccess;
    } finally {
      descCtrl.dispose();
      if (keepGuard &&
          !_bookingController.isDisposed &&
          _bookingController.isBusy) {
        _bookingController.complete(
          const SubmissionOutcome.uncertain(
              CampusSubmissionMessages.appointmentUncertain),
        );
      }
    }
  }

  Future<void> _checkAppointments(String doctorName) async {
    final query = doctorName.trim();
    if (query.isEmpty) {
      _showMessage('Enter a doctor name to check appointments.');
      return;
    }
    try {
      final rows = await AcademicService().fetchScheduleAppointments(query);
      if (!mounted) return;
      final needle = query.toLowerCase();
      final lines = <String>[];
      for (final row in rows) {
        if (lines.length >= 10) break;
        final withWhom = asString(row['AppointmentWith']);
        final person = asString(row['PersonName'], asString(row['Name']));
        final matches = withWhom.toLowerCase().contains(needle) ||
            person.toLowerCase().contains(needle);
        if (!matches) continue;
        final date = asString(row['DateOfAppointment']);
        final time = asString(row['TimeRequested']);
        final status = asString(row['Status']);
        final parts = [date, time, status]
            .where((part) => part.isNotEmpty)
            .toList();
        if (parts.isNotEmpty) lines.add(parts.join(' · '));
      }
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Appointments (read-only)'),
          content: SingleChildScrollView(
            child: Text(
              lines.isEmpty
                  ? 'No matching appointment found. A booking may still be processing.'
                  : lines.join('\n'),
              style: AppTextStyles.caption,
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not check appointments. Please try again.');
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
                      child: Text(
                          d.doctorName.isNotEmpty ? d.doctorName : 'Doctor',
                          style: AppTextStyles.subhead
                              .copyWith(fontWeight: FontWeight.w800)),
                    ),
                    const Icon(Icons.chevron_right_rounded,
                        color: AppColors.textTertiary),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (d.specialization.isNotEmpty) InfoChip(d.specialization),
                    if (d.name.isNotEmpty)
                      InfoChip(d.name, color: AppColors.primaryBlue),
                  ],
                ),
                DynamicFields(
                  data: d.raw,
                  excludeKeys: const {
                    'Specialization',
                    'SpecializationId',
                    'DoctorName',
                    'Name',
                    'UmsId',
                    'DoctorId'
                  },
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

enum _UncertainBookingAction { cancel, check, bookAnyway }

class _DoctorSlotsSheet extends StatefulWidget {
  final Doctor doctor;
  final String doctorId;
  final CampusService service;
  final SubmissionController bookingController;
  final Future<bool> Function(Doctor doc, DateTime date, String slotLabel)
      onBook;

  const _DoctorSlotsSheet({
    super.key,
    required this.doctor,
    required this.doctorId,
    required this.service,
    required this.bookingController,
    required this.onBook,
  });

  @override
  State<_DoctorSlotsSheet> createState() => _DoctorSlotsSheetState();
}

class _DoctorSlotsSheetState extends State<_DoctorSlotsSheet> {
  late DateTime _date;
  late Future<List<DoctorSlot>> _slotsFuture;
  int _slotRequestGeneration = 0;
  String? _activeSlot;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _date = DateTime(now.year, now.month, now.day);
    _slotsFuture = _fetchSlots(_date);
  }

  Future<List<DoctorSlot>> _fetchSlots(DateTime date) {
    final request = ++_slotRequestGeneration;
    final doctorId = widget.doctorId;
    final future = widget.service.fetchDoctorSlots(
      doctorId: doctorId,
      date: date,
    );
    // FutureBuilder ignores outdated futures; this guard additionally keeps
    // the screen honest if a stale completion is ever observed directly.
    return future.then((slots) {
      if (request != _slotRequestGeneration) {
        return const <DoctorSlot>[];
      }
      return slots;
    });
  }

  void _reloadSlots() {
    setState(() {
      _slotsFuture = _fetchSlots(_date);
    });
  }

  Future<void> _pickDate() async {
    if (widget.bookingController.isBusy) return;
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 60)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = picked;
      _slotsFuture = _fetchSlots(picked);
    });
  }

  Future<void> _bookSlot(String slotLabel) async {
    if (widget.bookingController.isBusy) return;
    final date = _date;
    setState(() => _activeSlot = slotLabel);
    try {
      final booked = await widget.onBook(widget.doctor, date, slotLabel);
      if (!mounted) return;
      if (booked) _reloadSlots();
    } finally {
      if (mounted) setState(() => _activeSlot = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.7,
          child: ListenableBuilder(
            listenable: widget.bookingController,
            builder: (context, _) {
              final busy = widget.bookingController.isBusy;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      widget.doctor.doctorName.isNotEmpty
                          ? widget.doctor.doctorName
                          : 'Doctor',
                      style: AppTextStyles.headline.copyWith(fontSize: 17)),
                  if (widget.doctor.specialization.isNotEmpty)
                    Text(widget.doctor.specialization,
                        style: AppTextStyles.caption),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Date : ${_DoctorScreenState._fmtDate(_date)}',
                            style: AppTextStyles.caption),
                      ),
                      TextButton.icon(
                        onPressed: busy ? null : _pickDate,
                        icon: const Icon(Icons.calendar_today_rounded, size: 16),
                        label: const Text('Change date'),
                      ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: FutureBuilder<List<DoctorSlot>>(
                      future: _slotsFuture,
                      builder: (ctx, snap) {
                        if (snap.connectionState != ConnectionState.done) {
                          return const Center(
                              child: CircularProgressIndicator());
                        }
                        if (snap.hasError) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                    'Could not load slots. Please try again.',
                                    textAlign: TextAlign.center),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: busy ? null : _reloadSlots,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          );
                        }
                        final slots = snap.data ?? const <DoctorSlot>[];
                        if (slots.isEmpty) {
                          return const Center(
                            child: Text('No slots available for this date.',
                                style: AppTextStyles.body),
                          );
                        }
                        return ListView.builder(
                          itemCount: slots.length,
                          itemBuilder: (ctx, i) {
                            final s = slots[i];
                            final slotLabel =
                                '${s.fromTime} - ${s.toTime}'.trim();
                            final active = busy && _activeSlot == slotLabel;
                            return RecordCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          s.day.isNotEmpty ? s.day : 'Slot',
                                          style: AppTextStyles.subhead
                                              .copyWith(
                                                  fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      if (slotLabel != '-')
                                        InfoChip('${s.fromTime} - ${s.toTime}',
                                            color: AppColors.primaryBlue),
                                    ],
                                  ),
                                  if (s.name.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(s.name,
                                          style: AppTextStyles.caption),
                                    ),
                                  DynamicFields(
                                    data: s.raw,
                                    excludeKeys: const {
                                      'Day',
                                      'FromTime',
                                      'ToTime',
                                      'Name'
                                    },
                                  ),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      onPressed: busy
                                          ? null
                                          : () => _bookSlot(slotLabel),
                                      child: active
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2),
                                            )
                                          : const Text('Book'),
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
              );
            },
          ),
        ),
      ),
    );
  }
}
