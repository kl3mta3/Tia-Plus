import 'package:flutter/material.dart';

import '../core/products/product_controller.dart';
import 'project_plus_app.dart';
import 'theme_controller.dart';

class TiaBootstrapApp extends StatefulWidget {
  const TiaBootstrapApp({super.key});

  @override
  State<TiaBootstrapApp> createState() => _TiaBootstrapAppState();
}

class _TiaBootstrapAppState extends State<TiaBootstrapApp> {
  ThemeController? _themeController;
  ProductController? _productController;
  int _wordStage = 0;
  String? _error;
  bool _introComplete = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final initialization = _initialize().then<Object?>(
      (_) => null,
      onError: (Object error, StackTrace _) => error,
    );
    for (var stage = 1; stage <= 3; stage++) {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      setState(() => _wordStage = stage);
    }
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final error = await initialization;
    if (!mounted) return;
    setState(() {
      _introComplete = true;
      if (error != null) _error = error.toString();
    });
  }

  Future<void> _initialize() async {
    final results = await Future.wait([
      ThemeController.load(),
      ProductController.load(),
    ]);
    _themeController = results[0] as ThemeController;
    _productController = results[1] as ProductController;
  }

  @override
  Widget build(BuildContext context) {
    final theme = _themeController;
    final products = _productController;
    if (_introComplete && theme != null && products != null && _error == null) {
      return ProjectPlusApp(
        themeController: theme,
        productController: products,
      );
    }
    return MaterialApp(
      title: 'Tia+',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/tia_logo.png',
                  width: 180,
                  height: 180,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 18),
                ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [Color(0xFF00A9FF), Color(0xFFA83CFF)],
                  ).createShader(bounds),
                  child: const Text(
                    'Tia+',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 4,
                    ),
                  ),
                ),
                const SizedBox(height: 34),
                SizedBox(
                  height: 44,
                  child: _error == null
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: 390,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 115,
                                  child: _SplashWord(
                                    text: 'STUDY.',
                                    visible: _wordStage >= 1,
                                  ),
                                ),
                                SizedBox(
                                  width: 160,
                                  child: _SplashWord(
                                    text: 'PRACTICE.',
                                    visible: _wordStage >= 2,
                                  ),
                                ),
                                SizedBox(
                                  width: 115,
                                  child: _SplashWord(
                                    text: 'PASS.',
                                    visible: _wordStage >= 3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Text(
                          'Unable to start Tia+: $_error',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SplashWord extends StatelessWidget {
  const _SplashWord({required this.text, required this.visible});

  final String text;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 260),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Color(0xFF65E7FF),
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: 4,
        ),
      ),
    );
  }
}
