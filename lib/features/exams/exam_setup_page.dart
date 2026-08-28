import 'package:flutter/material.dart';

import '../../core/products/certification_product.dart';
import '../../core/questions/question_repository.dart';
import '../../widgets/content_frame.dart';
import 'exam_config.dart';
import 'exam_session_page.dart';

/// Exam maximums actually in effect: the pack's own `pack_meta` when it has
/// one, falling back to the compiled-in `ExamDefinition` default otherwise —
/// see `QuestionRepository.loadPackMeta`.
class _ExamLimits {
  const _ExamLimits({required this.maxQuestions, required this.durationMinutes});

  final int maxQuestions;
  final int durationMinutes;

  static Future<_ExamLimits> resolve(ExamDefinition? exam) async {
    if (exam == null) {
      return const _ExamLimits(maxQuestions: 90, durationMinutes: 90);
    }
    final meta = await QuestionRepository.loadPackMeta();
    return _ExamLimits(
      maxQuestions:
          int.tryParse(meta['max_exam_questions'] ?? '') ?? exam.maxQuestions,
      durationMinutes:
          int.tryParse(meta['duration_minutes'] ?? '') ?? exam.durationMinutes,
    );
  }
}

class ExamSetupPage extends StatelessWidget {
  const ExamSetupPage({super.key});

  @override
  Widget build(BuildContext context) {
    final exam = QuestionRepository.activeExam;
    return FutureBuilder<_ExamLimits>(
      // While this resolves (first frame only — loadPackMeta caches), fall
      // back to the compiled-in default rather than a loading spinner: it is
      // what every pack's pack_meta already agrees with today, so there is
      // nothing meaningfully wrong to show in the meantime.
      future: _ExamLimits.resolve(exam),
      builder: (context, snapshot) =>
          _content(context, snapshot.data ?? _ExamLimits(
            maxQuestions: exam?.maxQuestions ?? 90,
            durationMinutes: exam?.durationMinutes ?? 90,
          )),
    );
  }

  Widget _content(BuildContext context, _ExamLimits limits) {
    final durationMinutes = limits.durationMinutes;
    return ContentFrame(
      children: [
        Text(
          'Choose your exam',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text('Configure an exam, then start when you are ready.'),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = constraints.maxWidth < 720
                ? constraints.maxWidth
                : (constraints.maxWidth - 18) / 2;
            return Wrap(
              spacing: 18,
              runSpacing: 18,
              children: [
                _ExamCard(
                  width: cardWidth,
                  title: 'Practice Mode',
                  subtitle: 'No timer',
                  icon: Icons.self_improvement,
                  description: 'Work at your own pace, pause at any time, and choose whether answers appear immediately.',
                  features: [
                    'Configurable length',
                    'Optional feedback',
                    'Pause and resume',
                  ],
                  onStart: () => _configure(context, ExamKind.practice, limits),
                ),
                _ExamCard(
                  width: cardWidth,
                  title: 'Exam Simulation',
                  subtitle: 'Realistic exam conditions',
                  icon: Icons.timer_outlined,
                  description: 'Use realistic timing and question selection to measure your current readiness.',
                  features: [
                    '$durationMinutes minute limit',
                    'Realistic coverage',
                    'Review after submission',
                  ],
                  onStart: () => _configure(context, ExamKind.simulation, limits),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _configure(
    BuildContext context,
    ExamKind kind,
    _ExamLimits limits,
  ) async {
    final config = await showDialog<ExamConfig>(
      context: context,
      builder: (context) => _ExamOptionsDialog(
        kind: kind,
        maxQuestions: limits.maxQuestions,
        durationMinutes: limits.durationMinutes,
      ),
    );
    if (config == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ExamSessionPage(config: config)),
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({
    required this.width,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.description,
    required this.features,
    required this.onStart,
  });

  final double width;
  final String title;
  final String subtitle;
  final IconData icon;
  final String description;
  final List<String> features;
  final VoidCallback onStart;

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
              Text(subtitle, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 12),
              Text(description),
              const SizedBox(height: 12),
              for (final feature in features)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_outline, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(feature)),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: onStart,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Start'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExamOptionsDialog extends StatefulWidget {
  const _ExamOptionsDialog({
    required this.kind,
    required this.maxQuestions,
    required this.durationMinutes,
  });

  final ExamKind kind;
  final int maxQuestions;
  final int durationMinutes;

  @override
  State<_ExamOptionsDialog> createState() => _ExamOptionsDialogState();
}

class _ExamOptionsDialogState extends State<_ExamOptionsDialog> {
  int _questionCount = 30;
  bool _showFeedback = true;

  @override
  Widget build(BuildContext context) {
    final practice = widget.kind == ExamKind.practice;
    final count = practice ? _questionCount : widget.maxQuestions;
    return AlertDialog(
      title: Text(practice ? 'Practice options' : 'Exam simulation'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              practice
                  ? 'Questions: $_questionCount'
                  : 'Questions: up to ${widget.maxQuestions}',
            ),
            if (practice)
              Slider(
                value: _questionCount.toDouble(),
                min: 10,
                max: widget.maxQuestions.toDouble(),
                divisions: widget.maxQuestions - 10,
                label: '$_questionCount',
                onChanged: (value) =>
                    setState(() => _questionCount = value.round()),
              ),
            if (practice)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show feedback after each answer'),
                value: _showFeedback,
                onChanged: (value) => setState(() => _showFeedback = value),
              ),
            if (!practice)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.timer_outlined),
                title: Text('${widget.durationMinutes} minute timer'),
                subtitle: const Text('Feedback appears after submission'),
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
              kind: widget.kind,
              questionCount: count,
              showFeedback: practice && _showFeedback,
              durationMinutes: widget.durationMinutes,
            ),
          ),
          child: const Text('Begin'),
        ),
      ],
    );
  }
}
