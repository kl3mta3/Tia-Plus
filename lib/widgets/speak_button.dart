import 'package:flutter/material.dart';

import '../core/accessibility/text_to_speech_service.dart';

class SpeakButton extends StatelessWidget {
  const SpeakButton({
    super.key,
    required this.speechId,
    required this.text,
    this.iconSize = 20,
  });

  final String speechId;
  final String text;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final speech = TextToSpeechService.instance;
    return ValueListenableBuilder<String?>(
      valueListenable: speech.activeSpeechId,
      builder: (context, activeId, _) {
        final speaking = activeId == speechId;
        return IconButton(
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: const EdgeInsets.all(6),
          tooltip: speaking ? 'Stop reading' : 'Read aloud',
          iconSize: iconSize,
          icon: Icon(
            speaking ? Icons.stop_circle_outlined : Icons.volume_up_outlined,
          ),
          onPressed: () async {
            try {
              await speech.toggle(id: speechId, text: text);
            } catch (error) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Text-to-speech is unavailable: $error'),
                ),
              );
            }
          },
        );
      },
    );
  }
}

class SpeakableText extends StatelessWidget {
  const SpeakableText({
    super.key,
    required this.speechId,
    required this.text,
    this.style,
    this.textAlign,
    this.iconSize = 20,
  });

  final String speechId;
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SpeakButton(speechId: speechId, text: text, iconSize: iconSize),
        const SizedBox(width: 4),
        Expanded(
          child: Text(text, style: style, textAlign: textAlign),
        ),
      ],
    );
  }
}
