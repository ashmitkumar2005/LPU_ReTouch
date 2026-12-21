import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/submission/engagement/engagement_submission.dart';
import '../core/submission/engagement/timed_assessment.dart';
import '../core/submission/submission_controller.dart';
import '../core/submission/submission_outcome.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/model_utils.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// BackToBasics — mobileapi `/api/BackToBasics/*` (Bearer NToken):
///  - Topics  → GetAllTopicsListByLoginUser / GetArchievedTopicsListByLoginUser
///              (+ MarkTopicAsRead?TopicId=, GetBackToBasicsTopicQuestions?TopicID=,
///               GetBackToBasicsGetTopicQuestionAttemptSummary?TopicID=,
///               BackToBasicsSubmitTopicQuestionAttempt)
///  - Tests   → GetBackToBasicsGetTestDtails, GetBackToBasicsValidateTestKey?TestKey=,
///              GetBackToBasicsGetTestQuestions?TestID=,
///              BackToBasicsSubmitTestResponse
class BackToBasicsScreen extends StatefulWidget {
  /// Optional wall-clock injection for deterministic timed-test verification.
  /// Production uses `DateTime.now`.
  final DateTime Function()? now;

  const BackToBasicsScreen({super.key, this.now});

  @override
  State<BackToBasicsScreen> createState() => _BackToBasicsScreenState();
}

class _BackToBasicsScreenState extends State<BackToBasicsScreen> {
  final EngagementService _service = EngagementService();
  final SubmissionController _startController = SubmissionController();

