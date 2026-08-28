import 'package:flutter/material.dart';

import '../../core/questions/question_repository.dart';
import '../../core/questions/study_question.dart';
import 'flashcard_export_service.dart';
import '../../widgets/app_background.dart';

class FlashcardPage extends StatefulWidget {
  const FlashcardPage({super.key});

  @override
  State<FlashcardPage> createState() => _FlashcardPageState();
}

class _FlashcardPageState extends State<FlashcardPage> {
  late final Future<List<StudyQuestion>> _cards;
  int _index = 0;
  bool _showAnswer = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _cards = QuestionRepository.balancedFlashcards(24);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Flashcards'),
        actions: [
          PopupMenuButton<FlashcardExportFormat>(
            enabled: !_exporting,
            tooltip: 'Download flashcards',
            onSelected: _export,
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: FlashcardExportFormat.html,
                child: Text('Download HTML'),
              ),
              PopupMenuItem(
                value: FlashcardExportFormat.pdf,
                child: Text('Download PDF'),
              ),
              PopupMenuItem(
                value: FlashcardExportFormat.powerPoint,
                child: Text('Download PowerPoint'),
              ),
            ],
            icon: _exporting
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: AppBackground(
        child: FutureBuilder<List<StudyQuestion>>(
          future: _cards,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text('Unable to load flashcards: ${snapshot.error}'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final cards = snapshot.data!;
            final card = cards[_index];
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    'Card ${_index + 1} of ${cards.length}, Objective ${card.objective}',
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: SizedBox.expand(
                          child: Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () =>
                                  setState(() => _showAnswer = !_showAnswer),
                              child: Padding(
                                padding: const EdgeInsets.all(36),
                                child: _FlashcardFace(
                                  card: card,
                                  showAnswer: _showAnswer,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.filledTonal(
                        tooltip: 'Previous card',
                        onPressed: _index == 0 ? null : () => _move(-1),
                        icon: const Icon(Icons.arrow_back),
                      ),
                      const SizedBox(width: 20),
                      FilledButton.icon(
                        onPressed: () =>
                            setState(() => _showAnswer = !_showAnswer),
                        icon: const Icon(Icons.flip),
                        label: const Text('Flip card'),
                      ),
                      const SizedBox(width: 20),
                      IconButton.filledTonal(
                        tooltip: 'Next card',
                        onPressed: _index == cards.length - 1
                            ? null
                            : () => _move(1),
                        icon: const Icon(Icons.arrow_forward),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _move(int amount) => setState(() {
    _index += amount;
    _showAnswer = false;
  });

  Future<void> _export(FlashcardExportFormat format) async {
    setState(() => _exporting = true);
    try {
      final path = await FlashcardExportService.saveWithDialog(
        await _cards,
        format,
      );
      // Cancelling the dialog is not a failure — just stop quietly.
      if (path == null) return;
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Saved to $path')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Export failed: $error')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

class _FlashcardFace extends StatelessWidget {
  const _FlashcardFace({required this.card, required this.showAnswer});

  final StudyQuestion card;
  final bool showAnswer;

  @override
  Widget build(BuildContext context) {
    final contentLength = showAnswer
        ? card.correctAnswerText.length + card.explanation.length
        : card.stem.length +
              card.options.fold<int>(
                0,
                (total, option) => total + option.text.length,
              );
    final questionSize = contentLength > 650
        ? 15.0
        : contentLength > 450
        ? 17.0
        : contentLength > 280
        ? 19.0
        : 23.0;
    final optionSize = contentLength > 650
        ? 12.0
        : contentLength > 450
        ? 14.0
        : 16.0;

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 640,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(showAnswer ? Icons.lightbulb : Icons.help_outline, size: 42),
              const SizedBox(height: 18),
              Text(
                showAnswer ? card.correctAnswerText : card.stem,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontSize: questionSize),
              ),
              if (!showAnswer) ...[
                const SizedBox(height: 22),
                for (final option in card.options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 30,
                          child: Text(
                            '${option.key}.',
                            style: TextStyle(
                              fontSize: optionSize,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            option.text,
                            style: TextStyle(fontSize: optionSize),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (showAnswer) ...[
                const SizedBox(height: 18),
                Text(
                  card.explanation,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: optionSize),
                ),
              ],
              const SizedBox(height: 18),
              Text(
                showAnswer
                    ? 'Tap to see the question'
                    : 'Tap to reveal the answer',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
