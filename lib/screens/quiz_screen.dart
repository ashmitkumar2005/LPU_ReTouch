import 'dart:async';

import 'package:flutter/material.dart';

import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/academic_models.dart';
import '../services/academic_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/message_body.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/sub_page_scaffold.dart';

const _quizPad = EdgeInsets.fromLTRB(
  AppSpacing.lg,
  AppSpacing.sm,
  AppSpacing.lg,
  AppSpacing.dockBuffer + AppSpacing.xl,
);

Widget _quizSkeleton() => ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: List.generate(
        5,
        (_) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: ShimmerLoading(width: double.infinity, height: 84, borderRadius: AppRadius.lg),
        ),
      ),
    );

Widget _quizEmpty(String text, Future<void> Function() onRefresh) => RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Center(
            child: Text(text, style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
          ),
        ],
      ),
    );

// ─── Subject list ─────────────────────────────────────────────────────────────

/// Quick Quiz subjects — `GET /GetQuizCount/{token}/{deviceId}/{userId}`.
class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final AcademicService _service = AcademicService();
  List<QuizSubject>? _subjects;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final list = await _service.fetchQuizSubjects(forceRefresh: forceRefresh);
      if (mounted) setState(() { _subjects = list; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget body;
    if (_loading) {
      body = _quizSkeleton();
    } else if (_error != null) {
      body = Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(_error!),
          onRetry: _load,
        ),
      );
    } else {
      final list = _subjects ?? const <QuizSubject>[];
      body = RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: list.isEmpty
            ? _quizEmpty('No quizzes available.', () => _load(forceRefresh: true))
            : ListView.builder(
                padding: _quizPad,
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final s = list[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => QuizListScreen(subject: s)),
                      ),
                      child: NeumorphicSurface(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.courseCode,
                                    style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  if (s.courseName.isNotEmpty)
                                    Text(s.courseName, style: AppTextStyles.caption),
                                  DynamicFields(
                                    data: s.raw,
                                    excludeKeys: const {'CourseCode', 'courseCode', 'CourseName', 'courseName'},
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      );
    }
    return SubPageScaffold(title: 'Quick Quiz', child: body);
  }
}

// ─── Pending / completed quiz list ────────────────────────────────────────────

class QuizListScreen extends StatefulWidget {
  final QuizSubject subject;
  const QuizListScreen({super.key, required this.subject});

  @override
  State<QuizListScreen> createState() => _QuizListScreenState();
}

