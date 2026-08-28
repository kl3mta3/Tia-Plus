import 'package:flutter/material.dart';

import '../../widgets/content_frame.dart';

class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ContentFrame(
      children: [
        Text(
          'Review missed questions',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Filter missed questions by domain and objective, see explanations, and find targeted study resources.',
        ),
        const SizedBox(height: 24),
        Card(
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
        ),
      ],
    );
  }
}
