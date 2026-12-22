import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum Cue { tap, scene, tick, tock, correct, combo, wrong, win, reward }

class Studio extends ChangeNotifier with WidgetsBindingObserver {
  static final instance = Studio._();
  Studio._();
  bool sound = true;
  bool motion = true;
  bool _active = true;
  SharedPreferences? _prefs;
  AudioPlayer? _player;
  Future<void> _queue = Future.value();
  int _request = 0;
  final clue = ValueNotifier<String?>(null);

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    try {
      _prefs = await SharedPreferences.getInstance();
      sound = _prefs?.getBool('sound') ?? true;
      motion = _prefs?.getBool('motion') ?? true;
    } catch (e) {
      debugPrint('Preferences unavailable: $e');
    }
    try {
      final player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.stop);
      player.onPlayerComplete.listen((_) {
        if (player.state == PlayerState.completed) clue.value = null;
      });
      _player = player;
      if (sound) unawaited(_warm());
    } catch (e) {
      debugPrint('Audio unavailable: $e');
    }
  }

  Future<void> _warm() async {
    try {
      await AudioCache.instance.loadAll([
        for (final cue in Cue.values) 'audio/${cue.name}.wav',
      ]);
    } catch (e) {
      debugPrint('Audio preload failed: $e');
    }
  }

  void setSound(bool value) {
    sound = value;
    if (!value) stop();
    notifyListeners();
    _prefs?.setBool('sound', value);
    if (value) play(Cue.tap);
  }

  void setMotion(bool value) {
    motion = value;
    notifyListeners();
    _prefs?.setBool('motion', value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active) stop();
  }

  final _clock = Stopwatch()..start();
  int _tapAfter = 0;

  void play(Cue cue) {
    if (!sound || !_active || clue.value != null) return;
    final now = _clock.elapsedMilliseconds;
    if (cue == Cue.tap && now < _tapAfter) return;
    _tapAfter =
        now +
        switch (cue) {
          Cue.win || Cue.reward => 430,
          Cue.correct || Cue.combo || Cue.wrong => 240,
          Cue.scene => 140,
          _ => 55,
        };
    _switch('audio/${cue.name}.wav', .66);
  }

  void toggleClue(String asset) {
    if (!sound || !_active || _player == null) return;
    if (clue.value == asset) {
      stop();
      return;
    }
    clue.value = asset;
    _switch(asset.replaceFirst('assets/', ''), 1);
  }

  void stopClue() {
    if (clue.value != null) stop();
  }

  void stop() {
    clue.value = null;
    _switch(null, 0);
  }

  // One channel and a generation check prevent a slow asset load from
  // restarting a stale sound after mute, a round change or a clue.
  void _switch(String? path, double volume) {
    final player = _player;
    if (player == null) return;
    final ticket = ++_request;
    _queue = _queue
        .then((_) async {
          if (ticket != _request) return;
          await player.stop();
          if (path == null || ticket != _request) return;
          await player.setSource(AssetSource(path));
          if (ticket != _request) return;
          await player.setVolume(volume);
          if (ticket == _request) await player.resume();
        })
        .catchError((Object e) {
          if (ticket == _request) clue.value = null;
          debugPrint('Could not play $path: $e');
        });
  }
}

class SceneObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) Studio.instance.play(Cue.scene);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    Studio.instance.play(Cue.scene);
  }
}