class _QuizListScreenState extends State<QuizListScreen> {
  final AcademicService _service = AcademicService();
  List<QuizItem>? _pending;
  List<QuizItem>? _completed;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait<dynamic>([
        _service.fetchPendingQuizzes(widget.subject.courseCode, forceRefresh: forceRefresh),
        _service.fetchCompletedQuizzes(widget.subject.courseCode, forceRefresh: forceRefresh),
      ]);
      if (mounted) {
        setState(() {
          _pending = results[0] as List<QuizItem>;
          _completed = results[1] as List<QuizItem>;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Widget _quizCard(BuildContext context, QuizItem q, {required bool completed}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => QuizDetailScreen(quiz: q, subject: widget.subject)),
        ),
        child: NeumorphicSurface(
          padding: const EdgeInsets.all(AppSpacing.md),
          lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (q.lectureDate.isNotEmpty) InfoChip(q.lectureDate, color: AppColors.primaryBlue),
                  if (q.lectureFromTime.isNotEmpty) InfoChip(q.lectureFromTime),
                  if (q.lectureType.isNotEmpty) InfoChip(q.lectureType),
                  if (completed && q.noOfQuestions.isNotEmpty)
                    InfoChip('${q.rightAnswers}/${q.noOfQuestions}', color: AppColors.success),
                  if (!completed && q.noOfQuestions.isNotEmpty)
                    InfoChip('${q.noOfQuestions} Qs', color: AppColors.warning),
                ],
              ),
              if (q.lectureNumber.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Lecture ${q.lectureNumber}', style: AppTextStyles.caption),
                ),
              DynamicFields(
                data: q.raw,
                excludeKeys: const {
                  'QuizId', 'CourseCode', 'LectureType', 'LectureDate', 'LectureFromTime',
                  'NoOfQuestions', 'RightAnswers', 'LectureNumber', 'FacultyLogin',
                  'AlongWithFeedback',
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: SubPageScaffold(
        title: 'Quick Quiz',
        subtitle: widget.subject.courseName.isNotEmpty
            ? '${widget.subject.courseCode} · ${widget.subject.courseName}'
            : widget.subject.courseCode,
        child: _loading
            ? _quizSkeleton()
            : _error != null
                ? Center(
                    child: ErrorRetryWidget(
                      message: ErrorRetryWidget.friendlyMessage(_error!),
                      onRetry: _load,
                    ),
                  )
                : Column(
                    children: [
                      const TabBar(
                        tabs: [
                          Tab(text: 'Pending'),
                          Tab(text: 'Completed'),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _buildList(context, _pending ?? const [], completed: false),
                            _buildList(context, _completed ?? const [], completed: true),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildList(BuildContext context, List<QuizItem> items, {required bool completed}) {
    if (items.isEmpty) {
      return _quizEmpty(completed ? 'No completed quizzes.' : 'No pending quizzes.',
          () => _load(forceRefresh: true));
    }
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView.builder(
        padding: _quizPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        itemCount: items.length,
        itemBuilder: (context, i) => _quizCard(context, items[i], completed: completed),
      ),
    );
  }
}

// ─── Quiz questions detail ────────────────────────────────────────────────────

/// `GET /GetQuickQuizQuestions/{token}/{deviceId}/{userId}/{quizId}/{lectureType}`
/// returns `{Ratings: [...], Questions: [...]}`; both rows render
/// `QuestionText` and `options[{Id, OptionText}]` (`5157.…js`).
///
/// Submission follows the official flow:
///  - ratings  → POST /SaveQuickQuizResponse (XMLData)
///  - questions → POST /InsertQuickQuizResponse (XMLData)
class QuizDetailScreen extends StatefulWidget {
  final QuizItem quiz;
  final QuizSubject subject;
  const QuizDetailScreen({super.key, required this.quiz, required this.subject});

  @override
  State<QuizDetailScreen> createState() => _QuizDetailScreenState();
}

enum _QuizSubmissionStage { idle, ratingsConfirmed, completed }

enum _QuizRecoveryDecision { checkStatus, submitAnyway }

enum _PartialNoticeAction { checkStatus }

class _QuizDetailScreenState extends State<QuizDetailScreen> {
  final AcademicService _service = AcademicService();
  QuizQuestionData? _data;
  bool _loading = true;
  String? _error;

  final Map<String, String> _ratingSel = {};
  final Map<String, String> _questionSel = {};
  SubmissionController _submission = SubmissionController();
  _QuizSubmissionStage _stage = _QuizSubmissionStage.idle;
  String? _result;

  /// Per-question countdown (official `TimeAllowedInSeconds`): remaining
  /// seconds keyed by question id; -1 means no timer for that question.
  final Map<String, int> _remaining = {};
  Timer? _timer;

  bool _statusChecking = false;
  String _quizIdentity = '';
  int _attemptGeneration = 0;

  static const String _quizSuccessMessage = 'Quiz submitted successfully.';
  static const String _feedbackSuccessMessage =
      'Quiz feedback submitted successfully.';
  static const String _ratingUncertainMessage =
      "We couldn't confirm your feedback submission. Please check the quiz status before submitting again.";
  static const String _ratingRejectionMessage =
      'The server rejected your feedback submission. Please check your selections and try again.';
  static const String _ratingAuthMessage =
      'Your session expired. Please sign in again before resubmitting.';
  static const String _ratingPreDispatchMessage =
      'Could not submit your feedback. Please check your connection and try again.';
  static const String _quizUncertainMessage =
      "We couldn't confirm your quiz submission. Please check the quiz status before submitting again.";
  static const String _quizRejectionMessage =
      'The server rejected your quiz submission. Please check your answers and try again.';
  static const String _quizAuthMessage =
      'Your session expired. Please sign in again before resubmitting.';
  static const String _quizPreDispatchMessage =
      'Could not submit your quiz answers. Please check your connection and try again.';
  static const String _partialUncertainMessage =
      "Your feedback was saved, but we couldn't confirm your quiz answers. Your selections are preserved. Automatic resubmission is disabled for this attempt to avoid duplicate submissions; check the quiz status before trying again.";
  static const String _partialRejectedMessage =
      'Your feedback was saved, but the server rejected your quiz answers. Your selections are preserved. Automatic resubmission is disabled for this attempt to avoid duplicate feedback; check the quiz status before trying again.';
  static const String _partialPreDispatchMessage =
      'Your feedback was saved, but your quiz answers could not be sent. Your selections are preserved. Automatic resubmission is disabled for this attempt to avoid duplicate feedback; check the quiz status before trying again.';
  static const String _partialLimitationMessage =
      'Your feedback was saved, but your quiz answers were not confirmed as submitted. Your selections are preserved. Automatic resubmission is disabled for this attempt to avoid duplicate submissions; check the quiz status before trying again.';

  static String _identityOf(QuizDetailScreen widget) => [
        widget.quiz.quizId,
        widget.quiz.lectureType,
        widget.quiz.lectureDate,
        widget.quiz.lectureFromTime,
        widget.quiz.lectureNumber,
        widget.quiz.courseCode,
        widget.subject.courseCode,
      ].join('|');

  @override
  void initState() {
    super.initState();
    _quizIdentity = _identityOf(widget);
    _load();
  }

  @override
  void didUpdateWidget(covariant QuizDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newIdentity = _identityOf(widget);
    if (newIdentity == _quizIdentity) return;
    _quizIdentity = newIdentity;
    _attemptGeneration++;
    _timer?.cancel();
    _timer = null;
    final previousController = _submission;
    _submission = SubmissionController();
    previousController.dispose();
    _statusChecking = false;
    _data = null;
    _error = null;
    _result = null;
    _stage = _QuizSubmissionStage.idle;
    _ratingSel.clear();
    _questionSel.clear();
    _remaining.clear();
    _loading = true;
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _submission.dispose();
    super.dispose();
  }

  static int _allowedSeconds(Map<String, dynamic> q) {
    for (final k in ['TimeAllowedInSeconds', 'timeAllowedInSeconds', 'TimeAllowed', 'timeAllowed']) {
      final v = q[k];
      if (v == null) continue;
      final n = int.tryParse(v.toString().trim());
      if (n != null && n > 0) return n;
    }
    return -1;
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final d = _data;
      if (d == null || !mounted || _stage != _QuizSubmissionStage.idle) return;
      // Decrement the first unanswered question that still has time.
      for (var i = 0; i < d.questions.length; i++) {
        final qid = _qid(d.questions[i], i);
        final rem = _remaining[qid];
        if (rem == null || rem <= 0) continue;
        if (_questionSel.containsKey(qid)) continue;
        setState(() => _remaining[qid] = rem - 1);
        return;
      }
    });
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_submission.isBusy || _statusChecking) return;
    final generation = _attemptGeneration;
    final identity = _quizIdentity;
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final d = await _service.fetchQuizQuestions(
        quizId: widget.quiz.quizId,
        lectureType: widget.quiz.lectureType,
      );
      if (!mounted || generation != _attemptGeneration || identity != _quizIdentity) {
        return;
      }
      var hasTimedQuestion = false;
      setState(() {
        _data = d;
        if (_stage == _QuizSubmissionStage.idle) {
          _ratingSel.clear();
          _questionSel.clear();
          _remaining.clear();
        }
        for (var i = 0; i < d.questions.length; i++) {
          final qid = _qid(d.questions[i], i);
          _remaining.putIfAbsent(qid, () => _allowedSeconds(d.questions[i]));
          if ((_remaining[qid] ?? -1) > 0) hasTimedQuestion = true;
        }
        _loading = false;
      });
      if (hasTimedQuestion && _stage == _QuizSubmissionStage.idle) {
        _startTimer();
      }
    } catch (e) {
      if (!mounted || generation != _attemptGeneration || identity != _quizIdentity) {
        return;
      }
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static String _qid(Map<String, dynamic> q, int index) {
    for (final k in ['QuestionId', 'questionId', 'Id', 'id']) {
      final v = q[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '$index';
  }

  static List<Map<String, dynamic>> _optionsOf(Map<String, dynamic> q) {
    final raw = q['options'] ?? q['Options'] ?? q['option'] ?? const [];
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }

  static String _optionId(Map<String, dynamic> o) {
    for (final k in ['Id', 'id', 'OptionId', 'optionId', 'Value']) {
      final v = o[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  static String _optionText(Map<String, dynamic> o) {
    for (final k in ['OptionText', 'optionText', 'Text', 'text', 'Name']) {
      final v = o[k]?.toString();
      if (v != null && v.trim().isNotEmpty) return v;
    }
    return '';
  }

  Future<void> _submit() async {
    if (!mounted || _stage == _QuizSubmissionStage.completed) return;
    final generation = _attemptGeneration;
    final identity = _quizIdentity;
    final controller = _submission;
    final previousOutcome = controller.outcome;
    // Handler-level guard acquired synchronously before validation/dialogs/await.
    if (!controller.beginValidation()) return;
    setState(() {});

    if (_stage == _QuizSubmissionStage.ratingsConfirmed) {
      final action = await _showPartialNotice();
      controller.cancelValidation();
      if (!mounted || generation != _attemptGeneration || identity != _quizIdentity) {
        return;
      }
      setState(() {});
      if (action == _PartialNoticeAction.checkStatus) {
        await _checkQuizStatus();
      }
      return;
    }

    final d = _data;
    final ratings = d?.ratings ?? const <Map<String, dynamic>>[];
    final questions = d?.questions ?? const <Map<String, dynamic>>[];
    if (d == null || (ratings.isEmpty && questions.isEmpty)) {
      controller.cancelValidation();
      if (mounted) setState(() {});
      return;
    }

    String? validationError;
    for (var i = 0; i < ratings.length; i++) {
      if (!_ratingSel.containsKey(_qid(ratings[i], i))) {
        validationError = 'Please answer all rating questions.';
        break;
      }
    }
    if (validationError == null) {
      for (var i = 0; i < questions.length; i++) {
        if (!_questionSel.containsKey(_qid(questions[i], i))) {
          validationError = 'Please answer all questions.';
          break;
        }
      }
    }
    if (validationError != null) {
      controller.cancelValidation();
      if (mounted) setState(() {});
      _snack(validationError);
      return;
    }

    // Immutable snapshot of quiz identity and selections before any await so
    // rebuilds or conflicting edits cannot alter the submitted payload.
    final quiz = widget.quiz;
    final quizId = quiz.quizId;
    final courseCode = quiz.courseCode.isNotEmpty ? quiz.courseCode : widget.subject.courseCode;
    final lectureDate = quiz.lectureDate;
    final lectureNumber = quiz.lectureNumber;
    final teacherId = quiz.facultyLogin;
    final hasRatings = ratings.isNotEmpty;
    final hasQuestions = questions.isNotEmpty;
    final ratingAnswers = List<Map<String, String>>.unmodifiable(
      <Map<String, String>>[
        for (var i = 0; i < ratings.length; i++)
          Map<String, String>.unmodifiable({
            'questionId': _qid(ratings[i], i),
            'optionId': _ratingSel[_qid(ratings[i], i)] ?? '',
            'timeRemaining': '0',
          }),
      ],
    );
    final questionAnswers = List<Map<String, String>>.unmodifiable(
      <Map<String, String>>[
        for (var i = 0; i < questions.length; i++)
          Map<String, String>.unmodifiable({
            'questionId': _qid(questions[i], i),
            'optionId': _questionSel[_qid(questions[i], i)] ?? '',
            'timeRemaining': () {
              final rem = _remaining[_qid(questions[i], i)];
              return (rem != null && rem > 0) ? '$rem' : '0';
            }(),
          }),
      ],
    );

    if (previousOutcome?.isUncertain == true &&
        _stage == _QuizSubmissionStage.idle) {
      final decision = await _confirmUncertainResubmit();
      if (!mounted || generation != _attemptGeneration || identity != _quizIdentity) {
        controller.cancelValidation();
        return;
      }
      if (decision == _QuizRecoveryDecision.checkStatus) {
        controller.cancelValidation();
        setState(() {});
        await _checkQuizStatus();
        return;
      }
      if (decision != _QuizRecoveryDecision.submitAnyway) {
        controller.cancelValidation();
        setState(() {});
        return;
      }
    }

    if (!mounted || !controller.startSubmission()) {
      controller.cancelValidation();
      if (mounted) setState(() {});
      return;
    }
    setState(() {});

    try {
      if (hasRatings) {
        late SubmissionOutcome ratingOutcome;
        try {
          final res = await _service.submitQuizRatings(
            quizId: quizId,
            courseCode: courseCode,
            lectureDate: lectureDate,
            lectureNumber: lectureNumber,
            teacherId: teacherId,
            answers: ratingAnswers,
          );
          ratingOutcome = classifyQuizSubmissionResponse(
            returnValue: res.returnValue,
            returnValue2: res.returnValue2,
            successMessage: _feedbackSuccessMessage,
            rejectionFallback: _ratingRejectionMessage,
            uncertainMessage: _ratingUncertainMessage,
          );
        } catch (e) {
          ratingOutcome = classifySubmissionError(
            e,
            rejectionFallback: _ratingRejectionMessage,
            uncertainMessage: _ratingUncertainMessage,
            unauthorizedMessage: _ratingAuthMessage,
            preDispatchMessage: _ratingPreDispatchMessage,
          );
        }
        if (!mounted || generation != _attemptGeneration || identity != _quizIdentity) {
          return;
        }
        if (!ratingOutcome.isSuccess) {
          controller.complete(ratingOutcome);
          _applyOutcome(ratingOutcome, generation);
          return;
        }
        _stage = _QuizSubmissionStage.ratingsConfirmed;
        if (!hasQuestions) {
          _stage = _QuizSubmissionStage.completed;
          const success =
              SubmissionOutcome.confirmedSuccess(_feedbackSuccessMessage);
          controller.complete(success);
          _applyOutcome(success, generation);
          return;
        }
        // Confirmed rating success: only now may the answers stage be sent.
        setState(() {});
      }

      if (hasQuestions) {
        late SubmissionOutcome answerOutcome;
        try {
          final res = await _service.submitQuizAnswers(
            quizId: quizId,
            answers: questionAnswers,
          );
          answerOutcome = classifyQuizSubmissionResponse(
            returnValue: res.returnValue,
            returnValue2: res.returnValue2,
            successMessage: _quizSuccessMessage,
            rejectionFallback: _quizRejectionMessage,
            uncertainMessage: _quizUncertainMessage,
          );
        } catch (e) {
          answerOutcome = classifySubmissionError(
            e,
            rejectionFallback: _quizRejectionMessage,
            uncertainMessage: _quizUncertainMessage,
            unauthorizedMessage: _quizAuthMessage,
            preDispatchMessage: _quizPreDispatchMessage,
          );
        }
        if (!mounted || generation != _attemptGeneration || identity != _quizIdentity) {
          return;
        }
        if (!answerOutcome.isSuccess) {
          final SubmissionOutcome finalOutcome;
          if (hasRatings && _stage == _QuizSubmissionStage.ratingsConfirmed) {
            if (answerOutcome.isRejection) {
              finalOutcome = const SubmissionOutcome.confirmedRejection(
                  _partialRejectedMessage);
            } else if (answerOutcome.isPreDispatchFailure) {
              finalOutcome = const SubmissionOutcome.preDispatchFailure(
                  _partialPreDispatchMessage);
            } else {
              finalOutcome =
                  const SubmissionOutcome.uncertain(_partialUncertainMessage);
            }
          } else {
            finalOutcome = answerOutcome;
          }
          controller.complete(finalOutcome);
          _applyOutcome(finalOutcome, generation);
          return;
        }
        _stage = _QuizSubmissionStage.completed;
        const success =
            SubmissionOutcome.confirmedSuccess(_quizSuccessMessage);
        controller.complete(success);
        _applyOutcome(success, generation);
        return;
      }

      const fallback = SubmissionOutcome.uncertain(_quizUncertainMessage);
      controller.complete(fallback);
      _applyOutcome(fallback, generation);
    } finally {
      if (controller.isBusy) {
        final fallback = _stage == _QuizSubmissionStage.ratingsConfirmed
            ? const SubmissionOutcome.uncertain(_partialUncertainMessage)
            : const SubmissionOutcome.uncertain(_quizUncertainMessage);
        controller.complete(fallback);
        _applyOutcome(fallback, generation);
      }
    }
  }

  void _applyOutcome(SubmissionOutcome outcome, int generation) {
    if (!mounted || generation != _attemptGeneration) return;
    if (_stage != _QuizSubmissionStage.idle) {
      _timer?.cancel();
      _timer = null;
    }
    setState(() => _result = outcome.message);
    _snack(outcome.message);
  }

  Future<_QuizRecoveryDecision?> _confirmUncertainResubmit() {
    return showDialog<_QuizRecoveryDecision>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Previous submission unconfirmed'),
        content: const Text(
          'Your previous quiz submission could not be confirmed. Submitting '
          'again may create a duplicate submission. Check the quiz status '
          'first, or submit again deliberately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx)
                .pop(_QuizRecoveryDecision.checkStatus),
            child: const Text('Check quiz status'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(ctx).pop(_QuizRecoveryDecision.submitAnyway),
            child: const Text('Submit anyway'),
          ),
        ],
      ),
    );
  }

  Future<_PartialNoticeAction?> _showPartialNotice() {
    return showDialog<_PartialNoticeAction>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Submission partially completed'),
        content: const Text(_partialLimitationMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx)
                .pop(_PartialNoticeAction.checkStatus),
            child: const Text('Check quiz status'),
          ),
        ],
      ),
    );
  }

  Future<void> _checkQuizStatus() async {
    if (_statusChecking || !mounted) return;
    final generation = _attemptGeneration;
    final identity = _quizIdentity;
    setState(() => _statusChecking = true);
    try {
      final subjectCode = widget.subject.courseCode;
      // Read-only verification using the existing quiz list endpoints.
      final results = await Future.wait<List<QuizItem>>([
        _service.fetchPendingQuizzes(subjectCode, forceRefresh: true),
        _service.fetchCompletedQuizzes(subjectCode, forceRefresh: true),
      ]);
      if (!mounted || generation != _attemptGeneration || identity != _quizIdentity) {
        return;
      }
      final target = widget.quiz;
      bool matches(QuizItem item) =>
          item.quizId.isNotEmpty &&
          item.quizId == target.quizId &&
          (target.lectureType.isEmpty || item.lectureType == target.lectureType);
      final completed = results[1].any(matches);
      final pending = results[0].any(matches);
      if (completed) {
        _timer?.cancel();
        _timer = null;
        _stage = _QuizSubmissionStage.completed;
        const message = 'This quiz is marked as completed.';
        _submission.complete(
          const SubmissionOutcome.confirmedSuccess(message),
        );
        setState(() {
          _statusChecking = false;
          _result = message;
        });
        _snack(message);
      } else {
        final message = pending
            ? 'This quiz still appears in your pending quizzes. Submission is not confirmed.'
            : 'Quiz status could not be confirmed from the quiz list.';
        setState(() {
          _statusChecking = false;
          _result = message;
        });
        _snack(message);
      }
    } catch (_) {
      if (!mounted || generation != _attemptGeneration || identity != _quizIdentity) {
        return;
      }
      setState(() => _statusChecking = false);
      _snack('Could not check quiz status. Please try again.');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // Replace any stale outcome message so repeated taps or a newer outcome
    // never stack duplicate SnackBars.
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Widget _questionCard(
    BuildContext context,
    Map<String, dynamic> q,
    int index, {
    required Map<String, String> selection,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final qid = _qid(q, index);
    final text = (q['QuestionText'] ?? q['questionText'] ?? q['Question'] ?? '').toString();
    final options = _optionsOf(q);
    final selected = selection[qid];
    final rem = identical(selection, _questionSel) ? _remaining[qid] : null;
    final locked = _submission.isBusy ||
        _statusChecking ||
        _stage != _QuizSubmissionStage.idle;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: NeumorphicSurface(
        padding: const EdgeInsets.all(AppSpacing.md),
        lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${index + 1}. ',
                    style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                Expanded(
                  child: text.isNotEmpty
                      ? MessageBody(html: text, baseStyle: AppTextStyles.body.copyWith(fontSize: 14))
                      : Text('(no question text)', style: AppTextStyles.caption),
                ),
                if (rem != null && rem >= 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: InfoChip(
                      '${(rem ~/ 60).toString().padLeft(2, '0')}:${(rem % 60).toString().padLeft(2, '0')}',
                      color: rem <= 10 ? AppColors.error : AppColors.primaryBlue,
                    ),
                  ),
              ],
            ),
            if (options.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final o in options)
                Builder(builder: (context) {
                  final oid = _optionId(o);
                  final isSel = selected != null && selected == oid;
                  return InkWell(
                    onTap: oid.isEmpty || locked
                        ? null
                        : () => setState(() => selection[qid] = oid),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            isSel ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                            size: 18,
                            color: isSel ? AppColors.primaryBlue : AppColors.textTertiary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _optionText(o),
                              style: AppTextStyles.caption.copyWith(
                                color: dark ? Colors.white : AppColors.textPrimary,
                                fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
            DynamicFields(
              data: q,
              excludeKeys: const {
                'QuestionText', 'questionText', 'Question', 'options', 'Options', 'option',
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quiz;
    Widget body;

    if (_loading) {
      body = _quizSkeleton();
    } else if (_error != null) {
      body = Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(_error!),
          onRetry: _load,
        ),
      );
    } else {
      final data = _data;
      final questions = data?.questions ?? const <Map<String, dynamic>>[];
      final ratings = data?.ratings ?? const <Map<String, dynamic>>[];
      final hasAnything = ratings.isNotEmpty || questions.isNotEmpty;
      final pending = _submission.isBusy;
      final submitBlocked = _stage == _QuizSubmissionStage.completed ||
          _statusChecking;
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: _quizPad,
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
            if (q.lectureDate.isNotEmpty || q.lectureFromTime.isNotEmpty || q.lectureType.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (q.lectureDate.isNotEmpty) InfoChip(q.lectureDate, color: AppColors.primaryBlue),
                    if (q.lectureFromTime.isNotEmpty) InfoChip(q.lectureFromTime),
                    if (q.lectureType.isNotEmpty) InfoChip(q.lectureType),
                    if (q.lectureNumber.isNotEmpty) InfoChip('Lecture ${q.lectureNumber}'),
                  ],
                ),
              ),
            if (ratings.isNotEmpty) ...[
              Text('Feedback / Ratings', style: AppTextStyles.title3.copyWith(fontSize: 16)),
              const SizedBox(height: 8),
              for (var i = 0; i < ratings.length; i++)
                _questionCard(context, ratings[i], i, selection: _ratingSel),
              const SizedBox(height: 8),
            ],
            Text('Questions (${questions.length})', style: AppTextStyles.title3.copyWith(fontSize: 16)),
            const SizedBox(height: 8),
            if (!hasAnything)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text('No questions available.',
                      style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
                ),
              )
            else
              for (var i = 0; i < questions.length; i++)
                _questionCard(context, questions[i], i, selection: _questionSel),
            if (hasAnything) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: pending || submitBlocked ? null : _submit,
                  child: pending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text('Submit',
                          style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
                ),
              ),
              if (_result != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_result!,
                      style: AppTextStyles.caption.copyWith(color: AppColors.textPrimary)),
                ),
            ],
          ],
        ),
      );
    }

    return SubPageScaffold(
      title: 'Quiz Questions',
      subtitle: widget.subject.courseCode,
      child: body,
    );
  }
}
