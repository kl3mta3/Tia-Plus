import 'package:flutter/material.dart';

enum AppDestination {
  home('Home', Icons.home_outlined, Icons.home),
  exam('Take Exam', Icons.quiz_outlined, Icons.quiz),
  study('Study Mode', Icons.auto_stories_outlined, Icons.auto_stories),
  attempts('Past Attempts', Icons.history_outlined, Icons.history),
  statistics('Statistics', Icons.insights_outlined, Icons.insights),
  review('Review', Icons.fact_check_outlined, Icons.fact_check);

  const AppDestination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
