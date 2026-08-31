import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/progress/progress_database.dart';
import '../../core/accessibility/text_to_speech_service.dart';
import '../../core/questions/question_repository.dart';
import '../../core/questions/study_question.dart';
import '../../widgets/app_background.dart';
import '../../widgets/question_chart.dart';
import '../../widgets/speak_button.dart';
import 'exam_config.dart';

class ExamSessionPage extends StatefulWidget {
  const ExamSessionPage({super.key, required this.config, this.questions});

  final ExamConfig config;
  final List<StudyQuestion>? questions;

  @override
  State<ExamSessionPage> createState() => _ExamSessionPageState();
}

class _ExamSessionPageState extends State<ExamSessionPage> {
  late final Future<List<StudyQuestion>> _questions;
  int _index = 0;
  double _pointsEarned = 0;
  double _pointsPossible = 0;
  bool _submitted = false;
  Timer? _timer;
  late int _remainingSeconds;

  String? _activeQuestionId;
  final Set<String> _selectedKeys = {};
  List<String> _orderedItems = [];
  List<String> _leftItems = [];
  List<String> _targets = [];
  final Map<String, String> _mapping = {};
  String? _selectedChoice;
  final Map<String, String> _fieldAnswers = {};
  final Set<String> _selectedRegions = {};
  _QuestionScore? _lastScore;

