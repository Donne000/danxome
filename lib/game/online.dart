import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'model.dart';

const kServer = 'wss://danxomejeu.alwaysdata.net';
const kShareBase = 'https://danxomejeu.alwaysdata.net/j/';

class Net {
  WebSocketChannel? _ch;
  final _ctrl = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get stream => _ctrl.stream;
  bool connected = false;
  String name = 'Joueur';
  Timer? _ping;
  // place dans la partie, pour se reconnecter après une coupure (WhatsApp, appel…)
  String? seatCode, seatRt;

  Future<bool> connect() async {
    _ping?.cancel();
    try {
      final ch = WebSocketChannel.connect(Uri.parse(kServer));
      await ch.ready.timeout(const Duration(seconds: 70));
      _ch = ch;
      connected = true;
      ch.stream.listen((raw) {
        try {
          final m = jsonDecode(raw as String) as Map<String, dynamic>;
          if (m['t'] == 'seat') {
            seatCode = m['code'] as String?;
            seatRt = m['rt'] as String?;
            _saveSeat();
          }
          if (m['t'] == 'state' && seatCode != null && (m['you'] ?? -1) as int >= 0) {
            if (m['gameOver'] == true) {
              clearSeat();
            } else if (DateTime.now().difference(_savedAt).inSeconds > 10) {
              _saveSeat();
            }
          }
          _ctrl.add(m);
        } catch (_) {}
      }, onDone: () {
        if (_ch != ch) return;
        connected = false;
        _ctrl.add({'t': 'closed'});
      }, onError: (_) {
        if (_ch != ch) return;
        connected = false;
        _ctrl.add({'t': 'closed'});
      });
      _ping = Timer.periodic(const Duration(seconds: 25), (_) => send({'t': 'ping'}));
      return true;
    } catch (_) {
      connected = false;
      return false;
    }
  }

  /// Se reconnecte et reprend sa place dans la partie.
  Future<bool> resume() async {
    if (seatCode == null || seatRt == null) return false;
    try {
      _ch?.sink.close();
    } catch (_) {}
    _ch = null;
    if (!await connect()) return false;
    send({'t': 'resume', 'code': seatCode, 'rt': seatRt});
    return true;
  }

  /// Spectateur : se reconnecte et recommence à regarder.
  Future<bool> rewatch(String code) async {
    try {
      _ch?.sink.close();
    } catch (_) {}
    _ch = null;
    if (!await connect()) return false;
    send({'t': 'watch', 'code': code});
    return true;
  }

  DateTime _savedAt = DateTime(2000);
  // La place est mémorisée sur le téléphone : si l'appli ou la page web est rechargée
  // (retour de WhatsApp…), on reprend la partie automatiquement.
  Future<void> _saveSeat() async {
    _savedAt = DateTime.now();
    final sp = await SharedPreferences.getInstance();
    if (seatCode == null || seatRt == null) return;
    await sp.setString('seat', '$seatCode|$seatRt|${DateTime.now().millisecondsSinceEpoch}');
  }

  static Future<void> clearSeat() async => (await SharedPreferences.getInstance()).remove('seat');

