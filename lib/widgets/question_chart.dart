import 'dart:math';

import 'package:flutter/material.dart';

class QuestionChart extends StatelessWidget {
  const QuestionChart({super.key, required this.chart});

  final Map<String, dynamic> chart;

  static const supportedTypes = <String>{
    'attempt_table',
    'bar',
    'beep_table',
    'burndown',
    'burnup',
    'capacity_table',
    'comparison_table',
    'control',
    'crack_table',
    'decision_tree',
    'earned_value',
    'funnel',
    'gauge',
    'heatmap',
    'histogram',
    'line',
    'log_table',
    'matrix_table',
    'milestone',
    'network',
    'packet_table',
    'pareto',
    'pie',
    'port_table',
    'priority_table',
    'profile_table',
    'record_table',
    'risk_table',
    'rule_table',
    'run',
    'scatter',
    'signal_table',
    'spec_table',
    'subnet_table',
    'table',
    'threshold_table',
    'timeline',
    'trace_table',
    'validation_table',
    'velocity',
    'wattage_table',
    'wiremap',
  };

  static const _tableTypes = <String>{
    'attempt_table',
    'beep_table',
    'capacity_table',
    'comparison_table',
    'crack_table',
    'log_table',
    'matrix_table',
    'packet_table',
    'port_table',
    'priority_table',
    'profile_table',
    'record_table',
    'risk_table',
    'rule_table',
    'signal_table',
    'spec_table',
    'subnet_table',
    'table',
    'threshold_table',
    'trace_table',
    'validation_table',
    'wattage_table',
  };

