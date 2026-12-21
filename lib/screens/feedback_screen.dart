import 'package:flutter/material.dart';

import '../core/submission/engagement/engagement_submission.dart';
import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/engagement_models.dart';
import '../models/model_utils.dart';
import '../services/engagement_service.dart';
import '../utils/feature_eligibility.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Feedback hub —
///  - Student Feedback → UMS GET /GetStudentFeedbackData/{userId}/{token}/{deviceId}
///    (`{Questions: [{Id, Question, Type}], Schedule: [{Id, ClassDate,
///    AttendanceType, CourseCode, FacultyLogin, date}]}`) and
///    POST /SaveStudentFeedback body `{ScheduleId, QId1..3, Rating1..3 (1-5),
///    Remarks, RegNo, AccessToken, DeviceId}` (`2873.…js`).
///  - GL Feedback → mobileapi /api/Student/GetGLFeedbackQues
///    (`{guestLectures: [{id, glName, description}], feedbackQuestions:
///    [{pid, qno, controlType, question}]}`) and
///    POST /api/Student/SaveGLFeedbackResponse `{masterId,
///    glFeedbackResponses: [{qId, response}]}` (`3927.…js`).
///  - Categories → mobileapi /api/Student/SelectfeedbackCategory
///    → /api/Student/SelectFeedbackQuestions/{categoryId}
///  - LT / TD     → /api/LTFeedback/ListQuestions, /api/Student/GetQuestionCluesByReg
class FeedbackScreen extends StatefulWidget {
  /// Role used only for the existing feedback-tab visibility policy. Defaults
  /// to regular student; no role is read from or persisted by this screen.
  final FeatureRole role;

  const FeedbackScreen({super.key, this.role = FeatureRole.student});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final EngagementService _service = EngagementService();

  bool _loading = true;
  String? _error;
  int _loadGeneration = 0;
  StudentFeedbackData? _studentFeedback;
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _glLectures = const [];
  List<Map<String, dynamic>> _glQuestions = const [];
  List<Map<String, dynamic>> _ltQuestions = const [];
  List<Map<String, dynamic>> _tdClues = const [];

  // Independent per-form submission controllers and state.
  final SubmissionController _studentController = SubmissionController();
  String? _scheduleId;
  final Map<String, String> _ratings = {};
  final TextEditingController _remarksCtrl = TextEditingController();

  final SubmissionController _glController = SubmissionController();
  String? _glLectureId;
  final Map<String, String> _glAnswers = {};
  final Map<String, TextEditingController> _glText = {};

  final SubmissionController _odlController = SubmissionController();
  String? _selectedCategoryId;
  List<Map<String, dynamic>> _categoryQuestions = const [];
  bool _questionsLoading = false;
  int _categoryGeneration = 0;
  final Map<String, String> _odlAnswers = {};

  final SubmissionController _sdcController = SubmissionController();
  List<Map<String, dynamic>> _sdcCourses = const [];
  List<Map<String, dynamic>> _sdcQuestions = const [];
  String? _sdcCourseCode;
  DateTime _sdcDate = DateTime.now();
  final Map<String, String> _sdcAnswers = {};
  final TextEditingController _sdcText = TextEditingController();

  final Map<int, SubmissionController> _tdSubmitControllers = {};
  final Map<int, TextEditingController> _tdControllers = {};
  final Map<int, String> _tdResults = {};

  final SubmissionController _refController = SubmissionController();
  List<Map<String, dynamic>> _refList = const [];
  String? _refNo;
  List<Map<String, dynamic>> _refDetails = const [];
  int _refRating = 0;
  String? _refHelp;
  final TextEditingController _refRemarks = TextEditingController();
  int _refGeneration = 0;

  static const _sdcOutcomeOptions = [
    'Strongly Disagree',
    'Disagree',
    'Neutral',
    'Agree',
    'Strongly Agree',
  ];

  static const _radioOptions = [
    'Strongly Agree',
    'Agree',
    'Neutral',
    'Disagree',
    'Strongly Disagree',
  ];
  static const _percentOptions = [
    '90% - 100%',
    '80% - 89%',
    '70% - 79%',
    '60% - 69%',
    '50% - 59%',
  ];

  bool get _odlVisible => StudentFeatureEligibility.isFeedbackTabVisible(
        FeedbackTab.odl,
        role: widget.role,
      );

  @override
  void initState() {
    super.initState();
    _addControllerListener(_studentController);
    _addControllerListener(_glController);
    _addControllerListener(_odlController);
    _addControllerListener(_sdcController);
    _addControllerListener(_refController);
    _load();
  }

  void _addControllerListener(SubmissionController controller) {
    controller.addListener(_onSubmissionStateChanged);
  }

  void _onSubmissionStateChanged() {
    if (mounted) setState(() {});
  }

  SubmissionController _tdSubmitController(int index) {
    return _tdSubmitControllers.putIfAbsent(index, () {
      final controller = SubmissionController();
      controller.addListener(_onSubmissionStateChanged);
      return controller;
    });
  }