  bool _loading = true;
  String? _error;
  bool _archived = false;
  bool _sheetOpen = false;
  List<Map<String, dynamic>> _topics = const [];
  List<Map<String, dynamic>> _tests = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _startController.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted)
      setState(() {
        _loading = true;
        _error = null;
      });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (_) {
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(
          () => _service.fetchBasicsTopics(
            archived: _archived,
            forceRefresh: forceRefresh,
          ),
        ),
        safe(() => _service.fetchBasicsTests(forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      setState(() {
        _topics = (r[0] as List<Map<String, dynamic>>?) ?? const [];
        _tests = (r[1] as List<Map<String, dynamic>>?) ?? const [];
        _loading = false;
        if (r.every((x) => x == null))
          _error = 'Could not load BackToBasics data.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load BackToBasics data.';
        _loading = false;
      });
    }
  }

  Future<void> _toggleArchived(bool archived) async {
    setState(() => _archived = archived);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: SubPageScaffold(
        title: 'BackToBasics',
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Topics'),
                Tab(text: 'Tests'),
              ],
            ),
            Expanded(
              child: _loading || _error != null
                  ? RecordListView(
                      loading: _loading,
                      error: _error,
                      onRetry: _load,
                      onRefresh: () => _load(forceRefresh: true),
                      emptyText: 'No data',
                      children: const [],
                    )
                  : TabBarView(children: [_buildTopicsTab(), _buildTestsTab()]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopicsTab() {
    final children = <Widget>[
      Row(
        children: [
          ChoiceChip(
            label: const Text('Active'),
            selected: !_archived,
            onSelected: (_) {
              if (_archived) _toggleArchived(false);
            },
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('Archived'),
            selected: _archived,
            onSelected: (_) {
              if (!_archived) _toggleArchived(true);
            },
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      for (final t in _topics)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openTopic(t),
          child: RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        asString(t['topicDescription'], 'Topic'),
                        style: AppTextStyles.subhead.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (asBool(t['isAttempt']))
                      const InfoChip('Attempted', color: AppColors.success),
                    if (asBool(t['topicRead']))
                      const InfoChip('Read', color: AppColors.primaryBlue),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (asString(t['topicDate']).isNotEmpty)
                      InfoChip(friendlyDate(asString(t['topicDate']))),
                    if (asString(t['tip']).isNotEmpty)
                      InfoChip('Tip: ${t['tip']}'),
                  ],
                ),
                if (asString(t['link']).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      asString(t['link']),
                      style: AppTextStyles.caption.copyWith(fontSize: 10),
                    ),
                  ),
                DynamicFields(
                  data: t,
                  excludeKeys: const {
                    'topicID',
                    'topicDescription',
                    'topicDate',
                    'link',
                    'tip',
                    'isAttempt',
                    'topicRead',
                    'isRead',
                    'attempt',
                    'returnMessage',
                    'returnMessageA',
                  },
                ),
              ],
            ),
          ),
        ),
    ];
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: _archived ? 'No archived topics.' : 'No topics available.',
      children: children,
    );
  }

  Future<void> _openTopic(Map<String, dynamic> topic) async {
    if (_sheetOpen || !mounted) return;
    final topicId = asString(
      topic['topicID'],
      asString(topic['topicId'], asString(topic['TopicID'])),
    );
    if (topicId.isEmpty) {
      _snack('No topic id on this record.');
      return;
    }
    _sheetOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _TopicSheet(topic: topic, topicId: topicId),
      );
    } finally {
      _sheetOpen = false;
    }
    if (mounted) await _load(forceRefresh: true);
  }

  Widget _buildTestsTab() {
    final children = <Widget>[
      for (final t in _tests)
        RecordCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                asString(t['testName'], 'Test'),
                style: AppTextStyles.subhead.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (asString(t['testTime']).isNotEmpty)
                    InfoChip(
                      '${t['testTime']} minutes',
                      color: AppColors.primaryBlue,
                    ),
                  if (asString(t['numberOfQuestions']).isNotEmpty)
                    InfoChip('${t['numberOfQuestions']} questions'),
                  if (asString(t['startDateTime']).isNotEmpty)
                    InfoChip('Start ${t['startDateTime']}'),
                  if (asString(t['endDateTime']).isNotEmpty)
                    InfoChip('End ${t['endDateTime']}'),
                ],
              ),
              if (asString(t['attemptMessage']).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    asString(t['attemptMessage']),
                    style: AppTextStyles.caption,
                  ),
                ),
              DynamicFields(
                data: t,
                excludeKeys: const {
                  'testId',
                  'testName',
                  'testTime',
                  'numberOfQuestions',
                  'startDateTime',
                  'endDateTime',
                  'canStart',
                  'attemptMessage',
                },
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed:
                      _startController.isBusy ? null : () => _startTest(t),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Start Test'),
                ),
              ),
            ],
          ),
        ),
    ];
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No tests available.',
      children: children,
    );
  }

  Future<void> _startTest(Map<String, dynamic> test) async {
    if (!mounted) return;
    final testId = asString(
      test['testId'],
      asString(test['testID'], asString(test['TestID'])),
    );
    if (testId.isEmpty) {
      _snack('No test id on this record.');
      return;
    }
    final controller = _startController;
    // Guard acquired synchronously before the dialog/key-validation awaits so
    // rapid taps or direct re-entry cannot open duplicate dialogs or consume
    // the side-effecting key-validation request twice.
    if (!controller.beginValidation()) return;
    setState(() {});
    final keyCtrl = TextEditingController();
    try {
      final key = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            asString(test['testName'], 'Start Test'),
            style: AppTextStyles.headline.copyWith(fontSize: 17),
          ),
          content: TextField(
            controller: keyCtrl,
            decoration: const InputDecoration(
              hintText: 'Test Key (leave blank if not required)',
              isDense: true,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, keyCtrl.text.trim()),
              child: const Text('Start'),
            ),
          ],
        ),
      );
      if (!mounted || key == null) return;

      if (key.isNotEmpty) {
        SubmissionOutcome keyOutcome;
        try {
          keyOutcome = await _service.validateBasicsTestKeyOutcome(key);
        } catch (e) {
          keyOutcome = classifySubmissionError(
            e,
            rejectionFallback: 'Invalid test key',
            uncertainMessage:
                "We couldn't confirm the test key. Please try again.",
            unauthorizedMessage: kEngagementAuthMessage,
            preDispatchMessage:
                'Could not validate the test key. Please check your connection and try again.',
          );
        }
        if (!mounted) return;
        if (!keyOutcome.isSuccess) {
          _snack(keyOutcome.message);
          return;
        }
      }

      List<Map<String, dynamic>> questions;
      try {
        questions = await _service.fetchBasicsTestQuestions(testId);
      } catch (_) {
        if (mounted) _snack('Could not load test questions. Please try again.');
        return;
      }
      if (!mounted) return;
      if (questions.isEmpty) {
        _snack('No questions in this test.');
        return;
      }
      final minutes = int.tryParse(asString(test['testTime'])) ?? 10;
      controller.cancelValidation();
      if (mounted) setState(() {});
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _TestRunScreen(
            testId: testId,
            testName: asString(test['testName'], 'Test'),
            minutes: minutes,
            questions: questions,
            now: widget.now,
          ),
        ),
      );
      if (mounted) await _load(forceRefresh: true);
    } finally {
      keyCtrl.dispose();
      if (controller.isBusy) {
        controller.cancelValidation();
        if (mounted) setState(() {});
      }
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
}

