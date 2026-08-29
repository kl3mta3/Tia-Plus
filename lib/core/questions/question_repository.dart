import 'dart:convert';
import 'dart:math';

import 'package:sqlite3/sqlite3.dart';

import '../products/certification_product.dart';
import '../progress/progress_database.dart';
import 'question_sampler.dart';
import 'study_question.dart';

class DomainInfo {
  const DomainInfo({
    required this.code,
    required this.name,
    required this.examWeight,
  });

  final String code;
  final String name;
  final double examWeight;

  String get label => '$code $name';
}

class QuestionRepository {
  static String? _databasePath;
  static ExamDefinition? _activeExam;
  static final Map<String, List<StudyQuestion>> _questionCache = {};
  static final Map<String, List<DomainInfo>> _domainCache = {};
  static final Map<String, Map<String, String>> _packMetaCache = {};

  static ExamDefinition? get activeExam => _activeExam;

  static void clearCaches() {
    _questionCache.clear();
    _domainCache.clear();
    _packMetaCache.clear();
  }

  static void configure({
    required String? databasePath,
    required ExamDefinition? exam,
  }) {
    _databasePath = databasePath;
    _activeExam = exam;
  }

  static Future<List<StudyQuestion>> load() async {
    final path = _requiredPath;
    if (_questionCache[path] case final cached?) return cached;
    final database = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      final questionRows = database.select('''
        SELECT q.id, q.stable_id, q.content_fingerprint,
               o.code AS objective, q.topic, q.stem, q.explanation,
               q.question_type, p.instructions, p.stimulus_json,
               p.interaction_json, p.correct_response_json, p.scoring_json,
               p.accessibility_text, p.estimated_minutes
        FROM questions q
        JOIN objectives o ON o.id = q.objective_id
        LEFT JOIN pbq_payloads p ON p.question_id = q.id
        ORDER BY q.id
      ''');
      final optionsByQuestion = <String, List<AnswerChoice>>{};
      final optionRows = database.select('''
        SELECT a.question_id, a.option_key, a.option_text,
               a.is_correct, a.rationale
        FROM answer_options a
        ORDER BY a.question_id, a.display_order
      ''');
      for (final option in optionRows) {
        final questionId = option['question_id'] as String;
        optionsByQuestion
            .putIfAbsent(questionId, () => [])
            .add(
              AnswerChoice(
                key: option['option_key'] as String,
                text: option['option_text'] as String,
                correct: option['is_correct'] == 1,
                rationale: option['rationale'] as String,
              ),
            );
      }
      final questions = questionRows
          .map(
            (row) => StudyQuestion(
              id: row['id'] as String,
              stableId: row['stable_id'] as String,
              contentFingerprint: row['content_fingerprint'] as String,
              objective: row['objective'] as String,
              topic: row['topic'] as String,
              stem: row['stem'] as String,
              explanation: row['explanation'] as String,
              type: StudyQuestionType.fromDatabase(
                row['question_type'] as String,
              ),
              options: List.unmodifiable(
                optionsByQuestion[row['id'] as String] ?? const [],
              ),
              pbq: row['instructions'] == null
                  ? null
                  : PbqPayload(
                      instructions: row['instructions'] as String,
                      stimulus: _decodeMap(row['stimulus_json'] as String),
                      interaction: _decodeMap(
                        row['interaction_json'] as String,
                      ),
                      correctResponse: _decodeMap(
                        row['correct_response_json'] as String,
                      ),
                      scoring: _decodeMap(row['scoring_json'] as String),
                      accessibilityText: row['accessibility_text'] as String,
                      estimatedMinutes: row['estimated_minutes'] as int,
                    ),
            ),
          )
          .toList(growable: false);
      return _questionCache[path] = List.unmodifiable(questions);
    } finally {
      database.close();
    }
  }

  static Future<List<DomainInfo>> loadDomains() async {
    final path = _requiredPath;
    if (_domainCache[path] case final cached?) return cached;
    final database = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      final domains = database
          .select('SELECT code, name, exam_weight FROM domains ORDER BY id')
          .map(
            (row) => DomainInfo(
              code: row['code'] as String,
              name: row['name'] as String,
              examWeight: (row['exam_weight'] as num).toDouble(),
            ),
          )
          .toList(growable: false);
      return _domainCache[path] = List.unmodifiable(domains);
    } finally {
      database.close();
    }
  }

  /// The pack's own recorded metadata — exam maximums, duration, passing
  /// score — read from inside `questions.sqlite` itself.
  ///
  /// This is the source of truth in preference to any hardcoded value on
  /// `ExamDefinition`: this database is the one pack-associated artifact
  /// guaranteed present on every distribution path (bundled asset, on-demand
  /// download, or local dev), where `manifest.json` is a build artifact that
  /// is not. An older pack built before `pack_meta` existed returns an empty
  /// map rather than throwing, so callers fall back to `ExamDefinition`'s
  /// compiled-in defaults.
  static Future<Map<String, String>> loadPackMeta() async {
    final path = _requiredPath;
    if (_packMetaCache[path] case final cached?) return cached;
    final database = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      final rows = database.select('SELECT key, value FROM pack_meta');
      final meta = {
        for (final row in rows) row['key'] as String: row['value'] as String,
      };
      return _packMetaCache[path] = Map.unmodifiable(meta);
    } on SqliteException {
      return _packMetaCache[path] = const {};
    } finally {
      database.close();
    }
  }

  static Future<List<StudyQuestion>> randomQuestions(
    int count, {
    String? domain,
    Random? random,
  }) async {
    final weights = {
      for (final item in await loadDomains())
        item.code.split('.').first: item.examWeight,
    };
    return QuestionSampler.select(
      questions: await load(),
      count: count,
      domainWeights: weights,
      domain: domain,
      random: random,
    );
  }

  static Future<List<StudyQuestion>> balancedFlashcards(int count) async {
    final questions = (await load())
        .where((question) => question.usesAnswerOptions)
        .toList(growable: false);
    final missedIds = _activeExam == null
        ? const <String>{}
        : (await ProgressDatabase.open()).missedStableIds(_activeExam!.code);
    if (missedIds.isNotEmpty) {
      final missed = questions
          .where((question) => missedIds.contains(question.stableId))
          .toList();
      missed.shuffle(Random());
      if (missed.isNotEmpty) {
        return missed.take(count).toList(growable: false);
      }
    }
    final byDomain = <String, List<StudyQuestion>>{};
    for (final question in questions) {
      byDomain
          .putIfAbsent(question.objective.split('.').first, () => [])
          .add(question);
    }
    for (final group in byDomain.values) {
      group.shuffle(Random());
    }
    final domainOrder = (await loadDomains())
        .map((domain) => domain.code.split('.').first)
        .toList(growable: false);
    final selected = <StudyQuestion>[];
    while (selected.length < count &&
        byDomain.values.any((group) => group.isNotEmpty)) {
      final countBeforePass = selected.length;
      for (final domain in domainOrder) {
        final group = byDomain[domain];
        if (group != null && group.isNotEmpty && selected.length < count) {
          selected.add(group.removeLast());
        }
      }
      if (selected.length == countBeforePass) {
        final remaining = byDomain.values
            .expand((group) => group)
            .take(count - selected.length);
        selected.addAll(remaining);
        break;
      }
    }
    return selected;
  }

  static String get _requiredPath {
    final path = _databasePath;
    if (path == null) throw StateError('No question database is selected.');
    return path;
  }

  static Map<String, dynamic> _decodeMap(String source) =>
      Map<String, dynamic>.from(jsonDecode(source) as Map);
}
