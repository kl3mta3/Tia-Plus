import 'package:flutter/material.dart';

import '../../core/progress/progress_database.dart';
import '../../core/questions/question_repository.dart';
import '../../core/questions/study_question.dart';
import '../../widgets/content_frame.dart';
import '../../widgets/speak_button.dart';

class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final examCode = QuestionRepository.activeExam?.code;
    return ContentFrame(
      children: [
        Text(
          'Review missed questions',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Review questions missed on the first attempt, including the correct response and explanation.',
        ),
        const SizedBox(height: 24),
        if (examCode == null)
          const Text('Choose a product and exam to review missed questions.')
        else
          FutureBuilder<List<StudyQuestion>>(
            future: _load(examCode),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Unable to load review: ${snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final missed = snapshot.data!;
              if (missed.isEmpty) return const _EmptyState();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${missed.length} question${missed.length == 1 ? '' : 's'} to review',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  for (final question in missed) ...[
                    _ReviewCard(question: question),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }

  static Future<List<StudyQuestion>> _load(String examCode) async {
    final questions = await QuestionRepository.load();
    final progress = await ProgressDatabase.open();
    final missedIds = progress.missedStableIds(examCode);
    return questions
        .where((question) => missedIds.contains(question.stableId))
        .toList(growable: false);
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.question});

  final StudyQuestion question;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Objective ${question.objective} · ${question.topic}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 10),
            SpeakableText(
              speechId: '${question.id}-review-stem',
              text: question.stem,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            SpeakableText(
              speechId: '${question.id}-review-answer',
              text: 'Correct response: ${question.correctResponseSummary}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            SpeakableText(
              speechId: '${question.id}-review-explanation',
              text: question.explanation,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        child: Column(
          children: [
            const Icon(Icons.fact_check_outlined, size: 50),
            const SizedBox(height: 16),
            Text(
              'Nothing to review yet',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text('Missed questions will be collected here.'),
          ],
        ),
      ),
    );
  }
}
