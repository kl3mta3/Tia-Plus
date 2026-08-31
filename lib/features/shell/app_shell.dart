import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme_controller.dart';
import '../../core/products/certification_product.dart';
import '../../core/products/product_controller.dart';
import '../../core/questions/question_repository.dart';
import '../attempts/attempts_page.dart';
import '../exams/exam_setup_page.dart';
import '../home/home_page.dart';
import '../review/review_page.dart';
import '../stats/stats_page.dart';
import '../study/study_mode_page.dart';
import '../../widgets/app_background.dart';
import '../../widgets/sphere_alert_stack.dart';
import 'app_destination.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.themeController,
    required this.productController,
  });

  final ThemeController themeController;
  final ProductController productController;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  int _progressPageRevision = 0;

  @override
  void initState() {
    super.initState();
    unawaited(widget.productController.checkForReleases());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.productController,
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width >= 900;
        final showSaveStatus = MediaQuery.sizeOf(context).width >= 760;
        final destinations = AppDestination.values;
        final available = widget.productController.hasAvailableContent;
        QuestionRepository.configure(
          databasePath: widget.productController.selectedDatabasePath,
          exam: widget.productController.selectedExam,
        );
        final pages = <Widget>[
          HomePage(
            productController: widget.productController,
            onStartBaseline: () => _select(1),
          ),
          const ExamSetupPage(),
          const StudyModePage(),
          AttemptsPage(key: ValueKey('attempts-$_progressPageRevision')),
          StatsPage(key: ValueKey('statistics-$_progressPageRevision')),
          ReviewPage(key: ValueKey('review-$_progressPageRevision')),
        ];
        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Text(destinations[_selectedIndex].label),
                const SizedBox(width: 18),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: _ProductSelector(
                      controller: widget.productController,
                      onSelected: _productSelected,
                    ),
                  ),
                ),
                if (available &&
                    (widget.productController.selected?.exams.length ?? 0) >
                        1) ...[
                  const SizedBox(width: 10),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: _ExamSelector(
                        controller: widget.productController,
                        onSelected: _examSelected,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              if (showSaveStatus) ...[
                const Icon(Icons.cloud_done_outlined, size: 18),
                const SizedBox(width: 8),
                const Text('Saved locally'),
                const SizedBox(width: 12),
              ],
              Icon(
                widget.themeController.isDark
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
              ),
              Switch(
                key: const Key('theme-toggle'),
                value: widget.themeController.isDark,
                onChanged: widget.themeController.setDark,
              ),
              const SizedBox(width: 12),
            ],
          ),
          body: SphereAlertLayout(
            child: Row(
              children: [
                if (wide)
                  NavigationRail(
                    extended: MediaQuery.sizeOf(context).width >= 1180,
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: _select,
                    leading: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Tooltip(
                        message: 'Tia+',
                        child: Icon(Icons.school, size: 34),
                      ),
                    ),
                    destinations: [
                      for (var index = 0; index < destinations.length; index++)
                        NavigationRailDestination(
                          disabled: index != 0 && !available,
                          icon: Tooltip(
                            message: destinations[index].label,
                            child: Icon(destinations[index].icon),
                          ),
                          selectedIcon: Tooltip(
                            message: destinations[index].label,
                            child: Icon(destinations[index].selectedIcon),
                          ),
                          label: Text(destinations[index].label),
                        ),
                    ],
                  ),
                Expanded(
                  child: AppBackground(
                    child: IndexedStack(index: _selectedIndex, children: pages),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _select,
                  destinations: [
                    for (var index = 0; index < destinations.length; index++)
                      NavigationDestination(
                        enabled: index == 0 || available,
                        icon: Icon(destinations[index].icon),
                        selectedIcon: Icon(destinations[index].selectedIcon),
                        label: destinations[index].label,
                      ),
                  ],
                ),
        );
      },
    );
  }

  void _select(int index) {
    if (index != 0 && !widget.productController.hasAvailableContent) return;
    setState(() {
      _selectedIndex = index;
      if (index >= 3) _progressPageRevision++;
    });
  }

  void _productSelected(CertificationProduct? product) {
    widget.productController.select(product);
    setState(() {
      _selectedIndex = 0;
      _progressPageRevision++;
    });
  }

  void _examSelected(ExamDefinition? exam) {
    if (exam != null) widget.productController.selectExam(exam);
    setState(() {
      _selectedIndex = 0;
      _progressPageRevision++;
    });
  }
}

class _ProductSelector extends StatelessWidget {
  const _ProductSelector({required this.controller, required this.onSelected});

  final ProductController controller;
  final ValueChanged<CertificationProduct?> onSelected;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<CertificationProduct>(
      key: ValueKey(
        'top-product-selector-${controller.selected?.id ?? 'none'}',
      ),
      initialValue: controller.selected,
      isExpanded: true,
      decoration: const InputDecoration(
        hintText: 'Choose a product',
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      selectedItemBuilder: (context) => [
        for (final product in CertificationProduct.values)
          Row(
            children: [
              Expanded(
                child: Text(
                  product.displayName,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!controller.isAvailable(product) &&
                  controller.releaseAvailable(product))
                _InstallButton(
                  reinstall: false,
                  onPressed: () => unawaited(controller.install(product)),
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
                Expanded(
                  child: Text(
                    product.displayName,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (controller.releaseAvailable(product))
                  _InstallButton(
                    reinstall: controller.isAvailable(product),
                    onPressed: () => unawaited(
                      controller.install(
                        product,
                        reinstall: controller.isAvailable(product),
                      ),
                    ),
                  )
                else if (!controller.isAvailable(product) &&
                    controller.releaseCheckCompleted)
                  const Text('(Coming soon)', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
      ],
      onChanged: (product) {
        if (product == null) return;
        onSelected(product);
      },
    );
  }
}

class _InstallButton extends StatelessWidget {
  const _InstallButton({required this.reinstall, required this.onPressed});

  final bool reinstall;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      child: Text(
        reinstall ? 'Re-install' : 'Install',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: Theme.of(context).colorScheme.onPrimaryContainer),
      ),
    );
  }
}

class _ExamSelector extends StatelessWidget {
  const _ExamSelector({required this.controller, required this.onSelected});

  final ProductController controller;
  final ValueChanged<ExamDefinition?> onSelected;

  @override
  Widget build(BuildContext context) {
    final exams =
        controller.selected?.exams
            .where((exam) => controller.pathFor(exam) != null)
            .toList(growable: false) ??
        const <ExamDefinition>[];
    return DropdownButtonFormField<ExamDefinition>(
      key: ValueKey('exam-selector-${controller.selectedExam?.code}'),
      initialValue: controller.selectedExam,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Exam',
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      items: [
        for (final exam in exams)
          DropdownMenuItem(value: exam, child: Text(exam.code)),
      ],
      onChanged: onSelected,
    );
  }
}
