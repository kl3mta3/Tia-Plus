import 'package:flutter/material.dart';

import 'app/startup_splash.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TiaBootstrapApp());
}