  List<StudyQuestion>? _loadedQuestions;
  late final String? _examCode;
  late final Future<void> _attemptStart;
  int? _attemptId;
  bool _attemptFinished = false;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.config.durationMinutes * 60;
    _questions = widget.questions == null
        ? QuestionRepository.randomQuestions(
            widget.config.questionCount,
            domain: widget.config.domain,
          )
        : Future.value(widget.questions);
    _examCode = QuestionRepository.activeExam?.code;
    _attemptStart = _questions.then(_startAttempt);
    _startTimer();
  }

  /// Opens (or reopens, on an app restart mid-attempt — a fresh `startAttempt`
  /// row is the honest record; the earlier one stays incomplete) this
  /// session's attempt record, once the question draw is known. Runs once the
  /// `_questions` future resolves, which happens exactly once per page.
  Future<void> _startAttempt(List<StudyQuestion> questions) async {
    _loadedQuestions = questions;
    final examCode = _examCode;
    if (examCode == null) return;
    final progress = await ProgressDatabase.open();
    if (!mounted) return;
    _attemptId = progress.startAttempt(
      examCode: examCode,
      mode: widget.config.kind == ExamKind.practice ? 'practice' : 'simulation',
      questionStableIds: questions.map((q) => q.stableId).toList(),
    );
  }

  /// Records the attempt complete the moment `_index` reaches (or, on a timed
  /// exam's forced cutoff, overshoots) the end of the draw. Guarded by
  /// [_attemptFinished] because both the timer's forced-completion path and
  /// `_advance` can each reach this after the exam is already over.
  Future<void> _finishAttemptIfDone() async {
    await _attemptStart;
    final total = _loadedQuestions?.length;
    final id = _attemptId;
    if (total == null || id == null || _index < total || _attemptFinished) {
      return;
    }
    _attemptFinished = true;
    final percent = _pointsPossible == 0
        ? 0.0
        : (_pointsEarned / _pointsPossible * 100);
    await _finishAttempt(id, percent);
  }

  Future<void> _finishAttempt(int attemptId, double scorePercent) async {
    final progress = await ProgressDatabase.open();
    progress.finishAttempt(attemptId: attemptId, scorePercent: scorePercent);
  }

  void _startTimer() {
    if (widget.config.timed && _remainingSeconds > 0) {
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_remainingSeconds <= 1) {
          _timer?.cancel();
          setState(() {
            _remainingSeconds = 0;
            _index = widget.config.questionCount;
          });
          unawaited(_finishAttemptIfDone());
        } else {
          setState(() => _remainingSeconds--);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(TextToSpeechService.instance.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.config.title),
        actions: [
          if (widget.config.timed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Center(child: Text(_formattedTime)),
            ),
        ],
      ),
      body: AppBackground(
        child: FutureBuilder<List<StudyQuestion>>(
          future: _questions,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text('Unable to load questions: ${snapshot.error}'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final questions = snapshot.data!;
            if (_index >= questions.length) return _results();
            return _question(questions[_index], questions.length);
          },
        ),
      ),
    );
  }

  Widget _question(StudyQuestion question, int total) {
    _ensureResponseState(question);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LinearProgressIndicator(value: (_index + 1) / total),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Question ${_index + 1} of $total, Objective ${question.objective}',
                    ),
                  ),
                  _TypeBadge(type: question.type),
                ],
              ),
              const SizedBox(height: 22),
              SpeakableText(
                speechId: '${question.id}-stem',
                text: question.stem,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (question.pbq case final payload?) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const Icon(Icons.touch_app_outlined),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SpeakableText(
                            speechId: '${question.id}-instructions',
                            text: payload.instructions,
                          ),
                        ),
                        Text('${payload.estimatedMinutes} min'),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              _interaction(question),
              if (_submitted && widget.config.showFeedback) ...[
                const SizedBox(height: 16),
                _feedback(question),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: _pause,
                    icon: const Icon(Icons.pause),
                    label: const Text('Pause'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: _submitted || _hasResponse(question)
                        ? () => unawaited(_advance(question))
                        : null,
                    child: Text(_submitted ? 'Next' : 'Submit answer'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _interaction(StudyQuestion question) => switch (question.type) {
    StudyQuestionType.singleChoice => _singleChoice(question),
    StudyQuestionType.multipleResponse => _multipleResponse(question),
    StudyQuestionType.ordering => _ordering(question),
    StudyQuestionType.matching => _matching(question),
    StudyQuestionType.dragDrop => _dragDrop(question),
    StudyQuestionType.chartInterpretation => _chart(question),
    StudyQuestionType.multiPart => _multiPart(question),
    StudyQuestionType.hotspotDropdown => _hotspot(question),
  };

  Widget _singleChoice(StudyQuestion question) {
    return RadioGroup<String>(
      key: const Key('single-choice-interaction'),
      groupValue: _selectedKeys.firstOrNull,
      onChanged: (value) {
        if (_submitted) return;
        setState(() {
          _selectedKeys.clear();
          if (value != null) _selectedKeys.add(value);
        });
      },
      child: Column(
        children: [
          for (final option in question.options)
            Card(
              child: RadioListTile<String>(
                value: option.key,
                title: SpeakableText(
                  speechId: '${question.id}-option-${option.key}',
                  text: '${option.key}. ${option.text}',
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _multipleResponse(StudyQuestion question) {
    return Column(
      key: const Key('multiple-response-interaction'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Select all correct answers.',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        for (final option in question.options)
          Card(
            child: CheckboxListTile(
              value: _selectedKeys.contains(option.key),
              title: SpeakableText(
                speechId: '${question.id}-option-${option.key}',
                text: '${option.key}. ${option.text}',
              ),
              onChanged: _submitted
                  ? null
                  : (selected) => setState(() {
                      if (selected == true) {
                        _selectedKeys.add(option.key);
                      } else {
                        _selectedKeys.remove(option.key);
                      }
                    }),
            ),
          ),
      ],
    );
  }

  Widget _ordering(StudyQuestion question) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Drag the handles to put every item in order.',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        ReorderableListView.builder(
          key: const Key('ordering-interaction'),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: _orderedItems.length,
          onReorderItem: (oldIndex, newIndex) {
            if (_submitted) return;
            setState(() {
              final item = _orderedItems.removeAt(oldIndex);
              _orderedItems.insert(newIndex, item);
            });
          },
          itemBuilder: (context, index) {
            final item = _orderedItems[index];
            return Card(
              key: ValueKey(item),
              child: ListTile(
                leading: CircleAvatar(child: Text('${index + 1}')),
                title: Row(
                  children: [
                    SpeakButton(
                      speechId: '${question.id}-order-$item',
                      text: item,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: ReorderableDragStartListener(
                        index: index,
                        enabled: !_submitted,
                        child: MouseRegion(
                          cursor: _submitted
                              ? SystemMouseCursors.basic
                              : SystemMouseCursors.grab,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(item),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                trailing: ReorderableDragStartListener(
                  index: index,
                  enabled: !_submitted,
                  child: MouseRegion(
                    cursor: _submitted
                        ? SystemMouseCursors.basic
                        : SystemMouseCursors.grab,
                    child: const Tooltip(
                      message: 'Drag to reorder',
                      child: SizedBox.square(
                        dimension: 48,
                        child: Icon(Icons.drag_handle),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _matching(StudyQuestion question) {
    final repeat = question.pbq?.interaction['targets_may_repeat'] == true;
    return Column(
      key: const Key('matching-interaction'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Choose the best match for each item.',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        for (final item in _leftItems)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: SpeakableText(
                      speechId: '${question.id}-match-item-$item',
                      text: item,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('$item-${_mapping[item]}'),
                      initialValue: _mapping[item],
                      decoration: const InputDecoration(labelText: 'Match'),
                      items: [
                        for (final target in _targets)
                          if (repeat ||
                              _mapping[item] == target ||
                              !_mapping.containsValue(target))
                            DropdownMenuItem(
                              value: target,
                              child: Text(
                                target,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                      ],
                      onChanged: _submitted
                          ? null
                          : (target) => setState(() {
                              if (target == null) {
                                _mapping.remove(item);
                              } else {
                                _mapping[item] = target;
                              }
                            }),
                    ),
                  ),
                  SpeakButton(
                    speechId: '${question.id}-match-options-$item',
                    text: 'Possible matches. ${_targets.join('. ')}',
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _dragDrop(StudyQuestion question) {
    final repeat = question.pbq?.interaction['targets_may_repeat'] == true;
    final unassigned = _leftItems.where((item) => !_mapping.containsKey(item));
    return Column(
      key: const Key('drag-drop-interaction'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Drag each item onto its matching target.',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            TextButton.icon(
              onPressed: _submitted ? null : () => setState(_mapping.clear),
              icon: const Icon(Icons.refresh),
              label: const Text('Reset'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final item in unassigned) _draggableItem(item)],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final target in _targets)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DragTarget<String>(
              onWillAcceptWithDetails: (_) => !_submitted,
              onAcceptWithDetails: (details) => setState(() {
                if (!repeat) {
                  _mapping.removeWhere((_, value) => value == target);
                }
                _mapping[details.data] = target;
              }),
              builder: (context, candidates, rejected) {
                final assigned = _mapping.entries
                    .where((entry) => entry.value == target)
                    .map((entry) => entry.key);
                return Container(
                  constraints: const BoxConstraints(minHeight: 76),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: candidates.isNotEmpty
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Theme.of(context).colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SpeakableText(
                          speechId: '${question.id}-target-$target',
                          text: target,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final item in assigned) _draggableItem(item),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _draggableItem(String item) => Draggable<String>(
    data: item,
    maxSimultaneousDrags: _submitted ? 0 : 1,
    feedback: Material(
      color: Colors.transparent,
      child: Chip(label: Text(item)),
    ),
    childWhenDragging: Opacity(opacity: 0.35, child: Chip(label: Text(item))),
    child: Chip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SpeakButton(
            speechId: '$_activeQuestionId-drag-$item',
            text: item,
            iconSize: 18,
          ),
          Text(item),
        ],
      ),
    ),
  );

  Widget _chart(StudyQuestion question) {
    final payload = question.pbq!;
    final chart = Map<String, dynamic>.from(payload.stimulus['chart'] as Map);
    final choices = _strings(payload.interaction['choices']);
    return Column(
      key: const Key('chart-interaction'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuestionChart(chart: chart),
        const SizedBox(height: 14),
        RadioGroup<String>(
          groupValue: _selectedChoice,
          onChanged: (value) {
            if (_submitted) return;
            setState(() => _selectedChoice = value);
          },
          child: Column(
            children: [
              for (final choice in choices)
                Card(
                  child: RadioListTile<String>(
                    value: choice,
                    title: SpeakableText(
                      speechId: '${question.id}-chart-choice-$choice',
                      text: choice,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _multiPart(StudyQuestion question) {
    final fields = (question.pbq!.interaction['fields'] as List).cast<Map>();
    return Column(
      key: const Key('multi-part-interaction'),
      children: [
        for (final rawField in fields)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: _multiPartField(question.id, rawField),
            ),
          ),
      ],
    );
  }

  /// A field is a dropdown when it carries `options`; otherwise it is a free
  /// entry field, currently only authored as `"input": "number"` but treated
  /// as free text for anything else unrecognized rather than crashing — a
  /// missing option list used to be read as a builder error instead of a
  /// different field shape (`(rawField['options'] as List)` with no null
  /// check), which crashed on any multi-part PBQ using it. `PK0005-PBQ-062`
  /// (a weighted-score calculation) is the one authored example.
  Widget _multiPartField(String questionId, Map rawField) {
    final id = rawField['id'] as String;
    final label = rawField['label'] as String;
    if (rawField['options'] case final rawOptions?) {
      final options = _strings(rawOptions);
      return DropdownButtonFormField<String>(
        key: ValueKey('$id-${_fieldAnswers[id]}'),
        initialValue: _fieldAnswers[id],
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: SpeakButton(
            speechId: '$questionId-field-$id',
            text: '$label. Possible answers. ${options.join('. ')}',
          ),
        ),
        items: [
          for (final option in options)
            DropdownMenuItem(value: option, child: Text(option)),
        ],
        onChanged: _submitted
            ? null
            : (value) => setState(() {
                if (value != null) _fieldAnswers[id] = value;
              }),
      );
    }
    final numeric = rawField['input'] == 'number';
    return TextFormField(
      // Keyed on the field id alone, not the current answer: a key that
      // changes with every keystroke would tear down and recreate this
      // field's State (and its internal TextEditingController) on every
      // character typed, losing focus and cursor position each time.
      key: ValueKey(id),
      initialValue: _fieldAnswers[id],
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: SpeakButton(speechId: '$questionId-field-$id', text: label),
      ),
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      enabled: !_submitted,
      onChanged: (value) => setState(() {
        if (value.isEmpty) {
          _fieldAnswers.remove(id);
        } else {
          _fieldAnswers[id] = value;
        }
      }),
    );
  }

  Widget _hotspot(StudyQuestion question) {
    final payload = question.pbq!;
    final regions = (payload.stimulus['regions'] as List).cast<Map>();
    final limit = payload.interaction['selection_limit'] as int? ?? 1;
    return Card(
      key: const Key('hotspot-interaction'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Select ${limit == 1 ? 'one region' : 'up to $limit regions'}.',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final region in regions)
                  ChoiceChip(
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SpeakButton(
                          speechId: '${question.id}-region-${region['id']}',
                          text: region['label'] as String,
                          iconSize: 18,
                        ),
                        Text(region['label'] as String),
                      ],
                    ),
                    selected: _selectedRegions.contains(region['id']),
                    onSelected: _submitted
                        ? null
                        : (selected) => setState(() {
                            final id = region['id'] as String;
                            if (selected) {
                              if (limit == 1) _selectedRegions.clear();
                              if (_selectedRegions.length < limit) {
                                _selectedRegions.add(id);
                              }
                            } else {
                              _selectedRegions.remove(id);
                            }
                          }),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _ensureResponseState(StudyQuestion question) {
    if (_activeQuestionId == question.id) return;
    _activeQuestionId = question.id;
    _selectedKeys.clear();
    _mapping.clear();
    _fieldAnswers.clear();
    _selectedRegions.clear();
    _selectedChoice = null;
    _lastScore = null;
    _orderedItems = [];
    _leftItems = [];
    _targets = [];
    final payload = question.pbq;
    if (payload == null) return;
    switch (question.type) {
      case StudyQuestionType.ordering:
        _orderedItems = List<String>.of(
          _strings(payload.interaction['items']),
          growable: true,
        );
        if (payload.interaction['shuffle'] == true) {
          _orderedItems.shuffle(Random());
        }
      case StudyQuestionType.matching || StudyQuestionType.dragDrop:
        _leftItems = _strings(payload.interaction['left_items']);
        _targets = _strings(payload.interaction['targets']);
        if (payload.interaction['shuffle_left'] == true) {
          _leftItems.shuffle(Random());
        }
        if (payload.interaction['shuffle_targets'] == true) {
          _targets.shuffle(Random());
        }
      default:
        break;
    }
  }

  bool _hasResponse(StudyQuestion question) => switch (question.type) {
    StudyQuestionType.singleChoice => _selectedKeys.length == 1,
    StudyQuestionType.multipleResponse => _selectedKeys.isNotEmpty,
    StudyQuestionType.ordering => _orderedItems.isNotEmpty,
    StudyQuestionType.matching ||
    StudyQuestionType.dragDrop => _mapping.length == _leftItems.length,
    StudyQuestionType.chartInterpretation => _selectedChoice != null,
    StudyQuestionType.multiPart =>
      _fieldAnswers.length ==
          (question.pbq!.interaction['fields'] as List).length,
    StudyQuestionType.hotspotDropdown => _selectedRegions.isNotEmpty,
  };

  _QuestionScore _score(StudyQuestion question) {
    switch (question.type) {
      case StudyQuestionType.singleChoice:
      case StudyQuestionType.multipleResponse:
        final correct = question.correctAnswers
            .map((option) => option.key)
            .toSet();
        final full = _sameSet(_selectedKeys, correct);
        return _QuestionScore(full ? 1 : 0, 1, full);
      case StudyQuestionType.ordering:
        final correct = _strings(
          question.pbq!.correctResponse['ordered_items'],
        );
        var earned = 0.0;
        for (var index = 0; index < correct.length - 1; index++) {
          final first = _orderedItems.indexOf(correct[index]);
          final second = _orderedItems.indexOf(correct[index + 1]);
          if (second == first + 1) earned++;
        }
        final possible = question.pbq!.maximumPoints;
        return _QuestionScore(earned, possible, earned == possible);
      case StudyQuestionType.matching:
      case StudyQuestionType.dragDrop:
        final correct = Map<String, dynamic>.from(
          question.pbq!.correctResponse['mapping'] as Map,
        );
        final earned = correct.entries
            .where((entry) => _mapping[entry.key] == entry.value)
            .length
            .toDouble();
        final possible = question.pbq!.maximumPoints;
        return _QuestionScore(earned, possible, earned == possible);
      case StudyQuestionType.chartInterpretation:
        final correct = question.pbq!.correctResponse['selected_choice'];
        final full = _selectedChoice == correct;
        return _QuestionScore(full ? 1 : 0, 1, full);
      case StudyQuestionType.multiPart:
        final correct = Map<String, dynamic>.from(
          question.pbq!.correctResponse['field_answers'] as Map,
        );
        final earned = correct.entries
            .where(
              (entry) => _fieldMatches(_fieldAnswers[entry.key], entry.value),
            )
            .length
            .toDouble();
        final possible = question.pbq!.maximumPoints;
        return _QuestionScore(earned, possible, earned == possible);
      case StudyQuestionType.hotspotDropdown:
        final correct = _strings(
          question.pbq!.correctResponse['selected_region_ids'],
        ).toSet();
        final full = _sameSet(_selectedRegions, correct);
        return _QuestionScore(full ? 1 : 0, 1, full);
    }
  }

  Widget _feedback(StudyQuestion question) {
    final score = _lastScore!;
    final colors = Theme.of(context).colorScheme;
    final color = score.fullyCorrect
        ? colors.primaryContainer
        : score.earned > 0
        ? colors.tertiaryContainer
        : colors.errorContainer;
    return Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              score.fullyCorrect
                  ? 'Correct'
                  : score.earned > 0
                  ? 'Partially correct'
                  : 'Incorrect',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (score.possible > 1)
              Text(
                '${_number(score.earned)} of ${_number(score.possible)} points',
              ),
            const SizedBox(height: 8),
            SpeakableText(
              speechId: '${question.id}-explanation',
              text: question.explanation,
            ),
            const SizedBox(height: 8),
            SpeakableText(
              speechId: '${question.id}-correct-response',
              text: 'Correct response: ${question.correctResponseSummary}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _advance(StudyQuestion question) async {
    if (!_submitted) {
      final score = _score(question);
      _lastScore = score;
      _pointsEarned += score.earned;
      _pointsPossible += score.possible;
      await _recordAnswer(question, score.fullyCorrect);
      if (!mounted) return;
      if (widget.config.showFeedback) {
        setState(() => _submitted = true);
        return;
      }
    }
    await TextToSpeechService.instance.stop();
    if (!mounted) return;
    setState(() {
      _index++;
      _submitted = false;
      _activeQuestionId = null;
    });
    await _finishAttemptIfDone();
  }

  Future<void> _recordAnswer(StudyQuestion question, bool correct) async {
    final examCode = _examCode;
    if (examCode == null) return;
    final progress = await ProgressDatabase.open();
    progress.recordAnswer(
      examCode: examCode,
      stableId: question.stableId,
      contentFingerprint: question.contentFingerprint,
      correct: correct,
    );
  }

  String get _formattedTime {
    final minutes = _remainingSeconds ~/ 60;
    final seconds = _remainingSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _pause() async {
    _timer?.cancel();
    final exit = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Exam paused'),
        content: const Text('Your current answers remain in this session.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Exit exam'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Resume'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (exit == true) {
      Navigator.pop(context);
    } else {
      _startTimer();
    }
  }

  Widget _results() {
    final percent = _pointsPossible == 0
        ? 0
        : (_pointsEarned / _pointsPossible * 100).round();
    return Center(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.emoji_events_outlined, size: 54),
              const SizedBox(height: 14),
              Text(
                'Attempt complete',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text('$percent% of available points'),
              const SizedBox(height: 4),
              Text(
                '${_number(_pointsEarned)} of ${_number(_pointsPossible)} points',
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Return to exams'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static List<String> _strings(dynamic value) =>
      (value as List).map((item) => item.toString()).toList(growable: false);

  static bool _sameSet(Set<String> first, Set<String> second) =>
      first.length == second.length && first.containsAll(second);

  /// Whether one multi-part field's typed answer matches its authored
  /// correct value. A dropdown field's correct value is a `String` and
  /// compares directly; a number field's is a JSON `num`, so the learner's
  /// text is parsed before comparing — `given == correct` would compare a
  /// `String` against a `num` and always be false, silently marking a
  /// perfectly correct numeric answer wrong.
  static bool _fieldMatches(String? given, dynamic correct) {
    if (given == null) return false;
    if (correct is num) {
      final parsed = double.tryParse(given);
      return parsed != null && parsed == correct.toDouble();
    }
    return given == correct;
  }

  static String _number(double value) => value == value.roundToDouble()
      ? value.round().toString()
      : value.toStringAsFixed(1);
}

class _QuestionScore {
  const _QuestionScore(this.earned, this.possible, this.fullyCorrect);

  final double earned;
  final double possible;
  final bool fullyCorrect;
}

class _TypeBadge extends StatelessWidget {
  const _TypeBadge({required this.type});

  final StudyQuestionType type;

  @override
  Widget build(BuildContext context) {
    final label = switch (type) {
      StudyQuestionType.singleChoice => 'Single choice',
      StudyQuestionType.multipleResponse => 'Select multiple',
      StudyQuestionType.ordering => 'Ordering PBQ',
      StudyQuestionType.matching => 'Matching PBQ',
      StudyQuestionType.dragDrop => 'Drag-and-drop PBQ',
      StudyQuestionType.chartInterpretation => 'Chart PBQ',
      StudyQuestionType.multiPart => 'Multi-part PBQ',
      StudyQuestionType.hotspotDropdown => 'Hotspot PBQ',
    };
    return Chip(label: Text(label));
  }
}

class _ChartDisplay extends StatelessWidget {
  const _ChartDisplay({required this.chart});

  final Map<String, dynamic> chart;

  @override
  Widget build(BuildContext context) {
    final rawType = chart['type'] as String? ?? 'data';
    final type = rawType.replaceAll('_', ' ').toUpperCase();
    final values = chart.entries.where((entry) => entry.key != 'type').toList();
    final visual = _visual(rawType);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(type, style: Theme.of(context).textTheme.titleMedium),
            if (visual != null) ...[const SizedBox(height: 14), visual],
            const Divider(),
            for (final entry in values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 180,
                      child: Text(
                        _label(entry.key),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Expanded(child: Text(_format(entry.value))),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _label(String value) => value
      .split('_')
      .map(
        (part) => part.isEmpty
            ? part
            : '${part[0].toUpperCase()}${part.substring(1)}',
      )
      .join(' ');

  static String _format(dynamic value) {
    if (value is List) return value.map(_format).join(', ');
    if (value is Map) {
      return value.entries
          .map(
            (entry) =>
                '${_label(entry.key.toString())}: ${_format(entry.value)}',
          )
          .join('; ');
    }
    return value.toString();
  }

  Widget? _visual(String type) {
    if (type == 'bar') {
      final mapped = chart.values.whereType<Map>().firstOrNull;
      if (mapped != null && mapped.values.every((value) => value is num)) {
        return _BarPreview(
          values: mapped.map(
            (key, value) => MapEntry(key.toString(), (value as num).toDouble()),
          ),
        );
      }
      final scalarValues = <String, double>{};
      for (final entry in chart.entries) {
        if (entry.key != 'type' && entry.value is num) {
          scalarValues[entry.key] = (entry.value as num).toDouble();
        }
      }
      if (scalarValues.isNotEmpty) return _BarPreview(values: scalarValues);
    }
    if (type == 'line' ||
        type == 'run' ||
        type == 'burndown' ||
        type == 'burnup' ||
        type == 'velocity' ||
        type == 'control') {
      const axisKeys = {
        'x',
        'weeks',
        'hours',
        'days',
        'cycles',
        'scans',
        'packets',
        'time',
        'minutes',
        'months',
        'sprints',
        'quarters',
      };
      List<double>? series;
      final seriesMap = chart['series'];
      if (seriesMap is Map) {
        final raw = seriesMap.values.whereType<List>().firstOrNull;
        if (raw != null && raw.every((value) => value is num)) {
          series = raw.map((value) => (value as num).toDouble()).toList();
        }
      }
      series ??= chart.entries
          .where(
            (entry) =>
                !axisKeys.contains(entry.key) &&
                entry.value is List &&
                (entry.value as List).every((value) => value is num),
          )
          .map(
            (entry) => (entry.value as List)
                .map((value) => (value as num).toDouble())
                .toList(),
          )
          .firstOrNull;
      if (series != null && series.length > 1) {
        return _LinePreview(values: series);
      }
    }
    return null;
  }
}

class _BarPreview extends StatelessWidget {
  const _BarPreview({required this.values});

  final Map<String, double> values;

  @override
  Widget build(BuildContext context) {
    final maximum = values.values.fold<double>(0, max);
    return Column(
      children: [
        for (final entry in values.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 120,
                  child: Text(_ChartDisplay._label(entry.key)),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      minHeight: 18,
                      value: maximum == 0 ? 0 : entry.value / maximum,
                    ),
                  ),
                ),
                SizedBox(
                  width: 58,
                  child: Text(
                    entry.value.toStringAsFixed(
                      entry.value == entry.value.roundToDouble() ? 0 : 1,
                    ),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _LinePreview extends StatelessWidget {
  const _LinePreview({required this.values});

  final List<double> values;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 170,
      child: CustomPaint(
        painter: _LinePainter(
          values: values,
          color: Theme.of(context).colorScheme.primary,
          gridColor: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.values,
    required this.color,
    required this.gridColor,
  });

  final List<double> values;
  final Color color;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var line = 0; line <= 4; line++) {
      final y = size.height * line / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final minimum = values.reduce(min);
    final maximum = values.reduce(max);
    final range = max(1, maximum - minimum);
    final path = Path();
    for (var index = 0; index < values.length; index++) {
      final x = size.width * index / (values.length - 1);
      final y = size.height - ((values[index] - minimum) / range * size.height);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor;
}
