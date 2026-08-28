enum ExamKind { practice, simulation }

class ExamConfig {
  const ExamConfig({
    required this.kind,
    required this.questionCount,
    required this.showFeedback,
    required this.durationMinutes,
    this.domain,
  });

  final ExamKind kind;
  final int questionCount;
  final bool showFeedback;
  final int durationMinutes;
  final String? domain;

  String get title =>
      kind == ExamKind.practice ? 'Practice Mode' : 'Exam Simulation';
  bool get timed => kind == ExamKind.simulation;
}
