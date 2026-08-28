import 'package:flutter/material.dart';

import '../../core/questions/question_repository.dart';
import '../../widgets/content_frame.dart';
import '../exams/exam_config.dart';
import '../exams/exam_session_page.dart';
import 'flashcard_page.dart';

class StudyModePage extends StatelessWidget {
  const StudyModePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ContentFrame(
      children: [
        Text(
          'Choose your study mode',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text('Target weak areas or review concepts with flashcards.'),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth < 720
                ? constraints.maxWidth
                : (constraints.maxWidth - 18) / 2;
            return Wrap(
              spacing: 18,
              runSpacing: 18,
              children: [
                _StudyCard(
                  width: width,
                  icon: Icons.center_focus_strong,
                  title: 'Focused Study',
                  description: 'Build a practice session around objectives and areas that need more attention.',
                  action: 'Start',
                  onPressed: () => _startFocusedStudy(context),
                ),
                _StudyCard(
                  width: width,
                  icon: Icons.style_outlined,
                  title: 'Flashcards',
                  description: 'Review missed questions first. When no missed history exists, cards are balanced across all domains.',
                  action: 'Open flashcards',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FlashcardPage(),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _startFocusedStudy(BuildContext context) async {
    final domains = await QuestionRepository.loadDomains();
    if (!context.mounted) return;
    int count = 20;
    String? domain;
    final selected = await showDialog<ExamConfig>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Focused study options'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Questions: $count'),
                Slider(
                  value: count.toDouble(),
                  min: 10,
                  max: 50,
                  divisions: 4,
                  label: '$count',
                  onChanged: (value) =>
                      setDialogState(() => count = value.round()),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: domain,
                  decoration: const InputDecoration(labelText: 'Domain'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('All domains'),
                    ),
                    for (final item in domains)
                      DropdownMenuItem(
                        value: item.code.split('.').first,
                        child: Text(item.label),
                      ),
                  ],
                  onChanged: (value) => setDialogState(() => domain = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                ExamConfig(
                  kind: ExamKind.practice,
                  questionCount: count,
                  showFeedback: true,
                  durationMinutes:
                      QuestionRepository.activeExam?.durationMinutes ?? 90,
                  domain: domain,
                ),
              ),
              child: const Text('Begin'),
            ),
          ],
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExamSessionPage(config: selected),
      ),
    );
  }
}

class _StudyCard extends StatelessWidget {
  const _StudyCard({
    required this.width,
    required this.icon,
    required this.title,
    required this.description,
    required this.action,
    required this.onPressed,
  });

  final double width;
  final IconData icon;
  final String title;
  final String description;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 34),
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(description),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(onPressed: onPressed, child: Text(action)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
