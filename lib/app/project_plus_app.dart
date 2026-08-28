import 'package:flutter/material.dart';

import '../features/shell/app_shell.dart';
import '../core/products/product_controller.dart';
import 'app_theme.dart';
import 'theme_controller.dart';

class ProjectPlusApp extends StatelessWidget {
  const ProjectPlusApp({
    super.key,
    required this.themeController,
    required this.productController,
  });

  final ThemeController themeController;
  final ProductController productController;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) => MaterialApp(
        title: 'Tia+',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeController.mode,
        home: AppShell(
          themeController: themeController,
          productController: productController,
        ),
      ),
    );
  }
}