  /// Place en cours (moins de 2 minutes), ou null.
  static Future<List<String>?> pendingSeat() async {
    final v = (await SharedPreferences.getInstance()).getString('seat');
    if (v == null) return null;
    final parts = v.split('|');
    if (parts.length != 3) return null;
    final at = int.tryParse(parts[2]) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - at > 110000) {
      await clearSeat();
      return null;
    }
    return [parts[0], parts[1]];
  }

  void send(Map<String, dynamic> m) {
    if (_ch == null) return;
    m['name'] = name;
    try {
      _ch!.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  void close() {
    _ping?.cancel();
    clearSeat();
    seatCode = null;
    seatRt = null;
    try {
      send({'t': 'leave'});
      _ch?.sink.close();
    } catch (_) {}
    _ch = null;
    connected = false;
  }
}

const _suitFrom = {'cau': Suit.cauris, 'rec': Suit.recade, 'tam': Suit.tambour, 'cal': Suit.calebasse};
const _evFrom = {
  'none': Ev.none, 'play': Ev.play, 'draw': Ev.draw, 'attack': Ev.attack, 'reverse': Ev.reverse, 'skip': Ev.skip,
  'replay': Ev.replay, 'queen': Ev.queen, 'zangbeto': Ev.zangbeto, 'danxome': Ev.danxome, 'penalty': Ev.penalty, 'win': Ev.win,
};
const _palette = [Color(0xFF7A2E1D), Color(0xFF1F5C45), Color(0xFF2F4E86), Color(0xFF8A5A1C), Color(0xFF5B2A6E), Color(0xFF2E6B6B)];

PCard cardFrom(Map<String, dynamic> j) {
  final v = j['v'] as int;
  if (v == 0) return PCard(j['id'] as int, Suit.none, 0, (j['z'] ?? 1) as int);
  return PCard(j['id'] as int, _suitFrom[j['s']] ?? Suit.none, v);
}

class OnlineGame extends Game with WidgetsBindingObserver {
  final Net net;
  final int you;
  final String code;
  Set<int> playableIds = {};
  bool spectator = false;
  int spectators = 0;
  StreamSubscription? _sub;
  bool disconnected = false;
  bool _reconnecting = false;
  bool _left = false;

  OnlineGame._(List<Player> ps, this.net, this.you, this.code) : super(ps);

  factory OnlineGame.fromState(Net net, Map<String, dynamic> m) {
    final you = m['you'] as int;
    final ps = <Player>[];
    final list = (m['players'] as List).cast<Map<String, dynamic>>();
    for (int i = 0; i < list.length; i++) {
      ps.add(Player(i == you ? 'Toi' : list[i]['name'] as String, human: i == you, color: _palette[i % _palette.length]));
    }
    final spec = m['spectator'] == true || you < 0;
    if (spec) ps.add(Player('Spectateur', human: true, color: const Color(0xFF444444))..out = true);
    final g = OnlineGame._(ps, net, you, (m['code'] ?? '') as String);
    g.spectator = spec;
    g.apply(m);
    g._sub = net.stream.listen((msg) {
      if (msg['t'] == 'state') g.apply(msg);
      if (msg['t'] == 'ended') {
        g.disconnected = true;
        g.message = (msg['msg'] ?? 'La partie est terminée.') as String;
        g.notifyListeners();
      }
      if (msg['t'] == 'closed') g._reconnect();
      if (msg['t'] == 'resume_failed') {
        g.disconnected = true;
        g.message = (msg['msg'] ?? 'Impossible de reprendre la partie.') as String;
        g.notifyListeners();
      }
    });
    WidgetsBinding.instance.addObserver(g);
    return g;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // retour dans le jeu (après WhatsApp, un appel…) : on vérifie la connexion
    if (state == AppLifecycleState.resumed && !_left && !gameOver) {
      if (!net.connected) {
        _reconnect();
      } else {
        net.send({'t': 'ping'});
      }
    }
  }

  Future<void> _reconnect() async {
    if (_reconnecting || _left || gameOver) return;
    _reconnecting = true;
    message = 'Reconnexion…';
    notifyListeners();
    final end = DateTime.now().add(const Duration(seconds: 110));
    while (!_left && DateTime.now().isBefore(end)) {
      final ok = spectator ? await net.rewatch(code) : await net.resume();
      if (ok) {
        _reconnecting = false;
        disconnected = false;
        return;
      }
      await Future.delayed(const Duration(seconds: 3));
    }
    _reconnecting = false;
    if (_left) return;
    disconnected = true;
    message = 'Connexion perdue avec le serveur.';
    notifyListeners();
  }

  void apply(Map<String, dynamic> m) {
    final list = (m['players'] as List).cast<Map<String, dynamic>>();
    for (int i = 0; i < list.length && i < players.length; i++) {
      final p = players[i];
      final j = list[i];
      if (i != you) p.name = j['name'] as String;
      p.score = j['score'] as int;
      p.out = j['out'] as bool;
      p.called = j['called'] as bool;
      p.hand.clear();
      if (i == you) {
        p.hand.addAll((m['hand'] as List).map((e) => cardFrom(e as Map<String, dynamic>)));
      } else {
        final n = j['n'] as int;
        for (int k = 0; k < n; k++) {
          p.hand.add(PCard(-1000 - k, Suit.none, 0));
        }
      }
    }
    pile.clear();
    if (m['under'] != null) pile.add(cardFrom(m['under'] as Map<String, dynamic>));
    pile.add(cardFrom(m['top'] as Map<String, dynamic>));
    drawPile.clear();
    final dn = m['drawN'] as int;
    for (int k = 0; k < dn; k++) {
      drawPile.add(const PCard(-1, Suit.none, 0));
    }
    current = m['cur'] as int;
    dir = m['dir'] as int;
    round = m['round'] as int;
    forcedSuit = m['forced'] == null ? null : _suitFrom[m['forced']];
    free = m['free'] as bool;
    pendingDraw = m['pending'] as int;
    replay = m['replay'] as bool;
    hasDrawn = m['hasDrawn'] as bool;
    roundOver = m['over'] as bool;
    gameOver = m['gameOver'] as bool;
    roundWinner = m['winner'] as int?;
    message = (m['msg'] ?? '') as String;
    lastEv = _evFrom[m['ev']] ?? Ev.none;
    evTick = m['tick'] as int;
    lastRoundGain = (m['gain'] ?? 0) as int;
    lastRoundPoints.clear();
    final rp = (m['roundPts'] ?? {}) as Map<String, dynamic>;
    rp.forEach((k, v) => lastRoundPoints[int.parse(k)] = v as int);
    playableIds = ((m['playable'] ?? []) as List).map((e) => e as int).toSet();
    spectators = (m['spectators'] ?? 0) as int;
    notifyListeners();
  }

  @override
  bool canPlay(PCard c) => playableIds.contains(c.id);

  @override
  void play(PCard c, {Suit? chosen}) {
    if (!canPlay(c)) return;
    net.send({'t': 'play', 'id': c.id, 'suit': chosen == null ? null : suitCode[chosen]});
  }

  @override
  void draw() => net.send({'t': 'draw'});

  @override
  void pass() => net.send({'t': 'pass'});

  @override
  bool callDanxome(Player p) {
    net.send({'t': 'call'});
    return true;
  }

  @override
  void newRound() {}

  @override
  void punishHuman() {}

  @override
  void aiMove() {}

  void leave() {
    _left = true;
    WidgetsBinding.instance.removeObserver(this);
    if (spectator) net.send({'t': 'unwatch'});
    _sub?.cancel();
    net.close();
  }
}
