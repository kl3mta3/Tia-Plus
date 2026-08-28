import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomRight,
          end: Alignment.topLeft,
          colors: dark
              ? const [Color(0xFF2A1245), Color(0xFF11111A), Color(0xFF050508)]
              : const [Color(0xFFE5D7FF), Color(0xFFFAF8FF), Colors.white],
          stops: const [0, 0.58, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final shortest = math.min(
                  constraints.maxWidth,
                  constraints.maxHeight,
                );
                final logoSize = (shortest * 0.54).clamp(220.0, 520.0);
                return Center(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: 34,
                          sigmaY: 34,
                        ),
                        child: Opacity(
                          opacity: dark ? 0.28 : 0.20,
                          child: Image.asset(
                            'assets/tia_logo.png',
                            width: logoSize * 0.94,
                            height: logoSize * 0.94,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      Opacity(
                        opacity: dark ? 0.16 : 0.12,
                        child: Image.asset(
                          'assets/tia_logo.png',
                          width: logoSize,
                          height: logoSize,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          child,
        ],
      ),
    );
  }
}
