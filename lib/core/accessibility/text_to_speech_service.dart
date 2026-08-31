import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

class TextToSpeechService {
  TextToSpeechService._();

  static final TextToSpeechService instance = TextToSpeechService._();

  final ValueNotifier<String?> activeSpeechId = ValueNotifier(null);

  FlutterTts? _flutterTts;
  Process? _linuxProcess;
  String? _linuxCommand;
  int _request = 0;

  Future<void> toggle({required String id, required String text}) async {
    if (activeSpeechId.value == id) {
      await stop();
      return;
    }

    await stop();
    final spokenText = _prepare(text);
    if (spokenText.isEmpty) return;

    final request = ++_request;
    activeSpeechId.value = id;
    try {
      if (Platform.isLinux) {
        await _speakOnLinux(spokenText, request);
      } else {
        await _speakWithPlugin(spokenText, request);
      }
    } catch (_) {
      if (request == _request) activeSpeechId.value = null;
      rethrow;
    }
  }

  Future<void> stop() async {
    _request++;
    activeSpeechId.value = null;
    _linuxProcess?.kill();
    _linuxProcess = null;
    if (_linuxCommand == 'spd-say') {
      try {
        await Process.run('spd-say', const ['--stop']);
      } on ProcessException {
        // The speech client may have exited between detection and cancellation.
      }
    }
    _linuxCommand = null;
    await _flutterTts?.stop();
  }

  Future<void> _speakWithPlugin(String text, int request) async {
    final tts = _flutterTts ??= FlutterTts();
    await tts.setLanguage('en-US');
    await tts.setSpeechRate(0.48);
    await tts.setPitch(1.0);
    await tts.setVolume(1.0);
    await tts.awaitSpeakCompletion(true);
    await tts.speak(text);
    if (request == _request) activeSpeechId.value = null;
  }

  Future<void> _speakOnLinux(String text, int request) async {
    Process? process;
    for (final command in const ['spd-say', 'espeak-ng', 'espeak']) {
      try {
        process = await Process.start(
          command,
          command == 'spd-say' ? ['--wait', text] : [text],
          mode: ProcessStartMode.normal,
        );
        _linuxCommand = command;
        break;
      } on ProcessException {
        continue;
      }
    }

    if (process == null) {
      throw StateError(
        'No Linux speech engine was found. Install speech-dispatcher or eSpeak.',
      );
    }

    _linuxProcess = process;
    await process.exitCode;
    if (identical(_linuxProcess, process)) {
      _linuxProcess = null;
      _linuxCommand = null;
    }
    if (request == _request) activeSpeechId.value = null;
  }

  static String _prepare(String text) => text
      .replaceAll(RegExp(r'[*_`]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
