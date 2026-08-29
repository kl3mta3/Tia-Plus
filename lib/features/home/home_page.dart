import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/products/certification_product.dart';
import '../../core/products/product_controller.dart';
import '../../widgets/content_frame.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.productController,
    required this.onStartBaseline,
  });

  final ProductController productController;
  final VoidCallback onStartBaseline;

  @override
  Widget build(BuildContext context) {
    final product = productController.selected;
    if (product == null) {
      return _ProductSelectionHome(productController: productController);
    }
    if (!productController.isAvailable(product)) {
      return _ComingSoonHome(
        product: product,
        productController: productController,
      );
    }
    return ContentFrame(
      children: [
        Text(
          'Prepare with purpose',
          style: Theme.of(context).textTheme.displaySmall,
        ),
        const SizedBox(height: 8),
        Text(
          'Realistic ${product.displayName} ${productController.selectedExam?.code ?? ''} practice, clear progress, and focused review.',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth < 760
                ? constraints.maxWidth
                : (constraints.maxWidth - 32) / 3;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                _SummaryCard(
                  width: width,
                  icon: Icons.map_outlined,
                  value: 'Complete',
                  label: 'Objective coverage',
                ),
                _SummaryCard(
                  width: width,
                  icon: Icons.extension_outlined,
                  value: 'Included',
                  label: 'Interactive practice',
                ),
                _SummaryCard(
                  width: width,
                  icon: Icons.track_changes,
                  value: 'Not set',
                  label: 'Current readiness',
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recommended next step',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Take a full exam simulation to establish your baseline. Your results will populate domain statistics and focused review.',
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onStartBaseline,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Start baseline exam'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ProductSelectionHome extends StatelessWidget {
  const _ProductSelectionHome({required this.productController});

  final ProductController productController;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            children: [
              const Icon(Icons.school_outlined, size: 68),
              const SizedBox(height: 18),
              Text(
                'Choose a product',
                style: Theme.of(context).textTheme.displaySmall,
              ),
              const SizedBox(height: 10),
              const Text(
                'Select the CompTIA certification you want to study.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 26),
              _HomeProductDropdown(controller: productController),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComingSoonHome extends StatelessWidget {
  const _ComingSoonHome({
    required this.product,
    required this.productController,
  });

  final CertificationProduct product;
  final ProductController productController;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              const Icon(Icons.construction_outlined, size: 64),
              const SizedBox(height: 18),
              Text(
                '${product.displayName} content is not installed',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displaySmall,
              ),
              const SizedBox(height: 10),
              const Text(
                'Its exam, study, history, statistics, and review areas will unlock when its content database is installed.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              Text(
                'Expected database location${product.exams.length == 1 ? '' : 's'}:',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              for (final exam in product.exams)
                SelectableText(
                  'data/content/${exam.contentRelativePath}/questions.sqlite',
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 18),
              if (productController.installingProduct == product) ...[
                LinearProgressIndicator(
                  value: productController.installProgress == 0
                      ? null
                      : productController.installProgress,
                ),
                const SizedBox(height: 10),
                const Text('Downloading and checking content pack'),
              ] else if (productController.releaseAvailable(product))
                FilledButton.icon(
                  onPressed: () => productController.install(product),
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Install content pack'),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: productController.checkingReleases
                      ? null
                      : () async {
                          await productController.refresh();
                          await productController.checkForReleases();
                        },
                  icon: productController.checkingReleases
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  label: Text(
                    productController.checkingReleases
                        ? 'Checking for packages'
                        : 'Check for content pack',
                  ),
                ),
              if (productController.contentError case final error?) ...[
                const SizedBox(height: 12),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 26),
              _HomeProductDropdown(controller: productController),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeProductDropdown extends StatelessWidget {
  const _HomeProductDropdown({required this.controller});

  final ProductController controller;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<CertificationProduct>(
      key: controller.selected == null
          ? const Key('home-product-selector')
          : ValueKey('home-product-selector-${controller.selected!.id}'),
      initialValue: controller.selected,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'CompTIA product',
        prefixIcon: Icon(Icons.workspace_premium_outlined),
      ),
      selectedItemBuilder: (context) => [
        for (final product in CertificationProduct.values)
          Row(
            children: [
              Expanded(child: Text(product.displayName)),
              if (!controller.isAvailable(product) &&
                  controller.releaseAvailable(product))
                TextButton(
                  onPressed: () => unawaited(controller.install(product)),
                  child: const Text('Install'),
                ),
            ],
          ),
      ],
      items: [
        for (final product in CertificationProduct.values)
          DropdownMenuItem(
            value: product,
            child: Row(
              children: [
                Expanded(child: Text(product.displayName)),
                if (controller.releaseAvailable(product))
                  TextButton(
                    onPressed: () => unawaited(
                      controller.install(
                        product,
                        reinstall: controller.isAvailable(product),
                      ),
                    ),
                    child: Text(
                      controller.isAvailable(product) ? 'Re-install' : 'Install',
                    ),
                  )
                else if (!controller.isAvailable(product))
                  Text(
                    controller.releaseCheckCompleted
                        ? '(Coming soon)'
                        : 'Not installed',
                    style: const TextStyle(fontSize: 12),
                  ),
              ],
            ),
          ),
      ],
      onChanged: (product) {
        if (product == null) return;
        unawaited(controller.select(product));
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.width,
    required this.icon,
    required this.value,
    required this.label,
  });

  final double width;
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(icon, size: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(label),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
