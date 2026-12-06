import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'common.dart';

/// Commentateur vocal du Danxomè (voix « royale »).
class Voice {
  /// 'fr', 'fon' ou 'off'
  static String lang = 'fr';
  static bool fonReady = false;
  static final _player = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
  static final _rnd = Random();
  static DateTime _busyUntil = DateTime(2000);
  static int _busyPrio = 0;
  static final Map<String, int> _last = {};

  static const Map<String, List<int>> _clips = {
    'start': [1, 2], 'turn': [3, 4], 'one': [5], 'agojie': [6, 7], 'stack': [8], 'counter': [9],
    'zangbeto': [10], 'king': [11], 'queen': [12], 'reverse': [13], 'skip': [14], 'two': [15],
    'danxome': [16, 17], 'penalty': [18], 'draw': [19], 'good': [20, 21, 22], 'comeback': [23],
    'roundwin': [24, 25], 'roundlose': [26, 27], 'out': [28], 'champion': [29, 30], 'lose': [31], 'level': [32],
  };
  static const Map<String, int> _prio = {
    'champion': 5, 'lose': 5, 'level': 5, 'roundwin': 4, 'roundlose': 4, 'danxome': 4, 'out': 3,
    'agojie': 3, 'stack': 3, 'zangbeto': 3, 'penalty': 3, 'counter': 3, 'start': 2, 'one': 2, 'king': 2,
    'queen': 2, 'reverse': 2, 'skip': 2, 'two': 2, 'comeback': 2, 'good': 1, 'draw': 1, 'turn': 0,
  };

  static const Map<String, List<String>> _rx = {
    'hit_big': ['r_hit_big', 'r_hit_big2'], 'strike': ['r_strike', 'r_strike2'],
    'hit_small': ['r_hit_small'], 'danhomin': ['r_danhomin'],
  };

  /// Réaction sonore (vent + « Aïe ! », coup + « Yo ! », « Ékpinkpon ! », « Dan-hooo-min ! »).
  static Future<void> react(String key) async {
    if (!Sfx.on) return;
    final list = _rx[key];
    if (list == null) return;
    _busyPrio = 4;
    _busyUntil = DateTime.now().add(const Duration(milliseconds: 1800));
    try {
      await _player.stop();
      await _player.setVolume(1.0);
      await _player.play(AssetSource('voice/rx/${list[_rnd.nextInt(list.length)]}.mp3'));
    } catch (_) {}
  }

  static Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    lang = sp.getString('voice') ?? 'fr';
    try {
      await rootBundle.load('assets/voice/fon/01.mp3');
      fonReady = true;
    } catch (_) {
      fonReady = false;
    }
    if (lang == 'fon' && !fonReady) lang = 'fr';
  }

  static Future<void> setLang(String l) async {
    lang = l;
    (await SharedPreferences.getInstance()).setString('voice', l);
    if (l != 'off') say('start', force: true);
  }

  static String get label => lang == 'off' ? 'Sans voix' : (lang == 'fon' ? 'Fon' : 'Français');

  /// Fait parler le commentateur. [chance] = probabilité de parler (pour les commentaires secondaires).
  static Future<void> say(String key, {double chance = 1, bool force = false}) async {
    if (lang == 'off' || !Sfx.on) return;
    final list = _clips[key];
    if (list == null) return;
    if (!force && _rnd.nextDouble() > chance) return;
    final pr = _prio[key] ?? 1;
    final now = DateTime.now();
    if (!force && now.isBefore(_busyUntil) && pr <= _busyPrio) return;
    // pas deux fois la même remarque coup sur coup
    final lastAt = _last[key];
    if (!force && pr < 4 && lastAt != null && now.millisecondsSinceEpoch - lastAt < 9000) return;
    _last[key] = now.millisecondsSinceEpoch;
    _busyPrio = pr;
    _busyUntil = now.add(const Duration(milliseconds: 2600));
    final n = list[_rnd.nextInt(list.length)].toString().padLeft(2, '0');
    final folder = lang == 'fon' && fonReady ? 'fon' : 'fr';
    try {
      await _player.stop();
      await _player.setVolume(1.0);
      await _player.play(AssetSource('voice/$folder/$n.mp3'));
    } catch (_) {}
  }
}