  @override
  Widget build(BuildContext context) {
    final type = chart['type']?.toString() ?? 'data';
    final isTable = _tableTypes.contains(type);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_label(type), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 14),
            KeyedSubtree(
              key: Key('chart-visual-$type'),
              child: _visual(context, type),
            ),
            if (!isTable) ...[
              const SizedBox(height: 14),
              const Divider(),
              Text('Chart data', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              _StructuredTable(data: _withoutType(chart)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _visual(BuildContext context, String type) {
    if (!supportedTypes.contains(type)) {
      return _UnsupportedChart(type: type, data: _withoutType(chart));
    }

    return switch (type) {
      'bar' => _ColumnChart(values: _numericValues(chart)),
      'histogram' => _ColumnChart(
        values: _numericMap(chart['bins']),
        joined: true,
      ),
      'pareto' => _ParetoChart(values: _numericMap(chart['categories'])),
      'pie' => _PieChart(values: _numericValues(chart)),
      'funnel' => _FunnelChart(values: _numericValues(chart)),
      'gauge' || 'earned_value' => _MetricBars(values: _numericValues(chart)),
      'line' ||
      'burndown' ||
      'burnup' ||
      'control' ||
      'run' ||
      'velocity' ||
      'milestone' => _lineVisual(context),
      'scatter' => _scatterVisual(),
      'decision_tree' => _DecisionTree(data: _withoutType(chart)),
      'network' => _NetworkPaths(paths: chart['paths']),
      'timeline' => _Timeline(values: _numericValues(chart)),
      'heatmap' => _Heatmap(description: chart['coverage']?.toString()),
      'wiremap' => _Wiremap(
        expected: _strings(chart['expected']),
        observed: _strings(chart['observed']),
      ),
      _ => _StructuredTable(data: _withoutType(chart)),
    };
  }

  Widget _lineVisual(BuildContext context) {
    final extracted = _extractSeries(chart);
    if (extracted.series.isEmpty) {
      final metrics = _numericValues(chart);
      return metrics.isEmpty
          ? _StructuredTable(data: _withoutType(chart))
          : _MetricBars(values: metrics);
    }
    return _SeriesChart(
      series: extracted.series,
      xLabels: extracted.xLabels,
      references: _referenceValues(chart),
    );
  }

  Widget _scatterVisual() {
    final rawPoints = chart['points'];
    if (rawPoints is List) {
      final points = <Offset>[];
      for (final raw in rawPoints) {
        if (raw is List && raw.length >= 2 && raw[0] is num && raw[1] is num) {
          points.add(
            Offset((raw[0] as num).toDouble(), (raw[1] as num).toDouble()),
          );
        }
      }
      if (points.isNotEmpty) {
        return _ScatterChart(
          points: points,
          xLabel: chart['x_label']?.toString(),
          yLabel: chart['y_label']?.toString(),
        );
      }
    }
    return _StructuredTable(data: _withoutType(chart));
  }

  static Map<String, dynamic> _withoutType(Map<String, dynamic> source) => {
    for (final entry in source.entries)
      if (entry.key != 'type') entry.key: entry.value,
  };

  static Map<String, double> _numericValues(Map source) {
    final nested = source.entries
        .where((entry) => entry.key != 'type' && entry.value is Map)
        .map((entry) => _numericMap(entry.value))
        .firstWhere((values) => values.isNotEmpty, orElse: () => const {});
    if (nested.isNotEmpty) return nested;
    return {
      for (final entry in source.entries)
        if (entry.key != 'type' && entry.value is num)
          entry.key.toString(): (entry.value as num).toDouble(),
    };
  }

  static Map<String, double> _numericMap(dynamic source) {
    if (source is! Map) return const {};
    return {
      for (final entry in source.entries)
        if (entry.value is num)
          entry.key.toString(): (entry.value as num).toDouble(),
    };
  }

  static _SeriesData _extractSeries(Map<String, dynamic> source) {
    const axisKeys = {
      'type',
      'x',
      'weeks',
      'hours',
      'days',
      'cycles',
      'scans',
      'packets',
      'time',
      'minutes',
      'months',
      'sprints',
      'quarters',
      'batches',
    };
    const referenceKeys = {'threshold', 'center', 'lcl', 'ucl', 'change_at'};

    List<String> xLabels = const [];
    for (final key in axisKeys) {
      final value = source[key];
      if (key != 'type' && value is List) {
        xLabels = value.map((item) => item.toString()).toList();
        break;
      }
    }

    final series = <String, List<double>>{};
    final nested = source['series'];
    if (nested is Map) {
      for (final entry in nested.entries) {
        final values = _numberList(entry.value);
        if (values != null) series[entry.key.toString()] = values;
      }
    }
    for (final entry in source.entries) {
      if (axisKeys.contains(entry.key) || referenceKeys.contains(entry.key)) {
        continue;
      }
      final values = _numberList(entry.value);
      if (values != null) series[entry.key] = values;
    }
    return _SeriesData(series, xLabels);
  }

  static Map<String, double> _referenceValues(Map<String, dynamic> source) => {
    for (final key in const ['threshold', 'center', 'lcl', 'ucl'])
      if (source[key] is num) key: (source[key] as num).toDouble(),
  };

  static List<double>? _numberList(dynamic value) {
    if (value is! List ||
        value.isEmpty ||
        !value.every((item) => item is num)) {
      return null;
    }
    return value.map((item) => (item as num).toDouble()).toList();
  }

  static List<String> _strings(dynamic value) =>
      value is List ? value.map((item) => item.toString()).toList() : const [];

  static String _label(String value) => value
      .split('_')
      .map(
        (part) => part.isEmpty
            ? part
            : '${part[0].toUpperCase()}${part.substring(1)}',
      )
      .join(' ');
}

class _SeriesData {
  const _SeriesData(this.series, this.xLabels);

  final Map<String, List<double>> series;
  final List<String> xLabels;
}

class _ColumnChart extends StatelessWidget {
  const _ColumnChart({required this.values, this.joined = false});

  final Map<String, double> values;
  final bool joined;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const Text('No numeric chart values supplied.');
    return SizedBox(
      height: 230,
      child: CustomPaint(
        painter: _ColumnPainter(
          values: values,
          color: Theme.of(context).colorScheme.primary,
          gridColor: Theme.of(context).colorScheme.outlineVariant,
          textColor: Theme.of(context).colorScheme.onSurface,
          joined: joined,
        ),
      ),
    );
  }
}

class _ColumnPainter extends CustomPainter {
  const _ColumnPainter({
    required this.values,
    required this.color,
    required this.gridColor,
    required this.textColor,
    required this.joined,
  });

  final Map<String, double> values;
  final Color color;
  final Color gridColor;
  final Color textColor;
  final bool joined;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 18.0;
    const bottom = 48.0;
    final plotHeight = size.height - top - bottom;
    final maximum = max(1.0, values.values.reduce(max));
    final grid = Paint()..color = gridColor;
    for (var line = 0; line <= 4; line++) {
      final y = top + plotHeight * line / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final slot = size.width / values.length;
    final gap = joined ? 2.0 : min(14.0, slot * 0.25);
    var index = 0;
    for (final entry in values.entries) {
      final barHeight = plotHeight * entry.value / maximum;
      final left = slot * index + gap / 2;
      final rect = Rect.fromLTWH(
        left,
        top + plotHeight - barHeight,
        max(2, slot - gap),
        barHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()..color = color,
      );
      _paintText(
        canvas,
        _number(entry.value),
        Offset(slot * (index + 0.5), max(0, rect.top - 16)),
        textColor,
        center: true,
      );
      _paintText(
        canvas,
        QuestionChart._label(entry.key),
        Offset(slot * (index + 0.5), size.height - 34),
        textColor,
        center: true,
        maxWidth: max(24, slot - 4),
      );
      index++;
    }
  }

  @override
  bool shouldRepaint(covariant _ColumnPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.textColor != textColor ||
      oldDelegate.joined != joined;
}

class _MetricBars extends StatelessWidget {
  const _MetricBars({required this.values});

  final Map<String, double> values;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const Text('No numeric chart values supplied.');
    final maximum = max(
      1.0,
      values.values.map((value) => value.abs()).reduce(max),
    );
    return Column(
      children: [
        for (final entry in values.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 180,
                  child: Text(QuestionChart._label(entry.key)),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      minHeight: 20,
                      value: entry.value.abs() / maximum,
                    ),
                  ),
                ),
                SizedBox(
                  width: 76,
                  child: Text(_number(entry.value), textAlign: TextAlign.end),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SeriesChart extends StatelessWidget {
  const _SeriesChart({
    required this.series,
    required this.xLabels,
    required this.references,
  });

  final Map<String, List<double>> series;
  final List<String> xLabels;
  final Map<String, double> references;

  @override
  Widget build(BuildContext context) {
    final colors = _palette(Theme.of(context).colorScheme);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            for (final entry in series.entries.indexed)
              _LegendItem(
                color: colors[entry.$1 % colors.length],
                label: QuestionChart._label(entry.$2.key),
              ),
            for (final entry in references.entries)
              _LegendItem(
                color: Theme.of(context).colorScheme.error,
                label:
                    '${QuestionChart._label(entry.key)} ${_number(entry.value)}',
              ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 220,
          child: CustomPaint(
            painter: _SeriesPainter(
              series: series.values.toList(),
              references: references.values.toList(),
              colors: colors,
              gridColor: Theme.of(context).colorScheme.outlineVariant,
              referenceColor: Theme.of(context).colorScheme.error,
              textColor: Theme.of(context).colorScheme.onSurface,
              xLabels: xLabels,
            ),
          ),
        ),
      ],
    );
  }
}

class _SeriesPainter extends CustomPainter {
  const _SeriesPainter({
    required this.series,
    required this.references,
    required this.colors,
    required this.gridColor,
    required this.referenceColor,
    required this.textColor,
    required this.xLabels,
  });

  final List<List<double>> series;
  final List<double> references;
  final List<Color> colors;
  final Color gridColor;
  final Color referenceColor;
  final Color textColor;
  final List<String> xLabels;

  @override
  void paint(Canvas canvas, Size size) {
    const bottom = 26.0;
    const top = 8.0;
    final plotHeight = size.height - top - bottom;
    final all = [...series.expand((values) => values), ...references];
    final minimum = min(0.0, all.reduce(min));
    final maximum = max(1.0, all.reduce(max));
    final range = max(1.0, maximum - minimum);
    final longest = series.map((values) => values.length).reduce(max);

    for (var line = 0; line <= 4; line++) {
      final y = top + plotHeight * line / 4;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()..color = gridColor,
      );
    }

    for (final reference in references) {
      final y = top + plotHeight - ((reference - minimum) / range * plotHeight);
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = referenceColor
          ..strokeWidth = 2,
      );
    }

    for (final indexed in series.indexed) {
      final values = indexed.$2;
      if (values.isEmpty) continue;
      final path = Path();
      for (var index = 0; index < values.length; index++) {
        final x = longest <= 1
            ? size.width / 2
            : size.width * index / (longest - 1);
        final y =
            top + plotHeight - ((values[index] - minimum) / range * plotHeight);
        if (index == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        canvas.drawCircle(
          Offset(x, y),
          3.5,
          Paint()..color = colors[indexed.$1 % colors.length],
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[indexed.$1 % colors.length]
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    if (xLabels.isNotEmpty) {
      final indexes = xLabels.length <= 6
          ? List.generate(xLabels.length, (index) => index)
          : [0, xLabels.length ~/ 2, xLabels.length - 1];
      for (final index in indexes) {
        final x = xLabels.length <= 1
            ? size.width / 2
            : size.width * index / (xLabels.length - 1);
        _paintText(
          canvas,
          xLabels[index],
          Offset(x, size.height - 18),
          textColor,
          center: true,
          maxWidth: 80,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SeriesPainter oldDelegate) =>
      oldDelegate.series != series ||
      oldDelegate.references != references ||
      oldDelegate.colors != colors ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.referenceColor != referenceColor ||
      oldDelegate.textColor != textColor ||
      oldDelegate.xLabels != xLabels;
}

class _ParetoChart extends StatelessWidget {
  const _ParetoChart({required this.values});

  final Map<String, double> values;

  @override
  Widget build(BuildContext context) {
    final sorted = values.entries.toList()
      ..sort((first, second) => second.value.compareTo(first.value));
    return _ColumnChart(values: Map.fromEntries(sorted));
  }
}

class _PieChart extends StatelessWidget {
  const _PieChart({required this.values});

  final Map<String, double> values;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const Text('No numeric chart values supplied.');
    final colors = _palette(Theme.of(context).colorScheme);
    return Row(
      children: [
        SizedBox.square(
          dimension: 190,
          child: CustomPaint(
            painter: _PiePainter(values.values.toList(), colors),
          ),
        ),
        const SizedBox(width: 22),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final entry in values.entries.indexed)
                _LegendItem(
                  color: colors[entry.$1 % colors.length],
                  label:
                      '${QuestionChart._label(entry.$2.key)}: ${_number(entry.$2.value)}',
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PiePainter extends CustomPainter {
  const _PiePainter(this.values, this.colors);

  final List<double> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (sum, value) => sum + value.abs());
    var start = -pi / 2;
    final rect = Offset.zero & size;
    for (final entry in values.indexed) {
      final sweep = total == 0 ? 0.0 : entry.$2.abs() / total * pi * 2;
      canvas.drawArc(
        rect.deflate(8),
        start,
        sweep,
        true,
        Paint()..color = colors[entry.$1 % colors.length],
      );
      start += sweep;
    }
    canvas.drawCircle(
      size.center(Offset.zero),
      size.shortestSide * 0.22,
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );
  }

  @override
  bool shouldRepaint(covariant _PiePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.colors != colors;
}

class _FunnelChart extends StatelessWidget {
  const _FunnelChart({required this.values});

  final Map<String, double> values;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const Text('No numeric chart values supplied.');
    final maximum = max(1.0, values.values.reduce(max));
    return Column(
      children: [
        for (final entry in values.entries)
          FractionallySizedBox(
            widthFactor: max(0.18, entry.value / maximum),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${QuestionChart._label(entry.key)}: ${_number(entry.value)}',
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}

class _ScatterChart extends StatelessWidget {
  const _ScatterChart({required this.points, this.xLabel, this.yLabel});

  final List<Offset> points;
  final String? xLabel;
  final String? yLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 220,
          child: CustomPaint(
            painter: _ScatterPainter(
              points: points,
              color: Theme.of(context).colorScheme.primary,
              gridColor: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        if (xLabel != null) Text(QuestionChart._label(xLabel!)),
        if (yLabel != null) Text('Vertical: ${QuestionChart._label(yLabel!)}'),
      ],
    );
  }
}

class _ScatterPainter extends CustomPainter {
  const _ScatterPainter({
    required this.points,
    required this.color,
    required this.gridColor,
  });

  final List<Offset> points;
  final Color color;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final minX = points.map((point) => point.dx).reduce(min);
    final maxX = points.map((point) => point.dx).reduce(max);
    final minY = points.map((point) => point.dy).reduce(min);
    final maxY = points.map((point) => point.dy).reduce(max);
    for (var line = 0; line <= 4; line++) {
      final y = size.height * line / 4;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()..color = gridColor,
      );
    }
    for (final point in points) {
      final x =
          (point.dx - minX) / max(1, maxX - minX) * (size.width - 24) + 12;
      final y =
          size.height -
          ((point.dy - minY) / max(1, maxY - minY) * (size.height - 24) + 12);
      canvas.drawCircle(Offset(x, y), 6, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _ScatterPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor;
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.values});

  final Map<String, double> values;

  @override
  Widget build(BuildContext context) {
    final entries = values.entries.toList();
    return Row(
      children: [
        for (final entry in entries.indexed) ...[
          Expanded(
            child: Column(
              children: [
                CircleAvatar(child: Text(_number(entry.$2.value))),
                const SizedBox(height: 6),
                Text(
                  QuestionChart._label(entry.$2.key),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          if (entry.$1 < entries.length - 1)
            Expanded(
              child: Divider(color: Theme.of(context).colorScheme.primary),
            ),
        ],
      ],
    );
  }
}

class _DecisionTree extends StatelessWidget {
  const _DecisionTree({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const CircleAvatar(child: Icon(Icons.call_split)),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final branch in data.entries)
              Expanded(
                child: Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Text(
                          QuestionChart._label(branch.key),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const Divider(),
                        for (final outcome
                            in branch.value is List
                                ? branch.value as List
                                : [branch.value])
                          Text(
                            _formatValue(outcome),
                            textAlign: TextAlign.center,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _NetworkPaths extends StatelessWidget {
  const _NetworkPaths({required this.paths});

  final dynamic paths;

  @override
  Widget build(BuildContext context) {
    if (paths is! List) return _StructuredTable(data: {'paths': paths});
    return Column(
      children: [
        for (final raw in paths as List)
          if (raw is Map)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        for (final node
                            in raw['id'].toString().split('').indexed) ...[
                          CircleAvatar(radius: 16, child: Text(node.$2)),
                          if (node.$1 < raw['id'].toString().length - 1)
                            const Expanded(child: Divider()),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Text('${raw['duration']} duration'),
                ],
              ),
            ),
      ],
    );
  }
}

class _Heatmap extends StatelessWidget {
  const _Heatmap({this.description});

  final String? description;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 180,
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
            ),
            itemCount: 16,
            itemBuilder: (context, index) => ColoredBox(
              color: index == 11 && description?.contains('except') == true
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: 8),
          Text(QuestionChart._label(description!)),
        ],
      ],
    );
  }
}

class _Wiremap extends StatelessWidget {
  const _Wiremap({required this.expected, required this.observed});

  final List<String> expected;
  final List<String> observed;

  @override
  Widget build(BuildContext context) {
    final length = min(expected.length, observed.length);
    return Table(
      border: TableBorder.all(
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
      children: [
        const TableRow(
          children: [
            _TableCell(text: 'Pin'),
            _TableCell(text: 'Expected'),
            _TableCell(text: 'Observed'),
          ],
        ),
        for (var index = 0; index < length; index++)
          TableRow(
            decoration: BoxDecoration(
              color: expected[index] == observed[index]
                  ? null
                  : Theme.of(context).colorScheme.errorContainer,
            ),
            children: [
              _TableCell(text: '${index + 1}'),
              _TableCell(text: expected[index]),
              _TableCell(text: observed[index]),
            ],
          ),
      ],
    );
  }
}

class _StructuredTable extends StatelessWidget {
  const _StructuredTable({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final rows = <MapEntry<String, String>>[];
    for (final entry in data.entries) {
      _flatten(QuestionChart._label(entry.key), entry.value, rows);
    }
    if (rows.isEmpty) return const Text('No display data supplied.');
    return Table(
      border: TableBorder.all(
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
      columnWidths: const {0: FlexColumnWidth(1), 1: FlexColumnWidth(2)},
      children: [
        for (final row in rows)
          TableRow(
            children: [
              _TableCell(text: row.key, bold: true),
              _TableCell(text: row.value),
            ],
          ),
      ],
    );
  }

  static void _flatten(
    String label,
    dynamic value,
    List<MapEntry<String, String>> rows,
  ) {
    if (value is Map) {
      for (final entry in value.entries) {
        _flatten(
          '$label — ${QuestionChart._label(entry.key.toString())}',
          entry.value,
          rows,
        );
      }
      return;
    }
    if (value is List) {
      for (final entry in value.indexed) {
        _flatten('$label ${entry.$1 + 1}', entry.$2, rows);
      }
      return;
    }
    rows.add(MapEntry(label, _formatValue(value)));
  }
}

class _TableCell extends StatelessWidget {
  const _TableCell({required this.text, this.bold = false});

  final String text;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: Text(
      text,
      style: bold ? const TextStyle(fontWeight: FontWeight.w600) : null,
    ),
  );
}

class _UnsupportedChart extends StatelessWidget {
  const _UnsupportedChart({required this.type, required this.data});

  final String type;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Unsupported chart type: $type',
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      const SizedBox(height: 8),
      _StructuredTable(data: data),
    ],
  );
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 12, height: 12, color: color),
      const SizedBox(width: 6),
      Text(label),
    ],
  );
}

List<Color> _palette(ColorScheme colors) => [
  colors.primary,
  colors.secondary,
  colors.tertiary,
  colors.error,
  colors.inversePrimary,
  colors.primaryContainer,
];

String _number(double value) => value == value.roundToDouble()
    ? value.round().toString()
    : value
          .toStringAsFixed(2)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');

String _formatValue(dynamic value) {
  if (value is bool) return value ? 'Yes' : 'No';
  if (value is num) return _number(value.toDouble());
  return value?.toString() ?? '—';
}

void _paintText(
  Canvas canvas,
  String text,
  Offset position,
  Color color, {
  bool center = false,
  double maxWidth = 120,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(color: color, fontSize: 11),
    ),
    textDirection: TextDirection.ltr,
    textAlign: center ? TextAlign.center : TextAlign.left,
    maxLines: 2,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);
  painter.paint(
    canvas,
    center ? position.translate(-painter.width / 2, 0) : position,
  );
}
