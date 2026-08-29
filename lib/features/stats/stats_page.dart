import 'package:flutter/material.dart';

import '../../core/progress/progress_database.dart';
import '../../core/questions/question_repository.dart';
import '../../core/questions/study_question.dart';
import '../../widgets/content_frame.dart';

class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final examCode = QuestionRepository.activeExam?.code;
    return ContentFrame(
      children: [
        Text(
          'Performance by domain',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'First-attempt accuracy is the number that matters for readiness — '
          'it only counts a question the first time you see it. Lifetime '
          'accuracy also counts retries, so it moves faster but means less '
          'on its own.',
        ),
        const SizedBox(height: 24),
        if (examCode == null)
          const Text('Choose a product and exam to see your stats.')
        else
          FutureBuilder<_StatsData>(
            future: _load(examCode),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Unable to load stats: ${snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final data = snapshot.data!;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _OverallCard(data: data),
                  const SizedBox(height: 20),
                  for (final domain in data.domains) ...[
                    _DomainCard(domain: domain),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }

  static Future<_StatsData> _load(String examCode) async {
    final questions = await QuestionRepository.load();
    final domainInfo = await QuestionRepository.loadDomains();
    final progress = await ProgressDatabase.open();
    final byStableId = progress.allProgress(examCode);

    final byDomainCode = <String, List<StudyQuestion>>{};
    for (final question in questions) {
      byDomainCode
          .putIfAbsent(question.objective.split('.').first, () => [])
          .add(question);
    }

    final domains = <_DomainStats>[];
    for (final info in domainInfo) {
      final code = info.code.split('.').first;
      final inDomain = byDomainCode[code] ?? const [];
      domains.add(_DomainStats.compute(info, inDomain, byStableId));
    }

    return _StatsData(
      overall: _AccuracyStats.aggregate(domains.map((d) => d.accuracy)),
      domains: domains,
    );
  }
}

class _StatsData {
  const _StatsData({required this.overall, required this.domains});

  final _AccuracyStats overall;
  final List<_DomainStats> domains;
}

class _DomainStats {
  const _DomainStats({
    required this.label,
    required this.examWeight,
    required this.conceptsSeen,
    required this.poolSize,
    required this.accuracy,
  });

  final String label;
  final double examWeight;

  /// Distinct concepts the learner has met at least one wording of.
  final int conceptsSeen;

  /// Distinct concepts this domain offers, not distinct questions.
  final int poolSize;
  final _AccuracyStats accuracy;

  factory _DomainStats.compute(
    DomainInfo info,
    List<StudyQuestion> questions,
    Map<String, QuestionProgress> byStableId,
  ) {
    // Accuracy is per question, because each wording is a separate thing the
    // learner either got right or did not. Coverage is per CONCEPT, because
    // "how much of this domain have I seen" should mean the same thing in a
    // bank that phrases each fact ten ways as in one that phrases it twice.
    // Counting stableIds here made a pack with many wordings per fact report
    // a fraction roughly ten times smaller than the learner's real coverage.
    var attempted = 0;
    var firstCorrect = 0;
    var lifetimeSeen = 0;
    var lifetimeCorrect = 0;
    final factsSeen = <String>{};
    final factsAvailable = <String>{};
    for (final question in questions) {
      factsAvailable.add(question.factKey);
      final p = byStableId[question.stableId];
      if (p == null) continue;
      factsSeen.add(question.factKey);
      attempted++;
      if (p.firstAttemptCorrect) firstCorrect++;
      lifetimeSeen += p.timesSeen;
      lifetimeCorrect += p.timesCorrect;
    }
    return _DomainStats(
      label: info.label,
      examWeight: info.examWeight,
      conceptsSeen: factsSeen.length,
      poolSize: factsAvailable.length,
      accuracy: _AccuracyStats(
        attempted: attempted,
        firstAttemptCorrect: firstCorrect,
        lifetimeSeen: lifetimeSeen,
        lifetimeCorrect: lifetimeCorrect,
      ),
    );
  }
}

class _AccuracyStats {
  const _AccuracyStats({
    required this.attempted,
    required this.firstAttemptCorrect,
    required this.lifetimeSeen,
    required this.lifetimeCorrect,
  });

  factory _AccuracyStats.aggregate(Iterable<_AccuracyStats> parts) {
    var attempted = 0;
    var firstCorrect = 0;
    var lifetimeSeen = 0;
    var lifetimeCorrect = 0;
    for (final part in parts) {
      attempted += part.attempted;
      firstCorrect += part.firstAttemptCorrect;
      lifetimeSeen += part.lifetimeSeen;
      lifetimeCorrect += part.lifetimeCorrect;
    }
    return _AccuracyStats(
      attempted: attempted,
      firstAttemptCorrect: firstCorrect,
      lifetimeSeen: lifetimeSeen,
      lifetimeCorrect: lifetimeCorrect,
    );
  }

  final int attempted;
  final int firstAttemptCorrect;
  final int lifetimeSeen;
  final int lifetimeCorrect;

  bool get hasData => attempted > 0;
  double get firstAttemptPercent =>
      attempted == 0 ? 0 : firstAttemptCorrect / attempted * 100;
  double get lifetimePercent =>
      lifetimeSeen == 0 ? 0 : lifetimeCorrect / lifetimeSeen * 100;
}

class _OverallCard extends StatelessWidget {
  const _OverallCard({required this.data});

  final _StatsData data;

  @override
  Widget build(BuildContext context) {
    final overall = data.overall;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Overall', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            if (!overall.hasData)
              const Text('Accuracy will appear after your first attempt.')
            else
              Row(
                children: [
                  Expanded(
                    child: _AccuracyFigure(
                      label: 'First-attempt accuracy',
                      percent: overall.firstAttemptPercent,
                      caption: '${overall.firstAttemptCorrect} of '
                          '${overall.attempted} questions attempted',
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: _AccuracyFigure(
                      label: 'Lifetime accuracy',
                      percent: overall.lifetimePercent,
                      caption: '${overall.lifetimeCorrect} of '
                          '${overall.lifetimeSeen} answers, retries included',
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _DomainCard extends StatelessWidget {
  const _DomainCard({required this.domain});

  final _DomainStats domain;

  @override
  Widget build(BuildContext context) {
    final accuracy = domain.accuracy;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    domain.label,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text('${(domain.examWeight * 100).round()}% of the exam'),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              accuracy.hasData
                  ? '${domain.conceptsSeen} of ${domain.poolSize} topics '
                        'in this domain covered'
                  : 'Accuracy will appear after an attempt in this domain.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (accuracy.hasData) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _AccuracyFigure(
                      label: 'First attempt',
                      percent: accuracy.firstAttemptPercent,
                      caption:
                          '${accuracy.firstAttemptCorrect}/${accuracy.attempted}',
                      compact: true,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _AccuracyFigure(
                      label: 'Lifetime',
                      percent: accuracy.lifetimePercent,
                      caption:
                          '${accuracy.lifetimeCorrect}/${accuracy.lifetimeSeen}',
                      compact: true,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AccuracyFigure extends StatelessWidget {
  const _AccuracyFigure({
    required this.label,
    required this.percent,
    required this.caption,
    this.compact = false,
  });

  final String label;
  final double percent;
  final String caption;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = percent >= 80
        ? Colors.green.shade700
        : percent >= 60
        ? Colors.orange.shade800
        : scheme.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 2),
        Text(
          '${percent.round()}%',
          style:
              (compact
                      ? Theme.of(context).textTheme.headlineSmall
                      : Theme.of(context).textTheme.displaySmall)
                  ?.copyWith(color: color, fontWeight: FontWeight.bold),
        ),
        Text(caption, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