  @override
  void dispose() {
    _studentController.removeListener(_onSubmissionStateChanged);
    _glController.removeListener(_onSubmissionStateChanged);
    _odlController.removeListener(_onSubmissionStateChanged);
    _sdcController.removeListener(_onSubmissionStateChanged);
    _refController.removeListener(_onSubmissionStateChanged);
    _studentController.dispose();
    _glController.dispose();
    _odlController.dispose();
    _sdcController.dispose();
    _refController.dispose();
    for (final c in _tdSubmitControllers.values) {
      c.removeListener(_onSubmissionStateChanged);
      c.dispose();
    }
    _tdSubmitControllers.clear();
    _remarksCtrl.dispose();
    _sdcText.dispose();
    _refRemarks.dispose();
    for (final c in _glText.values) {
      c.dispose();
    }
    for (final c in _tdControllers.values) {
      c.dispose();
    }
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
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (_) {
          // Local generic error state only; never log raw exceptions,
          // payloads, IDs or student data.
          return null;
        }
      }

      final includeOdl = _odlVisible;
      Future<dynamic> optionalFetch(Future<dynamic> Function() fetch) =>
          includeOdl ? safe<dynamic>(fetch) : Future<dynamic>.value(null);

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchStudentFeedback(forceRefresh: forceRefresh)),
        optionalFetch(
          () => _service.fetchFeedbackCategories(forceRefresh: forceRefresh),
        ),
        safe(() => _service.fetchGlFeedbackData(forceRefresh: forceRefresh)),
        safe(() => _service.fetchLtFeedbackQuestions()),
        safe(() => _service.fetchTdClues(forceRefresh: forceRefresh)),
        safe(() => _service.fetchSdcCourses(forceRefresh: forceRefresh)),
        safe(() => _service.fetchSdcQuestions(forceRefresh: forceRefresh)),
        safe(() => _service.fetchRefFeedbackList(forceRefresh: forceRefresh)),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      final gl = asMap(r[2]);
      setState(() {
        _studentFeedback = r[0] as StudentFeedbackData?;
        _categories = (r[1] as List<Map<String, dynamic>>?) ?? const [];
        _glLectures = asMapList(gl?['guestLectures']);
        _glQuestions = asMapList(gl?['feedbackQuestions']);
        _ltQuestions = (r[3] as List<Map<String, dynamic>>?) ?? const [];
        _tdClues = (r[4] as List<Map<String, dynamic>>?) ?? const [];
        _sdcCourses = (r[5] as List<Map<String, dynamic>>?) ?? const [];
        _sdcQuestions = (r[6] as List<Map<String, dynamic>>?) ?? const [];
        _refList = (r[7] as List<Map<String, dynamic>>?) ?? const [];
        _loading = false;
        if (r.every((x) => x == null)) {
          _error = 'Could not load feedback data.';
        }
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = 'Could not load feedback data.';
        _loading = false;
      });
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<bool> _confirmUncertainResubmit(String message) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Previous submission unconfirmed'),
        content: Text(
          '$message\n\nSubmitting again may create a duplicate submission. '
          'Submit again deliberately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Submit anyway'),
          ),
        ],
      ),
    );
    return result == true;
  }

  // ── Student feedback ──────────────────────────────────────────────────────

  List<Map<String, dynamic>> get _scheduleList =>
      asMapList(_studentFeedback?.schedule);

  List<Map<String, dynamic>> get _filteredStudentQuestions {
    final all = _studentFeedback?.questions ?? const <Map<String, dynamic>>[];
    if (_scheduleId == null) return const [];
    final schedule = _scheduleList.firstWhere(
      (s) => s['Id']?.toString() == _scheduleId,
      orElse: () => const {},
    );
    final type = schedule['AttendanceType']?.toString();
    if (type == null || type.isEmpty) return all.take(3).toList();
    return all.where((q) => q['Type']?.toString() == type).take(3).toList();
  }

  Future<void> _submitStudentFeedback() async {
    if (!mounted) return;
    final controller = _studentController;
    if (!controller.beginValidation()) return;
    try {
      final qs = _filteredStudentQuestions;
      final scheduleId = _scheduleId;
      if (scheduleId == null) {
        controller.cancelValidation();
        _snack('Select a class schedule first.');
        return;
      }
      if (qs.isEmpty) {
        controller.cancelValidation();
        _snack('No feedback questions for this schedule.');
        return;
      }
      for (final q in qs) {
        final id = q['Id']?.toString() ?? '';
        if (!_ratings.containsKey(id)) {
          controller.cancelValidation();
          _snack('Kindly provide rating for all questions!');
          return;
        }
      }

      final qids = <String>[
        for (var i = 0; i < 3; i++)
          i < qs.length ? (qs[i]['Id']?.toString() ?? '') : '',
      ];
      String ratingFor(int i) {
        final id = qids[i];
        return id.isEmpty ? '' : (_ratings[id] ?? '');
      }

      // Immutable payload snapshot captured before any confirmation await.
      final snapshot = (
        scheduleId: scheduleId,
        qId1: qids[0],
        rating1: ratingFor(0),
        qId2: qids[1],
        rating2: ratingFor(1),
        qId3: qids[2],
        rating3: ratingFor(2),
        remarks: _remarksCtrl.text.trim(),
      );

      final previous = controller.outcome;
      if (previous?.isUncertain == true) {
        final confirmed = await _confirmUncertainResubmit(
          kStudentFeedbackUncertainMessage,
        );
        if (!mounted) {
          controller.cancelValidation();
          return;
        }
        if (!confirmed) {
          controller.cancelValidation();
          if (mounted) setState(() {});
          return;
        }
      }

      if (!mounted || !controller.startSubmission()) {
        controller.cancelValidation();
        return;
      }
      final outcome = await _runStudentFeedback(snapshot);
      controller.complete(outcome);
      if (!mounted) return;
      _snack(outcome.message);
      if (outcome.isSuccess) {
        setState(() {
          _ratings.clear();
          _remarksCtrl.clear();
        });
        await _load(forceRefresh: true);
      }
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kStudentFeedbackUncertainMessage),
        );
      }
    }
  }

  Future<SubmissionOutcome> _runStudentFeedback(
    ({
      String scheduleId,
      String qId1,
      String rating1,
      String qId2,
      String rating2,
      String qId3,
      String rating3,
      String remarks,
    }) snapshot,
  ) async {
    try {
      return await _service.submitStudentFeedbackOutcome(
        scheduleId: snapshot.scheduleId,
        qId1: snapshot.qId1,
        rating1: snapshot.rating1,
        qId2: snapshot.qId2,
        rating2: snapshot.rating2,
        qId3: snapshot.qId3,
        rating3: snapshot.rating3,
        remarks: snapshot.remarks,
      );
    } catch (e) {
      return classifySubmissionError(
        e,
        rejectionFallback: kStudentFeedbackRejectionMessage,
        uncertainMessage: kStudentFeedbackUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kStudentFeedbackPreDispatchMessage,
      );
    }
  }

  // ── GL feedback ───────────────────────────────────────────────────────────

  Future<void> _submitGlFeedback() async {
    if (!mounted) return;
    final controller = _glController;
    if (!controller.beginValidation()) return;
    try {
      final lectureId = _glLectureId;
      if (lectureId == null) {
        controller.cancelValidation();
        _snack('Please select a Guest Lecture.');
        return;
      }
      final responses = <Map<String, String>>[];
      for (final q in _glQuestions) {
        final qno = q['qno']?.toString() ?? '';
        final control = q['controlType']?.toString() ?? '';
        final answer = control == 'TextBox'
            ? (_glText[qno]?.text.trim() ?? '')
            : (_glAnswers[qno] ?? '');
        if (answer.isEmpty) {
          controller.cancelValidation();
          _snack('Please answer all questions.');
          return;
        }
        responses.add(
          Map<String, String>.unmodifiable({
            'qId': (q['pid'] ?? qno).toString(),
            'response': answer,
          }),
        );
      }
      final snapshot = (
        masterId: lectureId,
        responses: List<Map<String, String>>.unmodifiable(responses),
      );

      final previous = controller.outcome;
      if (previous?.isUncertain == true) {
        final confirmed = await _confirmUncertainResubmit(
          kGlFeedbackUncertainMessage,
        );
        if (!mounted) {
          controller.cancelValidation();
          return;
        }
        if (!confirmed) {
          controller.cancelValidation();
          if (mounted) setState(() {});
          return;
        }
      }

      if (!mounted || !controller.startSubmission()) {
        controller.cancelValidation();
        return;
      }
      final outcome = await _runGlFeedback(snapshot);
      controller.complete(outcome);
      if (!mounted) return;
      _snack(outcome.message);
      if (outcome.isSuccess) {
        setState(() {
          _glAnswers.clear();
          for (final c in _glText.values) {
            c.clear();
          }
        });
      }
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kGlFeedbackUncertainMessage),
        );
      }
    }
  }

  Future<SubmissionOutcome> _runGlFeedback(
    ({String masterId, List<Map<String, String>> responses}) snapshot,
  ) async {
    try {
      return await _service.submitGlFeedbackOutcome(
        masterId: snapshot.masterId,
        responses: snapshot.responses,
      );
    } catch (e) {
      return classifySubmissionError(
        e,
        rejectionFallback: kGlFeedbackRejectionMessage,
        uncertainMessage: kGlFeedbackUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kGlFeedbackPreDispatchMessage,
      );
    }
  }

  // ── Category questions (ODL feedback) ─────────────────────────────────────

  static String? _idOf(Map<String, dynamic> m) {
    for (final k in [
      'Id',
      'ID',
      'id',
      'CategoryId',
      'Value',
      'FeedBackCategoryId',
    ]) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  Future<void> _selectCategory(Map<String, dynamic> c) async {
    if (_odlController.isBusy) return;
    final id = _idOf(c);
    if (id == null) return;
    final generation = ++_categoryGeneration;
    if (_selectedCategoryId == id) {
      setState(() {
        _selectedCategoryId = null;
        _categoryQuestions = const [];
        _odlAnswers.clear();
        _questionsLoading = false;
      });
      return;
    }
    setState(() {
      _selectedCategoryId = id;
      _questionsLoading = true;
      _categoryQuestions = const [];
      _odlAnswers.clear();
    });
    try {
      final qs = await _service.fetchFeedbackQuestions(id);
      if (!mounted ||
          generation != _categoryGeneration ||
          _selectedCategoryId != id) {
        return;
      }
      setState(() {
        _categoryQuestions = qs;
        _questionsLoading = false;
      });
    } catch (_) {
      if (!mounted ||
          generation != _categoryGeneration ||
          _selectedCategoryId != id) {
        return;
      }
      setState(() => _questionsLoading = false);
      _snack('Could not load feedback questions. Please try again.');
    }
  }

  static String _odlQid(Map<String, dynamic> q, int index) {
    for (final k in ['id', 'Id', 'ID', 'questionId', 'QuestionId']) {
      final v = q[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '$index';
  }

  Future<void> _submitOdlFeedback() async {
    if (!mounted) return;
    final controller = _odlController;
    if (!controller.beginValidation()) return;
    try {
      final qs = _categoryQuestions;
      if (qs.isEmpty) {
        controller.cancelValidation();
        return;
      }
      final responses = <Map<String, dynamic>>[];
      for (var i = 0; i < qs.length; i++) {
        final qid = _odlQid(qs[i], i);
        if (!_odlAnswers.containsKey(qid)) {
          controller.cancelValidation();
          _snack('Please answer all questions');
          return;
        }
        responses.add(
          Map<String, dynamic>.unmodifiable({
            'questionId': int.tryParse(qid) ?? qid,
            'response': _odlAnswers[qid]!,
            'remarks': '',
          }),
        );
      }
      final snapshot =
          (responses: List<Map<String, dynamic>>.unmodifiable(responses),);

      final previous = controller.outcome;
      if (previous?.isUncertain == true) {
        final confirmed = await _confirmUncertainResubmit(
          kOdlUncertainMessage,
        );
        if (!mounted) {
          controller.cancelValidation();
          return;
        }
        if (!confirmed) {
          controller.cancelValidation();
          if (mounted) setState(() {});
          return;
        }
      }

      if (!mounted || !controller.startSubmission()) {
        controller.cancelValidation();
        return;
      }
      final outcome = await _runOdlFeedback(snapshot);
      controller.complete(outcome);
      if (!mounted) return;
      _snack(outcome.message);
      if (outcome.isSuccess) {
        setState(() => _odlAnswers.clear());
        await _load(forceRefresh: true);
      }
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kOdlUncertainMessage),
        );
      }
    }
  }

  Future<SubmissionOutcome> _runOdlFeedback(
    ({List<Map<String, dynamic>> responses}) snapshot,
  ) async {
    try {
      return await _service.submitOdlFeedbackOutcome(
        responses: snapshot.responses,
      );
    } catch (e) {
      return classifySubmissionError(
        e,
        rejectionFallback: kOdlRejectionMessage,
        uncertainMessage: kOdlUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kOdlPreDispatchMessage,
      );
    }
  }

  // ── SDC feedback ──────────────────────────────────────────────────────────

  static String _sdcPid(Map<String, dynamic> q) {
    for (final k in ['pid', 'Pid', 'PID', 'id', 'Id', 'ID']) {
      final v = q[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  static String _courseCodeOf(Map<String, dynamic> c) {
    for (final k in ['courseCode', 'CourseCode', 'code', 'Code']) {
      final v = c[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    final name = (c['courseName'] ?? c['CourseName'] ?? '').toString();
    return name.split(':').first.trim();
  }

  Future<void> _pickSdcDate() async {
    if (_sdcController.isBusy) return;
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _sdcDate,
      firstDate: now.subtract(const Duration(days: 120)),
      lastDate: now.add(const Duration(days: 1)),
    );
    if (picked != null && mounted) setState(() => _sdcDate = picked);
  }

  Future<void> _submitSdcFeedback() async {
    if (!mounted) return;
    final controller = _sdcController;
    if (!controller.beginValidation()) return;
    try {
      final courseCode = _sdcCourseCode;
      if (courseCode == null || courseCode.isEmpty) {
        controller.cancelValidation();
        _snack('Select a course first.');
        return;
      }
      final answers = <Map<String, String>>[];
      for (final q in _sdcQuestions) {
        final pid = _sdcPid(q);
        if (pid.isEmpty) continue;
        if (pid == '100000') {
          final text = _sdcText.text.trim();
          if (text.isNotEmpty) {
            answers.add(
              Map<String, String>.unmodifiable({
                'QId': '100000',
                'Response': text,
              }),
            );
          }
          continue;
        }
        final a = _sdcAnswers[pid];
        if (a == null || a.isEmpty) {
          controller.cancelValidation();
          _snack('Please answer all questions.');
          return;
        }
        answers.add(
          Map<String, String>.unmodifiable({'QId': pid, 'Response': a}),
        );
      }
      final d = _sdcDate;
      final dateStr =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final snapshot = (
        courseCode: courseCode,
        classDate: dateStr,
        xmlData: List<Map<String, String>>.unmodifiable(answers),
      );

      final previous = controller.outcome;
      if (previous?.isUncertain == true) {
        final confirmed = await _confirmUncertainResubmit(
          kSdcUncertainMessage,
        );
        if (!mounted) {
          controller.cancelValidation();
          return;
        }
        if (!confirmed) {
          controller.cancelValidation();
          if (mounted) setState(() {});
          return;
        }
      }

      if (!mounted || !controller.startSubmission()) {
        controller.cancelValidation();
        return;
      }
      final outcome = await _runSdcFeedback(snapshot);
      controller.complete(outcome);
      if (!mounted) return;
      _snack(outcome.message);
      if (outcome.isSuccess) {
        setState(() {
          _sdcAnswers.clear();
          _sdcText.clear();
        });
      }
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kSdcUncertainMessage),
        );
      }
    }
  }

  Future<SubmissionOutcome> _runSdcFeedback(
    ({
      String courseCode,
      String classDate,
      List<Map<String, String>> xmlData
    }) snapshot,
  ) async {
    try {
      return await _service.submitSdcFeedbackOutcome(
        courseCode: snapshot.courseCode,
        classDate: snapshot.classDate,
        xmlData: snapshot.xmlData,
      );
    } catch (e) {
      return classifySubmissionError(
        e,
        rejectionFallback: kSdcRejectionMessage,
        uncertainMessage: kSdcUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kSdcPreDispatchMessage,
      );
    }
  }

  // ── Feedback by reference (DSR) ───────────────────────────────────────────

  Future<void> _selectRefNo(String? refNo) async {
    if (_refController.isBusy) return;
    if (refNo == null) return;
    final generation = ++_refGeneration;
    setState(() {
      _refNo = refNo;
      _refDetails = const [];
      _refRating = 0;
      _refHelp = null;
      _refRemarks.clear();
    });
    try {
      final details = await _service.fetchRefFeedbackDetails(refNo);
      if (!mounted || generation != _refGeneration || _refNo != refNo) {
        return;
      }
      setState(() => _refDetails = details);
    } catch (_) {
      // Details are supplementary; the refNo from the list is enough to submit.
    }
  }

  Future<void> _submitRefFeedback() async {
    if (!mounted) return;
    final controller = _refController;
    if (!controller.beginValidation()) return;
    try {
      final refNo = _refNo;
      if (refNo == null || refNo.isEmpty) {
        controller.cancelValidation();
        _snack('Select a reference number first.');
        return;
      }
      final rating = _refRating;
      if (rating < 1 || rating > 5) {
        controller.cancelValidation();
        _snack('Please provide a star rating.');
        return;
      }
      final help = _refHelp;
      if (help == null) {
        controller.cancelValidation();
        _snack('Please select Does it Help You?');
        return;
      }
      final remarks = _refRemarks.text.trim();
      if (remarks.isEmpty) {
        controller.cancelValidation();
        _snack('Please provide FeedBack.');
        return;
      }
      final snapshot = (
        refNo: refNo,
        rating: rating,
        help: help,
        remarks: remarks,
      );

      final previous = controller.outcome;
      if (previous?.isUncertain == true) {
        final confirmed = await _confirmUncertainResubmit(kRefUncertainMessage);
        if (!mounted) {
          controller.cancelValidation();
          return;
        }
        if (!confirmed) {
          controller.cancelValidation();
          if (mounted) setState(() {});
          return;
        }
      }

      if (!mounted || !controller.startSubmission()) {
        controller.cancelValidation();
        return;
      }
      final outcome = await _runRefFeedback(snapshot);
      controller.complete(outcome);
      if (!mounted) return;
      _snack(outcome.message);
      if (outcome.isSuccess) {
        setState(() {
          _refRating = 0;
          _refHelp = null;
          _refRemarks.clear();
        });
        await _load(forceRefresh: true);
      }
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kRefUncertainMessage),
        );
      }
    }
  }

  Future<SubmissionOutcome> _runRefFeedback(
    ({String refNo, int rating, String help, String remarks}) snapshot,
  ) async {
    try {
      return await _service.submitRefFeedbackOutcome(
        refNo: snapshot.refNo,
        rating: snapshot.rating,
        help: snapshot.help,
        remarks: snapshot.remarks,
      );
    } catch (e) {
      return classifySubmissionError(
        e,
        rejectionFallback: kRefRejectionMessage,
        uncertainMessage: kRefUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kRefPreDispatchMessage,
      );
    }
  }

  // ── TD clues ──────────────────────────────────────────────────────────────

  static String _clueIdOf(Map<String, dynamic> row, int index) {
    for (final k in [
      'clueID',
      'clueId',
      'ClueID',
      'ClueId',
      'id',
      'Id',
      'ID',
    ]) {
      final v = row[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '$index';
  }

  Future<void> _submitTdClue(int index, String clueId) async {
    if (!mounted) return;
    final controller = _tdSubmitController(index);
    if (!controller.beginValidation()) return;
    try {
      final answer = _tdControllers[index]?.text.trim() ?? '';
      if (answer.isEmpty) {
        controller.cancelValidation();
        _snack('Enter your answer first.');
        return;
      }
      final snapshot = (clueId: clueId, answer: answer);

      final previous = controller.outcome;
      if (previous?.isUncertain == true) {
        final confirmed = await _confirmUncertainResubmit(kTdUncertainMessage);
        if (!mounted) {
          controller.cancelValidation();
          return;
        }
        if (!confirmed) {
          controller.cancelValidation();
          if (mounted) setState(() {});
          return;
        }
      }

      if (!mounted || !controller.startSubmission()) {
        controller.cancelValidation();
        return;
      }
      final outcome = await _runTdAnswer(snapshot);
      controller.complete(outcome);
      if (!mounted) return;
      setState(() => _tdResults[index] = outcome.message);
      _snack(outcome.message);
      if (outcome.isSuccess) {
        setState(() => _tdControllers[index]?.clear());
        await _load(forceRefresh: true);
      }
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kTdUncertainMessage),
        );
      }
    }
  }

  Future<SubmissionOutcome> _runTdAnswer(
    ({String clueId, String answer}) snapshot,
  ) async {
    try {
      return await _service.submitTdAnswerOutcome(
        clueId: snapshot.clueId,
        answer: snapshot.answer,
      );
    } catch (e) {
      return classifySubmissionError(
        e,
        rejectionFallback: kTdRejectionMessage,
        uncertainMessage: kTdUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kTdPreDispatchMessage,
      );
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  Widget _ratingChips(String qid, {required bool enabled}) {
    final selected = _ratings[qid];
    return Wrap(
      spacing: 8,
      children: [
        for (var v = 1; v <= 5; v++)
          ChoiceChip(
            label: Text('$v'),
            selected: selected == '$v',
            onSelected:
                enabled ? (_) => setState(() => _ratings[qid] = '$v') : null,
          ),
      ],
    );
  }

  Widget _studentFeedbackSection() {
    final fb = _studentFeedback;
    if (fb == null) return const SizedBox.shrink();
    final schedules = _scheduleList;
    final questions = _filteredStudentQuestions;
    final busy = _studentController.isBusy;

    String scheduleLabel(Map<String, dynamic> s) {
      final parts = [
        asString(s['CourseCode']),
        asString(s['FacultyLogin']),
        asString(s['date'], asString(s['ClassDate'])),
      ].where((e) => e.isNotEmpty).toList();
      if (parts.isEmpty) return 'Schedule ${s['Id']}';
      return '${parts.join(' - ')}${asString(s['AttendanceType']).isNotEmpty ? ' [${s['AttendanceType']}]' : ''}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RecordSectionTitle('Student Feedback'),
        RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (schedules.isNotEmpty) ...[
                Text('Class Schedule', style: AppTextStyles.caption),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  initialValue:
                      schedules.any((s) => s['Id']?.toString() == _scheduleId)
                          ? _scheduleId
                          : null,
                  isExpanded: true,
                  decoration: const InputDecoration(isDense: true),
                  items: [
                    for (final s in schedules)
                      DropdownMenuItem(
                        value: s['Id']?.toString(),
                        child: Text(
                          scheduleLabel(s),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (v) => setState(() {
                            _scheduleId = v;
                            _ratings.clear();
                          }),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (_scheduleId != null && questions.isNotEmpty) ...[
                for (var i = 0; i < questions.length; i++) ...[
                  Text(
                    '${i + 1}. ${questions[i]['Question'] ?? ''}',
                    style: AppTextStyles.body.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  _ratingChips(
                    questions[i]['Id']?.toString() ?? '',
                    enabled: !busy,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                TextField(
                  controller: _remarksCtrl,
                  enabled: !busy,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Remarks (optional)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    onPressed: busy ? null : _submitStudentFeedback,
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'Submit Feedback',
                            style: AppTextStyles.buttonLabel.copyWith(
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ] else if (_scheduleId != null)
                Text(
                  'No questions for the selected schedule.',
                  style: AppTextStyles.caption,
                )
              else if (schedules.isEmpty)
                Text(
                  'No feedback schedules available.',
                  style: AppTextStyles.caption,
                ),
            ],
          ),
        ),
        if (fb.questions.isNotEmpty) ...[
          const RecordSectionTitle('All Questions'),
          for (final q in fb.questions)
            RecordCard(child: DynamicFields(data: q)),
        ],
      ],
    );
  }

  Widget _glFeedbackSection() {
    if (_glLectures.isEmpty && _glQuestions.isEmpty) {
      return const SizedBox.shrink();
    }
    final busy = _glController.isBusy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RecordSectionTitle('GL Feedback'),
        RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_glLectures.isNotEmpty) ...[
                Text('Guest Lecture', style: AppTextStyles.caption),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  initialValue: _glLectures.any(
                    (l) => l['id']?.toString() == _glLectureId,
                  )
                      ? _glLectureId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(isDense: true),
                  items: [
                    for (final l in _glLectures)
                      DropdownMenuItem(
                        value: l['id']?.toString(),
                        child: Text(
                          asString(l['glName'], 'Lecture ${l['id']}'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged:
                      busy ? null : (v) => setState(() => _glLectureId = v),
                ),
                if (_glLectureId != null)
                  () {
                    final lec = _glLectures.firstWhere(
                      (l) => l['id']?.toString() == _glLectureId,
                      orElse: () => const {},
                    );
                    final desc = asString(lec['description']);
                    return desc.isEmpty
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(desc, style: AppTextStyles.caption),
                          );
                  }(),
                const SizedBox(height: AppSpacing.md),
              ],
              for (final q in _glQuestions)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${q['qno'] ?? ''}. ${q['question'] ?? ''}',
                        style: AppTextStyles.body.copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 6),
                      if (q['controlType'] == 'TextBox')
                        TextField(
                          controller: _glText.putIfAbsent(
                            q['qno']?.toString() ?? '',
                            () => TextEditingController(),
                          ),
                          enabled: !busy,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            hintText: 'Your answer',
                            isDense: true,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final opt in (q['controlType'] == 'R %'
                                ? _percentOptions
                                : _radioOptions))
                              ChoiceChip(
                                label: Text(opt),
                                selected:
                                    _glAnswers[q['qno']?.toString() ?? ''] ==
                                        opt,
                                onSelected: busy
                                    ? null
                                    : (_) => setState(
                                          () => _glAnswers[
                                              q['qno']?.toString() ?? ''] = opt,
                                        ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              if (_glQuestions.isNotEmpty)
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    onPressed: busy ? null : _submitGlFeedback,
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'Submit GL Feedback',
                            style: AppTextStyles.buttonLabel.copyWith(
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _questionsSection(String title, List<Map<String, dynamic>> rows) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RecordSectionTitle(title),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('No questions.', style: AppTextStyles.caption),
          )
        else
          for (final q in rows) RecordCard(child: DynamicFields(data: q)),
      ],
    );
  }

  Widget _sdcFeedbackSection() {
    if (_sdcCourses.isEmpty && _sdcQuestions.isEmpty) {
      return const SizedBox.shrink();
    }
    final busy = _sdcController.isBusy;
    String courseLabel(Map<String, dynamic> c) {
      final code = _courseCodeOf(c);
      final name = (c['courseName'] ?? c['CourseName'] ?? '').toString();
      if (name.isNotEmpty && name.contains(':')) return name;
      return name.isNotEmpty ? '$code: $name' : code;
    }

    final d = _sdcDate;
    final dateStr =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RecordSectionTitle('SDC / Skill Feedback'),
        RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Course', style: AppTextStyles.caption),
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                initialValue:
                    _sdcCourses.any((c) => _courseCodeOf(c) == _sdcCourseCode)
                        ? _sdcCourseCode
                        : null,
                isExpanded: true,
                decoration: const InputDecoration(isDense: true),
                items: [
                  for (final c in _sdcCourses)
                    DropdownMenuItem(
                      value: _courseCodeOf(c),
                      child: Text(
                        courseLabel(c),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                          _sdcCourseCode = v;
                          _sdcAnswers.clear();
                        }),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: busy ? null : _pickSdcDate,
                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_rounded,
                      size: 16,
                      color: AppColors.brandOrangeGlow,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Class Date : $dateStr',
                      style: AppTextStyles.body.copyWith(fontSize: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              for (final q in _sdcQuestions) ...[
                () {
                  final pid = _sdcPid(q);
                  final desc =
                      (q['description'] ?? q['Description'] ?? '').toString();
                  if (pid == '100000') {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (desc.isNotEmpty)
                          Text(
                            desc,
                            style: AppTextStyles.body.copyWith(fontSize: 14),
                          ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _sdcText,
                          enabled: !busy,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            hintText: 'Your feedback',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                    );
                  }
                  if (pid == '1305') {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (desc.isNotEmpty)
                            Text(
                              desc,
                              style: AppTextStyles.body.copyWith(fontSize: 14),
                            ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final o in _sdcOutcomeOptions)
                                ChoiceChip(
                                  label: Text(o),
                                  selected: _sdcAnswers['1305'] == o,
                                  onSelected: busy
                                      ? null
                                      : (_) => setState(
                                            () => _sdcAnswers['1305'] = o,
                                          ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (desc.isNotEmpty)
                          Text(
                            desc,
                            style: AppTextStyles.body.copyWith(fontSize: 14),
                          ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (var v = 1; v <= 5; v++)
                              ChoiceChip(
                                label: Text('$v'),
                                selected: _sdcAnswers[pid] == '$v',
                                onSelected: busy
                                    ? null
                                    : (_) => setState(
                                          () => _sdcAnswers[pid] = '$v',
                                        ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                }(),
              ],
              if (_sdcQuestions.isNotEmpty)
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    onPressed: busy ? null : _submitSdcFeedback,
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'Submit SDC Feedback',
                            style: AppTextStyles.buttonLabel.copyWith(
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _refFeedbackSection() {
    if (_refList.isEmpty) return const SizedBox.shrink();
    final busy = _refController.isBusy;
    String refLabel(Map<String, dynamic> r) {
      final no = (r['refNo'] ?? r['RefNo'] ?? '').toString();
      final dept = (r['concernDept'] ?? r['ConcernDept'] ?? '').toString();
      return dept.isNotEmpty ? '$no · $dept' : no;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RecordSectionTitle('Feedback by Reference'),
        RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Reference No', style: AppTextStyles.caption),
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                initialValue: _refList.any(
                  (r) => (r['refNo'] ?? r['RefNo'])?.toString() == _refNo,
                )
                    ? _refNo
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(isDense: true),
                items: [
                  for (final r in _refList)
                    DropdownMenuItem(
                      value: (r['refNo'] ?? r['RefNo'] ?? '').toString(),
                      child: Text(refLabel(r), overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: busy ? null : _selectRefNo,
              ),
              if (_refDetails.isNotEmpty) ...[
                const SizedBox(height: 8),
                RecordCard(child: DynamicFields(data: _refDetails.first)),
              ],
              const SizedBox(height: AppSpacing.md),
              Text('Rating', style: AppTextStyles.caption),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                children: [
                  for (var v = 1; v <= 5; v++)
                    ChoiceChip(
                      label: Text('$v★'),
                      selected: _refRating == v,
                      onSelected:
                          busy ? null : (_) => setState(() => _refRating = v),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Does it Help You?', style: AppTextStyles.caption),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                children: [
                  for (final o in const ['Yes', 'No'])
                    ChoiceChip(
                      label: Text(o),
                      selected: _refHelp == o,
                      onSelected:
                          busy ? null : (_) => setState(() => _refHelp = o),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _refRemarks,
                enabled: !busy,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Your feedback',
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: busy ? null : _submitRefFeedback,
                  child: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Submit Reference Feedback',
                          style: AppTextStyles.buttonLabel.copyWith(
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tdCluesSection() {
    if (_tdClues.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RecordSectionTitle('TD Clues'),
        for (var i = 0; i < _tdClues.length; i++)
          Builder(
            builder: (context) {
              final row = _tdClues[i];
              final clueId = _clueIdOf(row, i);
              final clue = (row['clue'] ?? row['Clue'] ?? '').toString();
              final course =
                  (row['courseCode'] ?? row['studentcoursecode'] ?? '')
                      .toString();
              final section =
                  (row['section'] ?? row['studentsection'] ?? '').toString();
              final coins =
                  (row['coins'] ?? row['Totalcoins'] ?? '').toString();
              final controller = _tdSubmitController(i);
              final submitting = controller.isBusy;
              return RecordCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (clue.isNotEmpty)
                      Text(
                        clue,
                        style: AppTextStyles.body.copyWith(fontSize: 14),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (course.isNotEmpty) InfoChip(course),
                        if (section.isNotEmpty) InfoChip('Section $section'),
                        if (coins.isNotEmpty)
                          InfoChip('$coins coins', color: AppColors.success),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tdControllers.putIfAbsent(
                              i,
                              () => TextEditingController(),
                            ),
                            enabled: !submitting,
                            decoration: const InputDecoration(
                              hintText: 'Answer',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: submitting
                              ? null
                              : () => _submitTdClue(i, clueId),
                          child: submitting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Submit'),
                        ),
                      ],
                    ),
                    if (_tdResults[i] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _tdResults[i]!,
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final includeOdl = _odlVisible;
    final odlBusy = _odlController.isBusy;
    final children = <Widget>[
      _studentFeedbackSection(),
      _glFeedbackSection(),
      if (includeOdl) ...[
        const RecordSectionTitle('Feedback Categories'),
        if (_categories.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('No categories.', style: AppTextStyles.caption),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final c in _categories)
                ChoiceChip(
                  label: Text(
                    (c['Description'] ??
                            c['Name'] ??
                            c['Category'] ??
                            c['description'] ??
                            'Category')
                        .toString(),
                  ),
                  selected: _idOf(c) != null && _idOf(c) == _selectedCategoryId,
                  onSelected: odlBusy ? null : (_) => _selectCategory(c),
                ),
            ],
          ),
        if (_questionsLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        if (_selectedCategoryId != null && !_questionsLoading) ...[
          const SizedBox(height: AppSpacing.md),
          if (_categoryQuestions.isEmpty)
            Text(
              'No questions for this category.',
              style: AppTextStyles.caption,
            )
          else
            RecordCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < _categoryQuestions.length; i++) ...[
                    Text(
                      _categoryQuestions[i]['description']?.toString() ??
                          _categoryQuestions[i]['Description']?.toString() ??
                          'Question ${i + 1}',
                      style: AppTextStyles.body.copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (var v = 1; v <= 5; v++)
                          ChoiceChip(
                            label: Text('$v'),
                            selected: _odlAnswers[_odlQid(
                                  _categoryQuestions[i],
                                  i,
                                )] ==
                                '$v',
                            onSelected: odlBusy
                                ? null
                                : (_) => setState(
                                      () => _odlAnswers[_odlQid(
                                        _categoryQuestions[i],
                                        i,
                                      )] = '$v',
                                    ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DynamicFields(
                      data: _categoryQuestions[i],
                      excludeKeys: const {
                        'id',
                        'Id',
                        'ID',
                        'questionId',
                        'QuestionId',
                        'description',
                        'Description',
                      },
                    ),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      onPressed: odlBusy ? null : _submitOdlFeedback,
                      child: odlBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Submit ODL Feedback',
                              style: AppTextStyles.buttonLabel.copyWith(
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
      _refFeedbackSection(),
      _sdcFeedbackSection(),
      _tdCluesSection(),
      _questionsSection('LT Feedback Questions', _ltQuestions),
    ];

    return SubPageScaffold(
      title: 'Feedback',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No feedback data.',
        children: children,
      ),
    );
  }
}
