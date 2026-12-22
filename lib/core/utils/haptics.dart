import '../services/studio.dart';
import 'package:flutter/services.dart';

/// Tactile micro-feedback for quiz actions, answers, and jokers.
abstract final class AppHaptics {
  static Future<void> tap() async {
    Studio.instance.play(Cue.tap);
    try {
      await HapticFeedback.selectionClick();
    } catch (_) {}
  }

  static Future<void> correct() async {
    try {
      await HapticFeedback.lightImpact();
    } catch (_) {}
  }

  static Future<void> wrong() async {
    try {
      await HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  static Future<void> joker() async {
    Studio.instance.play(Cue.tap);
    try {
      await HapticFeedback.lightImpact();
    } catch (_) {}
  }
}