// ─── Topic questions + summary sheet ─────────────────────────────────────────

class _TopicSheet extends StatefulWidget {
  final Map<String, dynamic> topic;
  final String topicId;
  const _TopicSheet({required this.topic, required this.topicId});

  @override
  State<_TopicSheet> createState() => _TopicSheetState();
}

class _TopicSheetState extends State<_TopicSheet> {
  final EngagementService _service = EngagementService();
  final SubmissionController _attemptController = SubmissionController();
  final SubmissionController _markReadController = SubmissionController();

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _questions = const [];
  Map<String, dynamic> _summary = const {};
  final Map<String, String> _selected = {};
  bool _attemptAccepted = false;
  bool _markedRead = false;
  String? _result;

  @override
  void initState() {
    super.initState();
    _markedRead = asBool(widget.topic['topicRead']);
    _load();
  }

  @override
  void dispose() {
    _attemptController.dispose();
    _markReadController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted)
      setState(() {
        _loading = true;
        _error = null;
      });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (_) {
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchBasicsTopicQuestions(widget.topicId)),
        safe(() => _service.fetchBasicsTopicSummary(widget.topicId)),
      ]);
      if (!mounted) return;
      setState(() {
        _questions = (r[0] as List<Map<String, dynamic>>?) ?? const [];
        _summary = (r[1] as Map<String, dynamic>?) ?? const {};
        _loading = false;
        if (r[0] == null) _error = 'Could not load topic questions.';
      });
    } catch (_) {
      if (mounted)
        setState(() {
          _error = 'Could not load topic questions.';
          _loading = false;
        });
    }
  }

  /// Refreshes the summary only after a confirmed attempt success. A refresh
  /// failure never replays the submission; attempt counts are not proof of
  /// acceptance either.
  Future<void> _refreshSummary() async {
    try {
      final summary = await _service.fetchBasicsTopicSummary(widget.topicId);
      if (!mounted) return;
      setState(() => _summary = summary);
    } catch (_) {
      // Best-effort read-only refresh; confirmed submission remains settled.
    }
  }

  Future<void> _markRead() async {
    if (!mounted) return;
    final controller = _markReadController;
    if (_markedRead || controller.outcome?.isSuccess == true) return;
    if (!controller.beginSubmission()) return;
    setState(() {});
    try {
      final outcome = await _service.markBasicsTopicReadOutcome(widget.topicId);
      controller.complete(outcome);
      if (!mounted) return;
      setState(() {
        _result = outcome.message;
        if (outcome.isSuccess) _markedRead = true;
      });
      _snack(outcome.message);
    } catch (e) {
      final outcome = classifySubmissionError(
        e,
        rejectionFallback: kMarkReadRejectionMessage,
        uncertainMessage: kMarkReadUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage:
            'Could not mark this topic as read. Please check your connection and try again.',
      );
      controller.complete(outcome);
      if (!mounted) return;
      setState(() => _result = outcome.message);
      _snack(outcome.message);
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kMarkReadUncertainMessage),
        );
        if (mounted) setState(() => _result = kMarkReadUncertainMessage);
      }
    }
  }

  static String _qid(Map<String, dynamic> q, int index) {
    for (final k in ['questionId', 'QuestionId', 'id', 'Id']) {
      final v = q[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return '$index';
  }

  static List<Map<String, dynamic>> _optionsOf(Map<String, dynamic> q) {
    final raw = q['optionsList'] ?? q['Options'] ?? q['options'];
    if (raw is Map) {
      final inner = raw['Options'] ?? raw['options'];
      if (inner is List)
        return inner
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
    }
    if (raw is List)
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    return const [];
  }

  Future<void> _submit() async {
    if (!mounted) return;
    final controller = _attemptController;
    if (_attemptAccepted || controller.outcome?.isSuccess == true) return;
    final previousOutcome = controller.outcome;
    if (!controller.beginValidation()) return;
    setState(() {});

    if (_questions.isEmpty) {
      controller.cancelValidation();
      if (mounted) setState(() {});
      return;
    }
    for (var i = 0; i < _questions.length; i++) {
      if (!_selected.containsKey(_qid(_questions[i], i))) {
        controller.cancelValidation();
        if (mounted) setState(() => _result = 'Please answer all questions.');
        return;
      }
    }

    final answers = List<Map<String, dynamic>>.unmodifiable(
      <Map<String, dynamic>>[
        for (var i = 0; i < _questions.length; i++)
          Map<String, dynamic>.unmodifiable({
            'QuestionId': _qid(_questions[i], i),
            'OptionId': _selected[_qid(_questions[i], i)],
          }),
      ],
    );

    if (previousOutcome?.isUncertain == true) {
      final decision = await _confirmUncertainResubmit();
      if (!mounted) {
        controller.cancelValidation();
        return;
      }
      if (decision != true) {
        controller.cancelValidation();
        if (mounted) setState(() {});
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
      final outcome = await _service.submitBasicsTopicAttemptOutcome(
        topicId: widget.topicId,
        answers: answers,
      );
      controller.complete(outcome);
      if (!mounted) return;
      setState(() {
        _result = outcome.message;
        if (outcome.isSuccess) _attemptAccepted = true;
      });
      _snack(outcome.message);
      if (outcome.isSuccess) await _refreshSummary();
    } catch (e) {
      final outcome = classifySubmissionError(
        e,
        rejectionFallback: kBasicsTopicRejectionMessage,
        uncertainMessage: kBasicsTopicUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kBasicsTopicPreDispatchMessage,
      );
      controller.complete(outcome);
      if (!mounted) return;
      setState(() => _result = outcome.message);
      _snack(outcome.message);
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kBasicsTopicUncertainMessage),
        );
        if (mounted) {
          setState(() {
            _result = kBasicsTopicUncertainMessage;
          });
        }
      }
    }
  }

  Future<bool?> _confirmUncertainResubmit() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Previous submission unconfirmed'),
        content: const Text(
          'Your previous topic attempt could not be confirmed. Submitting '
          'again may create a duplicate attempt. Submit again deliberately.',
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
  }

  void _snack(String msg) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = asMap(_summary['summary']) ?? _summary;
    final locked = _attemptController.isBusy || _attemptAccepted;
    final marking = _markReadController.isBusy;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: ErrorRetryWidget(
                        message: ErrorRetryWidget.friendlyMessage(_error!),
                        onRetry: _load,
                      ),
                    )
                  : ListView(
                      children: [
                        Text(
                          asString(widget.topic['topicDescription'], 'Topic'),
                          style: AppTextStyles.headline.copyWith(fontSize: 17),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed:
                                  (_markedRead || _markReadController.isBusy)
                                      ? null
                                      : _markRead,
                              icon: marking
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.done_all_rounded,
                                      size: 16),
                              label: const Text('Mark as Read'),
                            ),
                          ],
                        ),
                        if (summary.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          RecordSectionTitle('Attempt Summary'),
                          RecordCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (summary['totalAttempted'] != null ||
                                    summary['rightAttempt'] != null)
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      if (summary['totalAttempted'] != null)
                                        InfoChip(
                                          'Attempted ${summary['totalAttempted']}',
                                        ),
                                      if (summary['rightAttempt'] != null)
                                        InfoChip(
                                          'Right ${summary['rightAttempt']}',
                                          color: AppColors.success,
                                        ),
                                    ],
                                  ),
                                DynamicFields(
                                  data: _summary,
                                  excludeKeys: const {
                                    'summary',
                                    'totalAttempted',
                                    'rightAttempt',
                                    'returnMessage',
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        RecordSectionTitle(
                          'Topic Questions (${_questions.length})',
                        ),
                        if (_questions.isEmpty)
                          Text(
                            'No questions for this topic.',
                            style: AppTextStyles.caption,
                          )
                        else
                          for (var i = 0; i < _questions.length; i++)
                            RecordCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${i + 1}. ${_questions[i]['questionDescription'] ?? _questions[i]['question'] ?? ''}',
                                    style: AppTextStyles.body.copyWith(
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  for (final o in _optionsOf(_questions[i]))
                                    Builder(
                                      builder: (context) {
                                        final oid = asString(
                                          o['OptionId'],
                                          asString(
                                            o['optionId'],
                                            asString(o['Id']),
                                          ),
                                        );
                                        final isSel =
                                            _selected[_qid(_questions[i], i)] ==
                                                oid;
                                        return InkWell(
                                          onTap: (oid.isEmpty || locked)
                                              ? null
                                              : () => setState(
                                                    () => _selected[_qid(
                                                      _questions[i],
                                                      i,
                                                    )] = oid,
                                                  ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 3,
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Icon(
                                                  isSel
                                                      ? Icons
                                                          .radio_button_checked_rounded
                                                      : Icons
                                                          .radio_button_unchecked_rounded,
                                                  size: 18,
                                                  color: isSel
                                                      ? AppColors.primaryBlue
                                                      : AppColors.textTertiary,
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    asString(
                                                      o['OptionDescription'],
                                                      asString(
                                                        o['optionDescription'],
                                                      ),
                                                    ),
                                                    style: AppTextStyles.caption
                                                        .copyWith(
                                                      color:
                                                          AppColors.textPrimary,
                                                      fontWeight: isSel
                                                          ? FontWeight.w800
                                                          : FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                        if (_result != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              _result!,
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        if (_questions.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: ElevatedButton(
                              onPressed: locked ? null : _submit,
                              child: _attemptController.isBusy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      _attemptAccepted
                                          ? 'Submitted'
                                          : 'Submit Answers',
                                      style: AppTextStyles.buttonLabel.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ],
                    ),
        ),
      ),
    );
  }
}

// ─── Timed test run screen ───────────────────────────────────────────────────

class _TestRunUiState {
  final bool locked;
  final bool busy;
  final bool completed;
  final bool canSubmit;
  final String? result;

  const _TestRunUiState({
    required this.locked,
    required this.busy,
    required this.completed,
    required this.canSubmit,
    required this.result,
  });

  @override
  bool operator ==(Object other) =>
      other is _TestRunUiState &&
      other.locked == locked &&
      other.busy == busy &&
      other.completed == completed &&
      other.canSubmit == canSubmit &&
      other.result == result;

  @override
  int get hashCode => Object.hash(locked, busy, completed, canSubmit, result);
}

class _TestRunScreen extends StatefulWidget {
  final String testId;
  final String testName;
  final int minutes;
  final List<Map<String, dynamic>> questions;
  final DateTime Function()? now;

  const _TestRunScreen({
    required this.testId,
    required this.testName,
    required this.minutes,
    required this.questions,
    this.now,
  });

  @override
  State<_TestRunScreen> createState() => _TestRunScreenState();
}

class _TestRunScreenState extends State<_TestRunScreen>
    with WidgetsBindingObserver {
  final EngagementService _service = EngagementService();
  final SubmissionController _controller = SubmissionController();
  final ValueNotifier<Map<String, String>> _selected =
      ValueNotifier<Map<String, String>>(const <String, String>{});
  final ValueNotifier<_TestRunUiState> _ui = ValueNotifier<_TestRunUiState>(
    const _TestRunUiState(
      locked: false,
      busy: false,
      completed: false,
      canSubmit: true,
      result: null,
    ),
  );

  late final TimedAssessmentDeadline _deadline;
  late final ValueNotifier<TimedAssessmentSnapshot> _countdown;
  late final Widget _body;
  Timer? _timer;
  bool _paused = false;
  bool _completed = false;
  bool _autoDispatched = false;
  bool _expiredWhileManualInFlight = false;
  bool _successDialogShown = false;
  bool _popped = false;
  String? _result;

  @override
  void initState() {
    super.initState();
    _deadline = TimedAssessmentDeadline(
      duration: Duration(minutes: widget.minutes),
      now: widget.now,
    );
    _countdown = ValueNotifier<TimedAssessmentSnapshot>(_deadline.snapshot());
    _body = _TestRunBody(
      questions: widget.questions,
      selected: _selected,
      ui: _ui,
      onSelect: _selectOption,
      onSubmit: _submitManual,
    );
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTimerTick());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _timer = null;
    _controller.dispose();
    _countdown.dispose();
    _selected.dispose();
    _ui.dispose();
    super.dispose();
  }

  static String _qid(Map<String, dynamic> q, int index) =>
      _TopicSheetState._qid(q, index);

  static List<Map<String, dynamic>> _optionsOf(Map<String, dynamic> q) =>
      _TopicSheetState._optionsOf(q);

  void _selectOption(String qid, String optionId) {
    if (!mounted || _ui.value.locked) return;
    final next = Map<String, String>.from(_selected.value);
    next[qid] = optionId;
    _selected.value = Map<String, String>.unmodifiable(next);
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _syncUi() {
    if (!mounted) return;
    final snap = _deadline.snapshot();
    if (snap != _countdown.value) _countdown.value = snap;
    final busy = _controller.isBusy;
    final expired = snap.expired;
    final locked = busy || expired || _completed;
    final next = _TestRunUiState(
      locked: locked,
      busy: busy,
      completed: _completed,
      canSubmit: !busy && !expired && !_completed,
      result: _result,
    );
    if (next != _ui.value) _ui.value = next;
  }

  void _onTimerTick() {
    if (!mounted || _timer == null) return;
    if (_paused) {
      // Wall-clock elapsed time remains authoritative while backgrounded;
      // lifecycle resume recalculates and handles expiry without granting
      // extra time.
      return;
    }
    final snap = _deadline.snapshot();
    if (snap != _countdown.value) _countdown.value = snap;
    _syncUi();
    if (snap.expired) _handleExpiry();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      _paused = false;
      final snap = _deadline.snapshot();
      if (snap != _countdown.value) _countdown.value = snap;
      _syncUi();
      if (snap.expired) _handleExpiry();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _paused = true;
    }
  }

  void _handleExpiry() {
    if (!mounted) return;
    _stopTimer();
    _syncUi();
    if (_completed || _autoDispatched) return;
    if (_paused) return;
    if (_controller.isBusy) {
      _expiredWhileManualInFlight = true;
      return;
    }
    final outcome = _controller.outcome;
    if (outcome?.isUncertain == true || outcome?.isSuccess == true) return;
    unawaited(_startAutoSubmission());
  }

  List<Map<String, dynamic>> _snapshotAnswers() {
    final sel = _selected.value;
    return List<Map<String, dynamic>>.unmodifiable(<Map<String, dynamic>>[
      for (var i = 0; i < widget.questions.length; i++)
        if (sel.containsKey(_qid(widget.questions[i], i)))
          Map<String, dynamic>.unmodifiable({
            'questionId': _qid(widget.questions[i], i),
            'optionId': sel[_qid(widget.questions[i], i)]!,
          }),
    ]);
  }

  Future<SubmissionOutcome> _dispatch({
    required List<Map<String, dynamic>> answers,
    required String timeRemaining,
  }) async {
    try {
      return await _service.submitBasicsTestOutcome(
        testId: widget.testId,
        timeRemaining: timeRemaining,
        answers: answers,
      );
    } catch (e) {
      return classifySubmissionError(
        e,
        rejectionFallback: kBasicsTestRejectionMessage,
        uncertainMessage: kBasicsTestUncertainMessage,
        unauthorizedMessage: kEngagementAuthMessage,
        preDispatchMessage: kBasicsTestPreDispatchMessage,
      );
    }
  }

  Future<void> _startAutoSubmission() async {
    if (!mounted) return;
    final controller = _controller;
    if (controller.isBusy || controller.isDisposed) return;
    if (_completed || _autoDispatched) return;
    final previous = controller.outcome;
    if (previous?.isUncertain == true || previous?.isSuccess == true) return;
    if (!controller.beginSubmission()) return;
    _autoDispatched = true;
    _expiredWhileManualInFlight = false;
    _syncUi();
    try {
      final answers = _snapshotAnswers();
      final timeRemaining = _deadline.snapshot().clock;
      final outcome = await _dispatch(
        answers: answers,
        timeRemaining: timeRemaining,
      );
      if (!mounted) return;
      controller.complete(outcome);
      _afterSettled(outcome);
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kBasicsTestUncertainMessage),
        );
        if (mounted) {
          _result = kBasicsTestUncertainMessage;
          _syncUi();
        }
      }
    }
  }

  Future<void> _submitManual() async {
    if (!mounted) return;
    final controller = _controller;
    if (_completed || controller.outcome?.isSuccess == true) return;
    final previousOutcome = controller.outcome;
    if (!controller.beginValidation()) return;
    _syncUi();

    try {
      if (_deadline.snapshot().expired) {
        controller.cancelValidation();
        _syncUi();
        _handleExpiry();
        return;
      }
      final sel = _selected.value;
      for (var i = 0; i < widget.questions.length; i++) {
        if (!sel.containsKey(_qid(widget.questions[i], i))) {
          controller.cancelValidation();
          if (!mounted) return;
          _syncUi();
          _snack('Please answer all questions.');
          return;
        }
      }

      final answers = _snapshotAnswers();
      if (previousOutcome?.isUncertain == true) {
        final decision = await _confirmUncertainResubmit();
        if (!mounted) {
          controller.cancelValidation();
          return;
        }
        if (decision != true) {
          controller.cancelValidation();
          _syncUi();
          if (_deadline.snapshot().expired) _handleExpiry();
          return;
        }
        if (_deadline.snapshot().expired) {
          controller.cancelValidation();
          _syncUi();
          _handleExpiry();
          return;
        }
      }

      final timeRemaining = _deadline.snapshot().clock;
      if (timeRemaining == '00:00') {
        controller.cancelValidation();
        _syncUi();
        _handleExpiry();
        return;
      }
      if (!mounted || !controller.startSubmission()) {
        controller.cancelValidation();
        if (mounted) _syncUi();
        return;
      }
      _expiredWhileManualInFlight = false;
      _syncUi();
      final outcome = await _dispatch(
        answers: answers,
        timeRemaining: timeRemaining,
      );
      if (!mounted) return;
      controller.complete(outcome);
      _afterSettled(outcome);
    } finally {
      if (controller.isBusy) {
        controller.complete(
          const SubmissionOutcome.uncertain(kBasicsTestUncertainMessage),
        );
        if (mounted) {
          _result = kBasicsTestUncertainMessage;
          _syncUi();
        }
      }
    }
  }

  void _afterSettled(SubmissionOutcome outcome) {
    if (!mounted) return;
    _result = outcome.message;
    if (outcome.isSuccess) {
      _completed = true;
      _stopTimer();
      _syncUi();
      _snack(outcome.message);
      unawaited(_showSuccessDialogOnce(outcome.message));
      return;
    }
    _syncUi();
    _snack(outcome.message);
    if (outcome.isUncertain) {
      _expiredWhileManualInFlight = false;
      return;
    }
    // Confirmed rejection/pre-dispatch is not a possibly processed mutation;
    // if the deadline already expired while this manual request was pending,
    // allow the normal one-shot timeout submission.
    if (_deadline.snapshot().expired &&
        _expiredWhileManualInFlight &&
        !_autoDispatched) {
      _expiredWhileManualInFlight = false;
      _handleExpiry();
    }
  }

  Future<void> _showSuccessDialogOnce(String message) async {
    if (_successDialogShown || !mounted) return;
    _successDialogShown = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Test Submitted'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (!mounted || _popped) return;
    _popped = true;
    Navigator.of(context).pop();
  }

  Future<bool?> _confirmUncertainResubmit() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Previous submission unconfirmed'),
        content: const Text(
          'Your previous test submission could not be confirmed. Submitting '
          'again may create a duplicate submission. Submit again deliberately.',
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
  }

  void _snack(String msg) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TimedAssessmentSnapshot>(
      valueListenable: _countdown,
      child: _body,
      builder: (context, snap, body) {
        return SubPageScaffold(
          title: widget.testName,
          subtitle: 'Time left: ${snap.clock}',
          child: body!,
        );
      },
    );
  }
}

