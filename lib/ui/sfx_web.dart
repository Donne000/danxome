// Version web : sons via Web Audio, débloqués au premier toucher (obligatoire sur iPhone / Safari).
import 'dart:js_interop';
import 'package:web/web.dart' as web;

web.AudioContext? _ctx;
final Map<String, web.AudioBuffer> _buf = {};
final Set<String> _loading = {};
const _names = ['attack', 'card', 'danxome', 'draw', 'turn', 'win'];

void unlockWebAudio() {
  try {
    final c = _ctx ??= web.AudioContext();
    c.resume();
    // un son vide joué pendant le toucher débloque l'audio sur iPhone
    final b = c.createBuffer(1, 1, 22050);
    final s = c.createBufferSource();
    s.buffer = b;
    s.connect(c.destination);
    s.start();
    for (final n in _names) {
      _load(n);
    }
  } catch (_) {}
}

Future<void> _load(String n) async {
  final c = _ctx;
  if (c == null || _buf.containsKey(n) || _loading.contains(n)) return;
  _loading.add(n);
  try {
    final r = await web.window.fetch('assets/assets/sfx/$n.wav'.toJS).toDart;
    final ab = await r.arrayBuffer().toDart;
    _buf[n] = await c.decodeAudioData(ab).toDart;
  } catch (_) {
  } finally {
    _loading.remove(n);
  }
}

bool playWeb(String n, double volume) {
  final c = _ctx;
  if (c == null) return true; // pas encore débloqué : on ne joue rien
  final b = _buf[n];
  if (b == null) {
    _load(n);
    return true;
  }
  try {
    if (c.state == 'suspended') c.resume();
    final s = c.createBufferSource();
    s.buffer = b;
    final g = c.createGain();
    g.gain.value = volume;
    s.connect(g);
    g.connect(c.destination);
    s.start();
  } catch (_) {}
  return true;
}
