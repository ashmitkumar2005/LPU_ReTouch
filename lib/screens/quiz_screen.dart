import 'dart:async';

import 'package:flutter/material.dart';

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

class _QuizDetailScreenState extends State<QuizDetailScreen> {
  final AcademicService _service = AcademicService();
  QuizQuestionData? _data;
  bool _loading = true;
  String? _error;

  final Map<String, String> _ratingSel = {};
  final Map<String, String> _questionSel = {};
  bool _submitting = false;
  String? _result;

  /// Per-question countdown (official `TimeAllowedInSeconds`): remaining
  /// seconds keyed by question id; -1 means no timer for that question.
  final Map<String, int> _remaining = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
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
      if (d == null || !mounted) return;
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

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final d = await _service.fetchQuizQuestions(
        quizId: widget.quiz.quizId,
        lectureType: widget.quiz.lectureType,
      );
      if (mounted) {
        setState(() {
          _data = d;
          _ratingSel.clear();
          _questionSel.clear();
          _remaining.clear();
          for (var i = 0; i < d.questions.length; i++) {
            _remaining[_qid(d.questions[i], i)] = _allowedSeconds(d.questions[i]);
          }
          _loading = false;
        });
        if (d.questions.any((q) => _remaining[_qid(q, d.questions.indexOf(q))]! > 0)) {
          _startTimer();
        }
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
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
    final d = _data;
    if (d == null) return;

    final ratings = d.ratings;
    final questions = d.questions;
    if (ratings.isEmpty && questions.isEmpty) return;

    for (var i = 0; i < ratings.length; i++) {
      if (!_ratingSel.containsKey(_qid(ratings[i], i))) {
        _snack('Please answer all rating questions.');
        return;
      }
    }
    for (var i = 0; i < questions.length; i++) {
      if (!_questionSel.containsKey(_qid(questions[i], i))) {
        _snack('Please answer all questions.');
        return;
      }
    }

    setState(() { _submitting = true; _result = null; });
    final q = widget.quiz;
    final courseCode = q.courseCode.isNotEmpty ? q.courseCode : widget.subject.courseCode;
    try {
      if (ratings.isNotEmpty) {
        final ratingAnswers = <Map<String, String>>[
          for (var i = 0; i < ratings.length; i++)
            {
              'questionId': _qid(ratings[i], i),
              'optionId': _ratingSel[_qid(ratings[i], i)] ?? '',
              'timeRemaining': '0',
            }
        ];
        final res = await _service.submitQuizRatings(
          quizId: q.quizId,
          courseCode: courseCode,
          lectureDate: q.lectureDate,
          lectureNumber: q.lectureNumber,
          teacherId: q.facultyLogin,
          answers: ratingAnswers,
        );
        if (res.returnValue.isEmpty && res.returnValue2.isNotEmpty) {
          if (!mounted) return;
          setState(() { _submitting = false; _result = res.returnValue2; });
          _snack(res.returnValue2);
          return;
        }
      }

      if (questions.isNotEmpty) {
        final answers = <Map<String, String>>[
          for (var i = 0; i < questions.length; i++)
            {
              'questionId': _qid(questions[i], i),
              'optionId': _questionSel[_qid(questions[i], i)] ?? '',
              'timeRemaining': () {
                final rem = _remaining[_qid(questions[i], i)];
                return (rem != null && rem > 0) ? '$rem' : '0';
              }(),
            }
        ];
        final res = await _service.submitQuizAnswers(
          quizId: q.quizId,
          answers: answers,
        );
        final msg = res.returnValue.isNotEmpty ? res.returnValue : res.returnValue2;
        if (!mounted) return;
        setState(() {
          _submitting = false;
          _result = msg.isNotEmpty ? msg : 'Submitted';
        });
        _snack(msg.isNotEmpty ? msg : 'Submitted');
        return;
      }

      if (!mounted) return;
      setState(() { _submitting = false; _result = 'Submitted'; });
      _snack('Submitted');
    } catch (e) {
      if (!mounted) return;
      setState(() { _submitting = false; _result = 'Submit failed: $e'; });
      _snack('Submit failed: $e');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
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
                    onTap: oid.isEmpty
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
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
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