class _TestRunBody extends StatelessWidget {
  final List<Map<String, dynamic>> questions;
  final ValueListenable<Map<String, String>> selected;
  final ValueListenable<_TestRunUiState> ui;
  final void Function(String qid, String optionId) onSelect;
  final VoidCallback onSubmit;

  const _TestRunBody({
    required this.questions,
    required this.selected,
    required this.ui,
    required this.onSelect,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([selected, ui]),
      builder: (context, _) {
        final sel = selected.value;
        final state = ui.value;
        return ListView(
          padding: RecordListView.bottomPad,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: [
            for (var i = 0; i < questions.length; i++)
              RecordCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}. ${questions[i]['questionDescription'] ?? questions[i]['question'] ?? ''}',
                      style: AppTextStyles.body.copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 6),
                    for (final o in _TestRunScreenState._optionsOf(
                      questions[i],
                    ))
                      Builder(
                        builder: (context) {
                          final qid = _TestRunScreenState._qid(questions[i], i);
                          final oid = asString(
                            o['OptionId'],
                            asString(o['optionId'], asString(o['Id'])),
                          );
                          final isSel = sel[qid] == oid;
                          return InkWell(
                            onTap: (oid.isEmpty || state.locked)
                                ? null
                                : () => onSelect(qid, oid),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    isSel
                                        ? Icons.radio_button_checked_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    size: 18,
                                    color: isSel
                                        ? AppColors.primaryBlue
                                        : AppColors.textTertiary,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      asString(
                                        o['OptionDescription'],
                                        asString(o['optionDescription']),
                                      ),
                                      style: AppTextStyles.caption.copyWith(
                                        color: AppColors.textPrimary,
                                        fontWeight: isSel
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            if (state.result != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  state.result!,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: state.canSubmit ? onSubmit : null,
                child: state.busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        state.completed ? 'Submitted' : 'Submit Test',
                        style: AppTextStyles.buttonLabel.copyWith(
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}
