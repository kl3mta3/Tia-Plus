import 'dart:math';

import 'study_question.dart';

class QuestionSampler {
  const QuestionSampler._();

  static List<StudyQuestion> select({
    required List<StudyQuestion> questions,
    required int count,
    required Map<String, double> domainWeights,
    String? domain,
    Random? random,
  }) {
    if (count <= 0 || questions.isEmpty) return const [];
    final rng = random ?? Random();
    final eligible = questions
        .where((question) => domain == null || _domainOf(question) == domain)
        .toList(growable: false);
    if (eligible.isEmpty) return const [];
    final target = min(count, eligible.length);

    final domains = domain == null
        ? domainWeights.keys
              .where((key) => eligible.any((item) => _domainOf(item) == key))
              .toList(growable: false)
        : <String>[domain];
    final effectiveWeights = {
      for (final key in domains)
        key: domain == null ? domainWeights[key] ?? 0 : 1.0,
    };
    final domainCapacities = {
      for (final key in domains)
        key: eligible.where((item) => _domainOf(item) == key).length,
    };
    final domainQuotas = _allocate(target, effectiveWeights, domainCapacities);

    final pbqTarget = target >= 80
        ? 5
        : target >= 40
        ? 3
        : target >= 20
        ? 2
        : 1;
    final pbqCapacities = {
      for (final key in domains)
        key: min(
          domainQuotas[key] ?? 0,
          _factCapacity(
            eligible.where((item) => item.isPbq && _domainOf(item) == key),
          ),
        ),
    };
    final pbqQuotas = _allocate(
      min(pbqTarget, pbqCapacities.values.fold(0, (a, b) => a + b)),
      effectiveWeights,
      pbqCapacities,
    );

    final selected = <StudyQuestion>[];
    final selectedIds = <String>{};
    final usedFacts = <String>{};
    final selectedByDomain = <String, int>{};

    for (final key in domains) {
      final picked = _selectUniqueFacts(
        eligible.where((item) => item.isPbq && _domainOf(item) == key),
        pbqQuotas[key] ?? 0,
        usedFacts,
        rng,
      );
      _addAll(picked, selected, selectedIds, usedFacts);
      selectedByDomain[key] = picked.length;
    }

    for (final key in domains) {
      final wanted = (domainQuotas[key] ?? 0) - (selectedByDomain[key] ?? 0);
      if (wanted <= 0) continue;
      final standard = eligible
          .where((item) => !item.isPbq && _domainOf(item) == key)
          .toList(growable: false);
      final byObjective = <String, List<StudyQuestion>>{};
      for (final question in standard) {
        byObjective.putIfAbsent(question.objective, () => []).add(question);
      }
      final objectiveWeights = {
        for (final entry in byObjective.entries)
          entry.key: entry.value.length.toDouble(),
      };
      final objectiveCapacities = {
        for (final entry in byObjective.entries)
          entry.key: _factCapacity(
            entry.value.where(
              (question) => !usedFacts.contains(_factKey(question)),
            ),
          ),
      };
      final objectiveQuotas = _allocate(
        min(wanted, objectiveCapacities.values.fold(0, (a, b) => a + b)),
        objectiveWeights,
        objectiveCapacities,
      );
      for (final entry in byObjective.entries) {
        final picked = _selectUniqueFacts(
          entry.value,
          objectiveQuotas[entry.key] ?? 0,
          usedFacts,
          rng,
        );
        _addAll(picked, selected, selectedIds, usedFacts);
      }

      var remaining =
          (domainQuotas[key] ?? 0) -
          selected.where((item) => _domainOf(item) == key).length;
      if (remaining > 0) {
        final uniqueFill = _selectUniqueFacts(
          standard.where((item) => !selectedIds.contains(item.id)),
          remaining,
          usedFacts,
          rng,
        );
        _addAll(uniqueFill, selected, selectedIds, usedFacts);
        remaining -= uniqueFill.length;
      }
      if (remaining > 0) {
        final fallback =
            standard.where((item) => !selectedIds.contains(item.id)).toList()
              ..shuffle(rng);
        _addAll(fallback.take(remaining), selected, selectedIds, usedFacts);
      }
    }

    if (selected.length < target) {
      final fallback =
          eligible.where((item) => !selectedIds.contains(item.id)).toList()
            ..shuffle(rng);
      _addAll(
        fallback.take(target - selected.length),
        selected,
        selectedIds,
        usedFacts,
      );
    }

    selected.shuffle(rng);
    return selected
        .take(target)
        .map((question) => _shuffleAnswerOptions(question, rng))
        .toList(growable: false);
  }

