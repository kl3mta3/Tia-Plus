import 'package:flutter/material.dart';

import '../../core/progress/progress_database.dart';
import '../../core/questions/question_repository.dart';
import '../../widgets/content_frame.dart';

class AttemptsPage extends StatelessWidget {
  const AttemptsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final examCode = QuestionRepository.activeExam?.code;
    return ContentFrame(
      children: [
        Text(
          'Past attempts',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Every practice and simulation attempt you start is recorded here, '
          'whether or not you finished it.',
        ),
        const SizedBox(height: 24),
        if (examCode == null)
          const Text('Choose a product and exam to see your attempts.')
        else
          FutureBuilder<List<AttemptRecord>>(
            future: _load(examCode),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Unable to load attempts: ${snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final attempts = snapshot.data!;
              if (attempts.isEmpty) {
                return const _EmptyState();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final attempt in attempts) ...[
                    _AttemptCard(attempt: attempt),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }

  static Future<List<AttemptRecord>> _load(String examCode) async {
    final progress = await ProgressDatabase.open();
    return progress.recentAttempts(examCode);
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
            const Icon(Icons.history, size: 50),
            const SizedBox(height: 16),
            Text(
              'No attempts yet',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Start a practice session or exam simulation to see it here.',
            ),
          ],
        ),
      ),
    );
  }
}

class _AttemptCard extends StatelessWidget {
  const _AttemptCard({required this.attempt});

  final AttemptRecord attempt;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPractice = attempt.mode == 'practice';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(
              isPractice ? Icons.school_outlined : Icons.timer_outlined,
              size: 32,
              color: scheme.primary,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isPractice ? 'Practice' : 'Simulation',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_formatDateTime(attempt.startedAt)} · '
                    '${attempt.questionStableIds.length} '
                    'question${attempt.questionStableIds.length == 1 ? '' : 's'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            _StatusChip(attempt: attempt),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.attempt});

  final AttemptRecord attempt;

  @override
  Widget build(BuildContext context) {
    if (!attempt.isComplete) {
      return Chip(
        label: const Text('Not completed'),
        avatar: const Icon(Icons.pause_circle_outline, size: 18),
      );
    }
    final percent = attempt.scorePercent!.round();
    final color = percent >= 80
        ? Colors.green.shade700
        : percent >= 60
        ? Colors.orange.shade800
        : Theme.of(context).colorScheme.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          '$percent%',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: color, fontWeight: FontWeight.bold),
        ),
        const Text('score'),
      ],
    );
  }
}

String _formatDateTime(DateTime utc) {
  final local = utc.toLocal();
  final date = '${local.year}-${_pad(local.month)}-${_pad(local.day)}';
  final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '$date, $hour12:${_pad(local.minute)} $period';
}

String _pad(int value) => value.toString().padLeft(2, '0');
