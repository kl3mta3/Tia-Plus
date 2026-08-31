enum StudyQuestionType {
  singleChoice('single_choice'),
  multipleResponse('multiple_response'),
  ordering('ordering'),
  matching('matching'),
  dragDrop('drag_drop'),
  chartInterpretation('chart_interpretation'),
  multiPart('multi_part'),
  hotspotDropdown('hotspot_dropdown');

  const StudyQuestionType(this.databaseValue);

  final String databaseValue;

  static StudyQuestionType fromDatabase(String value) => values.firstWhere(
    (type) => type.databaseValue == value,
    orElse: () => throw FormatException('Unsupported question type: $value'),
  );
}

class PbqPayload {
  const PbqPayload({
    required this.instructions,
    required this.stimulus,
    required this.interaction,
    required this.correctResponse,
    required this.scoring,
    required this.accessibilityText,
    required this.estimatedMinutes,
  });

  final String instructions;
  final Map<String, dynamic> stimulus;
  final Map<String, dynamic> interaction;
  final Map<String, dynamic> correctResponse;
  final Map<String, dynamic> scoring;
  final String accessibilityText;
  final int estimatedMinutes;

  double get maximumPoints => (scoring['max_points'] as num?)?.toDouble() ?? 1;
}

class AnswerChoice {
  const AnswerChoice({
    required this.key,
    required this.text,
    required this.correct,
    required this.rationale,
  });

  factory AnswerChoice.fromJson(Map<String, dynamic> json) => AnswerChoice(
    key: json['key'] as String,
    text: json['text'] as String,
    correct: json['correct'] as bool,
    rationale: json['rationale'] as String,
  );

  final String key;
  final String text;
  final bool correct;
  final String rationale;
}

class StudyQuestion {
  const StudyQuestion({
    required this.id,
    required this.objective,
    required this.topic,
    required this.stem,
    required this.explanation,
    required this.options,
    this.type = StudyQuestionType.singleChoice,
    this.pbq,
    String? stableId,
    this.contentFingerprint = '',
  }) : stableId = stableId ?? id;

  factory StudyQuestion.fromJson(Map<String, dynamic> json) => StudyQuestion(
    id: json['id'] as String,
    objective: json['objective'] as String,
    topic: json['topic'] as String,
    stem: json['stem'] as String,
    explanation: json['explanation'] as String,
    options: (json['options'] as List<dynamic>)
        .map((item) => AnswerChoice.fromJson(item as Map<String, dynamic>))
        .toList(growable: false),
    stableId: json['stable_id'] as String?,
    contentFingerprint: json['fingerprint'] as String? ?? '',
  );

  final String id;

  /// Survives a content rebuild that changes [id]'s sequence number. Progress
  /// history is keyed on this, never on [id] — see `ProgressDatabase`.
  final String stableId;

  /// The question's content hash at load time. A rebuild can rewrite a
  /// question's wording under an unchanged [stableId]; comparing this against
  /// what was stored when the learner answered is how progress history tells
  /// "same question, asked again" from "this stableId now means something
  /// else." Empty when unknown (older callers, test fixtures).
  final String contentFingerprint;
  final String objective;
  final String topic;
  final String stem;
  final String explanation;
  final List<AnswerChoice> options;
  final StudyQuestionType type;
  final PbqPayload? pbq;

  AnswerChoice get correctAnswer =>
      options.firstWhere((option) => option.correct);

  List<AnswerChoice> get correctAnswers =>
      options.where((option) => option.correct).toList(growable: false);

  String get correctAnswerText =>
      correctAnswers.map((option) => option.text).join('; ');

  String get correctResponseSummary {
    if (usesAnswerOptions) {
      return correctAnswers
          .map((option) => '${option.key}. ${option.text}')
          .join('; ');
    }
    final response = pbq!.correctResponse;
    return switch (type) {
      StudyQuestionType.ordering => _strings(
        response['ordered_items'],
      ).join(' > '),
      StudyQuestionType.matching || StudyQuestionType.dragDrop =>
        Map<String, dynamic>.from(response['mapping'] as Map).entries
            .map((entry) => '${entry.key}: ${entry.value}')
            .join('; '),
      StudyQuestionType.chartInterpretation =>
        response['selected_choice'] as String,
      StudyQuestionType.multiPart => Map<String, dynamic>.from(
        response['field_answers'] as Map,
      ).entries.map((entry) => '${entry.key}: ${entry.value}').join('; '),
      StudyQuestionType.hotspotDropdown => _strings(
        response['selected_region_ids'],
      ).join(', '),
      _ => '',
    };
  }

  bool get usesAnswerOptions =>
      type == StudyQuestionType.singleChoice ||
      type == StudyQuestionType.multipleResponse;

  bool get isPbq => !usesAnswerOptions;

  static List<String> _strings(dynamic value) =>
      (value as List).map((item) => item.toString()).toList(growable: false);

  /// The concept this question tests, independent of which wording of it the
  /// bank happens to be showing. Several questions share one factKey: a pack
  /// may phrase the same fact as a symptom, a discrimination, a rejection and
  /// so on. Sampling and progress reporting both key on the concept rather
  /// than the question so that "how much have I covered" means the same thing
  /// in a bank with ten wordings per fact as in one with two.
  String get factKey => '$objective\u0000${topic.trim().toLowerCase()}';
}
