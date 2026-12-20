import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/model_utils.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/neumorphic_surface.dart';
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
  const BackToBasicsScreen({super.key});

  @override
  State<BackToBasicsScreen> createState() => _BackToBasicsScreenState();
}

class _BackToBasicsScreenState extends State<BackToBasicsScreen> {
  final EngagementService _service = EngagementService();

  bool _loading = true;
  String? _error;
  bool _archived = false;
  List<Map<String, dynamic>> _topics = const [];
  List<Map<String, dynamic>> _tests = const [];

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
          debugPrint('[BASICS] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchBasicsTopics(archived: _archived, forceRefresh: forceRefresh)),
        safe(() => _service.fetchBasicsTests(forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      setState(() {
        _topics = (r[0] as List<Map<String, dynamic>>?) ?? const [];
        _tests = (r[1] as List<Map<String, dynamic>>?) ?? const [];
        _loading = false;
        if (r.every((x) => x == null)) _error = 'Could not load BackToBasics data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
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
                  : TabBarView(
                      children: [
                        _buildTopicsTab(),
                        _buildTestsTab(),
                      ],
                    ),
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
                        style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (asBool(t['isAttempt'])) const InfoChip('Attempted', color: AppColors.success),
                    if (asBool(t['topicRead'])) const InfoChip('Read', color: AppColors.primaryBlue),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (asString(t['topicDate']).isNotEmpty)
                      InfoChip(friendlyDate(asString(t['topicDate']))),
                    if (asString(t['tip']).isNotEmpty) InfoChip('Tip: ${t['tip']}'),
                  ],
                ),
                if (asString(t['link']).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(asString(t['link']),
                        style: AppTextStyles.caption.copyWith(fontSize: 10)),
                  ),
                DynamicFields(
                  data: t,
                  excludeKeys: const {
                    'topicID', 'topicDescription', 'topicDate', 'link', 'tip', 'isAttempt',
                    'topicRead', 'isRead', 'attempt', 'returnMessage', 'returnMessageA',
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
    final topicId = asString(topic['topicID'], asString(topic['topicId'], asString(topic['TopicID'])));
    if (topicId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No topic id on this record.'), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TopicSheet(topic: topic, topicId: topicId),
    );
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
                style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (asString(t['testTime']).isNotEmpty)
                    InfoChip('${t['testTime']} minutes', color: AppColors.primaryBlue),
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
                  child: Text(asString(t['attemptMessage']), style: AppTextStyles.caption),
                ),
              DynamicFields(
                data: t,
                excludeKeys: const {
                  'testId', 'testName', 'testTime', 'numberOfQuestions', 'startDateTime',
                  'endDateTime', 'canStart', 'attemptMessage',
                },
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _startTest(t),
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
    final testId = asString(test['testId'], asString(test['testID'], asString(test['TestID'])));
    if (testId.isEmpty) {
      _snack('No test id on this record.');
      return;
    }
    final keyCtrl = TextEditingController();
    final key = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(asString(test['testName'], 'Start Test'), style: AppTextStyles.headline.copyWith(fontSize: 17)),
        content: TextField(
          controller: keyCtrl,
          decoration: const InputDecoration(hintText: 'Test Key (leave blank if not required)', isDense: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, keyCtrl.text.trim()), child: const Text('Start')),
        ],
      ),
    );
    if (key == null) return;

    if (key.isNotEmpty) {
      try {
        final valid = await _service.validateBasicsTestKey(key);
        final map = asMap(valid);
        final ok = asBool(map?['canStart']) ||
            asBool(map?['isValid']) ||
            asBool(map?['ReturnValue']) ||
            (map != null && map.values.any((v) => v.toString().toLowerCase() == 'true'));
        if (!ok) {
          _snack(asString(map?['message'], asString(map?['returnMessage'], 'Invalid test key')));
          // still try to fetch questions only if response doesn't explicitly reject
          if (map != null && (asString(map['message']).isNotEmpty || asString(map['returnMessage']).isNotEmpty)) {
            return;
          }
        }
      } catch (e) {
        _snack('Key validation failed: $e');
        return;
      }
    }

    try {
      final questions = await _service.fetchBasicsTestQuestions(testId);
      if (!mounted) return;
      if (questions.isEmpty) {
        _snack('No questions in this test.');
        return;
      }
      final minutes = int.tryParse(asString(test['testTime'])) ?? 10;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _TestRunScreen(
            testId: testId,
            testName: asString(test['testName'], 'Test'),
            minutes: minutes,
            questions: questions,
          ),
        ),
      );
      if (mounted) await _load(forceRefresh: true);
    } catch (e) {
      _snack('Could not load test questions: $e');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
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

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _questions = const [];
  Map<String, dynamic> _summary = const {};
  final Map<String, String> _selected = {};
  bool _submitting = false;
  bool _marking = false;
  String? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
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
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _markRead() async {
    setState(() => _marking = true);
    try {
      await _service.markBasicsTopicRead(widget.topicId);
      if (!mounted) return;
      setState(() { _marking = false; _result = 'Marked as read'; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _marking = false; _result = 'Failed: $e'; });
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
      if (inner is List) return inner.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (raw is List) return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    return const [];
  }

  Future<void> _submit() async {
    if (_questions.isEmpty) return;
    for (var i = 0; i < _questions.length; i++) {
      if (!_selected.containsKey(_qid(_questions[i], i))) {
        setState(() => _result = 'Please answer all questions.');
        return;
      }
    }
    setState(() { _submitting = true; _result = null; });
    try {
      final answers = <Map<String, dynamic>>[
        for (var i = 0; i < _questions.length; i++)
          {
            'QuestionId': _qid(_questions[i], i),
            'OptionId': _selected[_qid(_questions[i], i)],
          }
      ];
      final res = await _service.submitBasicsTopicAttempt(
        topicId: widget.topicId,
        answers: answers,
      );
      if (!mounted) return;
      setState(() { _submitting = false; _result = res.message; });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() { _submitting = false; _result = 'Submit failed: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = asMap(_summary['summary']) ?? _summary;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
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
                              onPressed: _marking ? null : _markRead,
                              icon: const Icon(Icons.done_all_rounded, size: 16),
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
                                if (summary['totalAttempted'] != null || summary['rightAttempt'] != null)
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      if (summary['totalAttempted'] != null)
                                        InfoChip('Attempted ${summary['totalAttempted']}'),
                                      if (summary['rightAttempt'] != null)
                                        InfoChip('Right ${summary['rightAttempt']}', color: AppColors.success),
                                    ],
                                  ),
                                DynamicFields(
                                  data: _summary,
                                  excludeKeys: const {'summary', 'totalAttempted', 'rightAttempt', 'returnMessage'},
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        RecordSectionTitle('Topic Questions (${_questions.length})'),
                        if (_questions.isEmpty)
                          Text('No questions for this topic.', style: AppTextStyles.caption)
                        else
                          for (var i = 0; i < _questions.length; i++)
                            RecordCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${i + 1}. ${_questions[i]['questionDescription'] ?? _questions[i]['question'] ?? ''}',
                                    style: AppTextStyles.body.copyWith(fontSize: 14),
                                  ),
                                  const SizedBox(height: 6),
                                  for (final o in _optionsOf(_questions[i]))
                                    Builder(builder: (context) {
                                      final oid = asString(o['OptionId'], asString(o['optionId'], asString(o['Id'])));
                                      final isSel = _selected[_qid(_questions[i], i)] == oid;
                                      return InkWell(
                                        onTap: oid.isEmpty
                                            ? null
                                            : () => setState(() => _selected[_qid(_questions[i], i)] = oid),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 3),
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
                                                  asString(o['OptionDescription'], asString(o['optionDescription'])),
                                                  style: AppTextStyles.caption.copyWith(
                                                    color: AppColors.textPrimary,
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
                              ),
                            ),
                        if (_questions.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: ElevatedButton(
                              onPressed: _submitting ? null : _submit,
                              child: _submitting
                                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : Text('Submit Answers', style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
                            ),
                          ),
                        ],
                        if (_result != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(_result!, style: AppTextStyles.caption.copyWith(color: AppColors.textPrimary)),
                          ),
                      ],
                    ),
        ),
      ),
    );
  }
}

