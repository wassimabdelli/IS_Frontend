import 'dart:async';
import 'package:flutter/foundation.dart';

/// Mocked VoiceRecorderService to bypass broken 'record' package on some platforms.
class VoiceRecorderService {
  VoiceRecorderService();

  Future<bool> hasPermission() async {
    return true;
  }

  Future<void> startRecording() async {
    debugPrint('🎙️ Recording started (Mock)');
  }

  Future<String?> stopRecording() async {
    debugPrint('🎙️ Recording stopped (Mock)');
    return null;
  }

  void dispose() {
    debugPrint('🎙️ Recorder disposed (Mock)');
  }
}