  static StudyQuestion _shuffleAnswerOptions(
    StudyQuestion question,
    Random random,
  ) {
    if (!question.usesAnswerOptions || question.options.length < 2) {
      return question;
    }
    final shuffled = question.options.toList()..shuffle(random);
    final relabeled = <AnswerChoice>[
      for (var index = 0; index < shuffled.length; index++)
        AnswerChoice(
          key: String.fromCharCode('A'.codeUnitAt(0) + index),
          text: shuffled[index].text,
          correct: shuffled[index].correct,
          rationale: shuffled[index].rationale,
        ),
    ];
    return StudyQuestion(
      id: question.id,
      stableId: question.stableId,
      contentFingerprint: question.contentFingerprint,
      objective: question.objective,
      topic: question.topic,
      stem: question.stem,
      explanation: question.explanation,
      options: List.unmodifiable(relabeled),
      type: question.type,
      pbq: question.pbq,
    );
  }

  static Map<String, int> _allocate(
    int total,
    Map<String, double> weights,
    Map<String, int> capacities,
  ) {
    final result = {for (final key in weights.keys) key: 0};
    final availableTotal = capacities.values.fold(0, (a, b) => a + b);
    var remaining = min(total, availableTotal);
    if (remaining <= 0) return result;
    final weightTotal = weights.entries
        .where((entry) => (capacities[entry.key] ?? 0) > 0)
        .fold<double>(0, (sum, entry) => sum + max(0, entry.value));
    final effectiveWeightTotal = weightTotal > 0 ? weightTotal : 1.0;
    final ideal = {
      for (final entry in weights.entries)
        entry.key: remaining * max(0, entry.value) / effectiveWeightTotal,
    };

    for (final key in weights.keys) {
      final base = min(capacities[key] ?? 0, ideal[key]!.floor());
      result[key] = base;
      remaining -= base;
    }
    while (remaining > 0) {
      String? best;
      var bestDeficit = double.negativeInfinity;
      for (final key in weights.keys) {
        if ((result[key] ?? 0) >= (capacities[key] ?? 0)) continue;
        final deficit = (ideal[key] ?? 0) - (result[key] ?? 0);
        if (deficit > bestDeficit) {
          best = key;
          bestDeficit = deficit;
        }
      }
      if (best == null) break;
      result[best] = (result[best] ?? 0) + 1;
      remaining--;
    }
    return result;
  }

  static List<StudyQuestion> _selectUniqueFacts(
    Iterable<StudyQuestion> candidates,
    int count,
    Set<String> usedFacts,
    Random random,
  ) {
    if (count <= 0) return const [];
    final variantsByFact = <String, List<StudyQuestion>>{};
    for (final candidate in candidates) {
      final key = _factKey(candidate);
      if (usedFacts.contains(key)) continue;
      variantsByFact.putIfAbsent(key, () => []).add(candidate);
    }
    final facts = variantsByFact.keys.toList()..shuffle(random);
    final selected = <StudyQuestion>[];
    for (final fact in facts.take(count)) {
      final variants = variantsByFact[fact]!;
      selected.add(variants[random.nextInt(variants.length)]);
    }
    return selected;
  }

  static void _addAll(
    Iterable<StudyQuestion> questions,
    List<StudyQuestion> selected,
    Set<String> selectedIds,
    Set<String> usedFacts,
  ) {
    for (final question in questions) {
      if (!selectedIds.add(question.id)) continue;
      selected.add(question);
      usedFacts.add(_factKey(question));
    }
  }

  static int _factCapacity(Iterable<StudyQuestion> questions) =>
      questions.map(_factKey).toSet().length;

  static String _domainOf(StudyQuestion question) =>
      question.objective.split('.').first;

  static String _factKey(StudyQuestion question) => question.factKey;
}