// ─── Timed test run screen ───────────────────────────────────────────────────

class _TestRunScreen extends StatefulWidget {
  final String testId;
  final String testName;
  final int minutes;
  final List<Map<String, dynamic>> questions;

  const _TestRunScreen({
    required this.testId,
    required this.testName,
    required this.minutes,
    required this.questions,
  });

  @override
  State<_TestRunScreen> createState() => _TestRunScreenState();
}

class _TestRunScreenState extends State<_TestRunScreen> {
  final EngagementService _service = EngagementService();
  final Map<String, String> _selected = {};
  late int _secondsLeft;
  Timer? _timer;
  bool _submitting = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _secondsLeft = widget.minutes * 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_secondsLeft <= 0) {
        _timer?.cancel();
        _submit(auto: true);
        return;
      }
      setState(() => _secondsLeft--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static String _qid(Map<String, dynamic> q, int index) => _TopicSheetState._qid(q, index);

  String get _clock {
    final m = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final s = (_secondsLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitted || _submitting) return;
    if (!auto) {
      for (var i = 0; i < widget.questions.length; i++) {
        if (!_selected.containsKey(_qid(widget.questions[i], i))) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please answer all questions.'), behavior: SnackBarBehavior.floating),
          );
          return;
        }
      }
    }
    setState(() => _submitting = true);
    try {
      final answers = <Map<String, dynamic>>[
        for (var i = 0; i < widget.questions.length; i++)
          if (_selected.containsKey(_qid(widget.questions[i], i)))
            {
              'questionId': _qid(widget.questions[i], i),
              'optionId': _selected[_qid(widget.questions[i], i)],
            }
      ];
      final res = await _service.submitBasicsTest(
        testId: widget.testId,
        timeRemaining: _clock,
        answers: answers,
      );
      _timer?.cancel();
      if (!mounted) return;
      setState(() { _submitting = false; _submitted = true; });
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Test Submitted'),
          content: Text(res.message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Submit failed: $e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SubPageScaffold(
      title: widget.testName,
      subtitle: 'Time left: $_clock',
      child: ListView(
        padding: RecordListView.bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          for (var i = 0; i < widget.questions.length; i++)
            RecordCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}. ${widget.questions[i]['questionDescription'] ?? widget.questions[i]['question'] ?? ''}',
                    style: AppTextStyles.body.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 6),
                  for (final o in _TopicSheetState._optionsOf(widget.questions[i]))
                    Builder(builder: (context) {
                      final oid = asString(o['OptionId'], asString(o['optionId'], asString(o['Id'])));
                      final isSel = _selected[_qid(widget.questions[i], i)] == oid;
                      return InkWell(
                        onTap: oid.isEmpty
                            ? null
                            : () => setState(() => _selected[_qid(widget.questions[i], i)] = oid),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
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
                                  asString(o['OptionDescription'], asString(o['optionDescription'])),
                                  style: AppTextStyles.caption.copyWith(
                                    color: AppColors.textPrimary,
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
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: _submitting || _submitted ? null : () => _submit(),
              child: _submitting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text('Submit Test', style: AppTextStyles.buttonLabel.copyWith(color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}
