import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

enum Suit { cauris, recade, tambour, calebasse, none }

const suitCode = {
  Suit.cauris: 'cau',
  Suit.recade: 'rec',
  Suit.tambour: 'tam',
  Suit.calebasse: 'cal',
};
const suitName = {
  Suit.cauris: 'Cauris',
  Suit.recade: 'Récade',
  Suit.tambour: 'Tambour',
  Suit.calebasse: 'Calebasse',
  Suit.none: '—',
};
const suitColor = {
  Suit.cauris: Color(0xFFA8442A),
  Suit.recade: Color(0xFF3A2E28),
  Suit.tambour: Color(0xFF4E6B3A),
  Suit.calebasse: Color(0xFFB07A26),
  Suit.none: Color(0xFF888888),
};

class PCard {
  final int id;
  final Suit suit;
  final int value; // 1..13 ; 0 = Zangbéto
  final int zIndex;
  const PCard(this.id, this.suit, this.value, [this.zIndex = 1]);

  bool get isZ => value == 0;
  String get asset => isZ
      ? 'assets/cards/z$zIndex.webp'
      : 'assets/cards/${suitCode[suit]}_$value.webp';
  int get points => isZ ? 25 : (value >= 11 ? 15 : value);
  String get label {
    if (isZ) return 'Zangbéto';
    switch (value) {
      case 11:
        return 'Agojie';
      case 12:
        return 'Reine-mère';
      case 13:
        return 'Roi';
      default:
        return '$value';
    }
  }
}

class Player {
  String name;
  final bool human;
  final int level; // 0 apprenti, 1 guerrier, 2 roi
  final Color color;
  final List<PCard> hand = [];
  int score = 0;
  bool out = false;
  bool called = false;
  Player(this.name, {this.human = false, this.level = 1, this.color = Colors.brown});
}

enum Ev { none, play, draw, attack, reverse, skip, replay, queen, zangbeto, danxome, penalty, win }

class Game extends ChangeNotifier {
  final List<Player> players;
  final Random rnd = Random();
  final List<PCard> drawPile = [];
  final List<PCard> pile = [];
  int current = 0;
  int dir = 1;
  int round = 0;
  Suit? forcedSuit;
  bool free = false;
  int pendingDraw = 0;
  bool replay = false;
  bool hasDrawn = false;
  bool roundOver = false;
  bool gameOver = false;
  int? roundWinner;
  String message = '';
  Ev lastEv = Ev.none;
  int evTick = 0;
  int lastRoundGain = 0;
  final Map<int, int> lastRoundPoints = {};
  /// Cartes infligées par une Agojie (3 par défaut, 4 en mode Buffle).
  int agojieDraw = 3;

  Game(this.players);

  List<int> get activeIdx => [for (int i = 0; i < players.length; i++) if (!players[i].out) i];
  Player get cur => players[current];
  PCard get top => pile.last;
  Player get human => players.firstWhere((p) => p.human);

  void _emit(Ev e, String msg) {
    lastEv = e;
    evTick++;
    message = msg;
  }

  List<PCard> _fullDeck() {
    final d = <PCard>[];
    int id = 0;
    for (final s in [Suit.cauris, Suit.recade, Suit.tambour, Suit.calebasse]) {
      for (int v = 1; v <= 13; v++) {
        d.add(PCard(id++, s, v));
      }
    }
    d.add(PCard(id++, Suit.none, 0, 1));
    d.add(PCard(id++, Suit.none, 0, 2));
    return d;
  }

  void newRound() {
    round++;
    drawPile
      ..clear()
      ..addAll(_fullDeck())
      ..shuffle(rnd);
    pile.clear();
    for (final p in players) {
      p.hand.clear();
      p.called = false;
    }
    for (int k = 0; k < 6; k++) {
      for (final i in activeIdx) {
        players[i].hand.add(drawPile.removeLast());
      }
    }
    // first card of the market must be a simple card
    int guard = 0;
    while (true) {
      final c = drawPile.removeLast();
      if (!c.isZ && c.value >= 2 && c.value <= 9 && c.value != 7) {
        pile.add(c);
        break;
      }
      drawPile.insert(0, c);
      if (++guard > 60) {
        pile.add(c);
        break;
      }
    }
    forcedSuit = null;
    free = false;
    pendingDraw = 0;
    replay = false;
    hasDrawn = false;
    roundOver = false;
    roundWinner = null;
    dir = 1;
    final act = activeIdx;
    current = act[(round - 1) % act.length];
    _emit(Ev.none, cur.human ? 'À toi de commencer !' : '${cur.name} commence.');
    notifyListeners();
  }

  bool canPlay(PCard c) {
    if (pendingDraw > 0) return c.value == 1 || c.value == 11 || c.isZ;
    if (c.isZ || c.value == 12) return true;
    if (free) return true;
    if (forcedSuit != null) return c.suit == forcedSuit;
    return c.suit == top.suit || c.value == top.value;
  }

  List<PCard> playable(Player p) => p.hand.where(canPlay).toList();

  int nextIndex(int from, [int steps = 1]) {
    int i = from;
    for (int s = 0; s < steps; s++) {
      do {
        i = (i + dir + players.length) % players.length;
      } while (players[i].out);
    }
    return i;
  }

  void _refill() {
    if (drawPile.isNotEmpty) return;
    if (pile.length <= 1) return;
    final t = pile.removeLast();
    drawPile.addAll(pile);
    pile
      ..clear()
      ..add(t);
    drawPile.shuffle(rnd);
  }

  int _give(Player p, int n) {
    int got = 0;
    for (int k = 0; k < n; k++) {
      _refill();
      if (drawPile.isEmpty) break;
      p.hand.add(drawPile.removeLast());
      got++;
    }
    if (p.hand.length > 1) p.called = false;
    return got;
  }

  void _advance([int steps = 1]) {
    hasDrawn = false;
    replay = false;
    current = nextIndex(current, steps);
  }

  /// Play a card for the current player.
  void play(PCard c, {Suit? chosen}) {
    if (roundOver) return;
    final p = cur;
    if (!canPlay(c)) return;
    p.hand.remove(c);
    pile.add(c);
    free = false;
    forcedSuit = null;
    final who = p.human ? 'Tu' : p.name;
    if (p.hand.isEmpty) {
      _endRound(current);
      return;
    }
    if (c.isZ) {
      final cancelled = pendingDraw > 0;
      pendingDraw = 0;
      free = true;
      _emit(Ev.zangbeto, cancelled ? 'Zangbéto ! L\'attaque est annulée.' : 'Zangbéto garde la nuit : tout est permis.');
      _advance();
    } else if (c.value == 1) {
      pendingDraw += 2;
      _emit(Ev.attack, 'La Récolte ! Pioche +$pendingDraw');
      _advance();
    } else if (c.value == 11) {
      pendingDraw += agojieDraw;
      _emit(Ev.attack, 'Attaque de l\'Agojie ! +$pendingDraw');
      _advance();
    } else if (c.value == 7) {
      if (activeIdx.length == 2) {
        replay = true;
        hasDrawn = false;
        _emit(Ev.replay, '$who ${p.human ? 'rejoues' : 'rejoue'} (Tam-tam).');
      } else {
        dir = -dir;
        _emit(Ev.reverse, 'Le Tam-tam ! Le sens change.');
        _advance();
      }
    } else if (c.value == 10) {
      final skipped = players[nextIndex(current)];
      _emit(Ev.skip, 'La Pirogue : ${skipped.human ? 'tu passes' : '${skipped.name} passe'} son tour.');
      _advance(2);
    } else if (c.value == 12) {
      forcedSuit = chosen ?? _bestSuit(p);
      _emit(Ev.queen, 'Reine-mère : enseigne ${suitName[forcedSuit]}.');
      _advance();
    } else if (c.value == 13) {
      replay = true;
      hasDrawn = false;
      _emit(Ev.replay, 'Le Roi ! $who ${p.human ? 'rejoues' : 'rejoue'}.');
    } else {
      _emit(Ev.play, '');
      _advance();
    }
    _checkForgottenCall(p);
    notifyListeners();
  }

  /// Current player draws (or takes the attack).
  void draw() {
    if (roundOver) return;
    final p = cur;
    if (pendingDraw > 0) {
      final n = pendingDraw;
      _give(p, n);
      pendingDraw = 0;
      _emit(Ev.draw, '${p.human ? 'Tu pioches' : '${p.name} pioche'} $n cartes.');
      _advance();
      notifyListeners();
      return;
    }
    if (hasDrawn) {
      pass();
      return;
    }
    _give(p, 1);
    hasDrawn = true;
    _emit(Ev.draw, p.human ? 'Tu pioches une carte.' : '${p.name} pioche.');
    if (playable(p).isEmpty) {
      _advance();
    }
    notifyListeners();
  }

  void pass() {
    if (roundOver) return;
    _emit(Ev.none, '');
    _advance();
    notifyListeners();
  }

  /// A player announces "Danxomè !"
  bool callDanxome(Player p) {
    if (p.hand.length <= 2 && !p.called) {
      p.called = true;
      _emit(Ev.danxome, '${p.human ? 'Tu cries' : '${p.name} crie'} « Danxomè ! »');
      notifyListeners();
      return true;
    }
    return false;
  }

  void _checkForgottenCall(Player p) {
    if (p.hand.length == 1 && !p.called) {
      if (!p.human) {
        final chance = [0.6, 0.85, 0.97][p.level];
        if (rnd.nextDouble() < chance) {
          p.called = true;
          _emit(Ev.danxome, '${p.name} crie « Danxomè ! »');
        } else {
          _give(p, 2);
          _emit(Ev.penalty, '${p.name} a oublié de crier Danxomè : +2 cartes !');
        }
      }
    }
  }

  /// Called by the UI when the human ended his move with 1 card and no call.
  void punishHuman() {
    final h = human;
    if (h.hand.length == 1 && !h.called) {
      _give(h, 2);
      _emit(Ev.penalty, 'Tu as oublié de crier « Danxomè ! » : +2 cartes.');
      notifyListeners();
    }
  }

  Suit _bestSuit(Player p, {PCard? exclude}) {
    final count = <Suit, int>{};
    for (final c in p.hand) {
      if (identical(c, exclude)) continue;
      if (!c.isZ) count[c.suit] = (count[c.suit] ?? 0) + 1;
    }
    if (count.isEmpty) return Suit.values[rnd.nextInt(4)];
    return count.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  void _endRound(int winner) {
    roundOver = true;
    roundWinner = winner;
    lastRoundPoints.clear();
    int gained = 0;
    for (final i in activeIdx) {
      final p = players[i];
      final pts = p.hand.fold<int>(0, (s, c) => s + c.points);
      lastRoundPoints[i] = pts;
      p.score += pts;
      if (i != winner) gained += pts;
    }
    lastRoundGain = gained;
    for (final i in activeIdx) {
      if (players[i].score >= 100) players[i].out = true;
    }
    if (activeIdx.length <= 1 || human.out) gameOver = true;
    _emit(Ev.win, players[winner].human ? 'Tu as gagné la manche !' : '${players[winner].name} gagne la manche.');
    notifyListeners();
  }

  // ---------------- IA ----------------
  void aiMove() {
    if (roundOver) return;
    final p = cur;
    if (p.human) return;
    final legal = playable(p);
    if (legal.isEmpty) {
      draw();
      return;
    }
    PCard choice;
    if (p.level == 0) {
      choice = legal[rnd.nextInt(legal.length)];
    } else {
      choice = legal.reduce((a, b) => _score(p, a) >= _score(p, b) ? a : b);
    }
    // a careful player keeps a lone Zangbéto unless attacked or stuck
    if (choice.isZ && pendingDraw == 0 && p.level > 0 && legal.length > 1 && rnd.nextDouble() < 0.85) {
      final others = legal.where((c) => !c.isZ).toList();
      choice = others.reduce((a, b) => _score(p, a) >= _score(p, b) ? a : b);
    }
    play(choice, chosen: choice.value == 12 ? _bestSuit(p, exclude: choice) : null);
  }

  double _score(Player p, PCard c) {
    final next = players[nextIndex(current)];
    final nCards = next.hand.length;
    double s = c.points.toDouble(); // shed heavy cards first
    if (c.value == 1 || c.value == 11) s += nCards <= 2 ? 40 : 12;
    if (c.value == 10) s += nCards <= 2 ? 30 : 6;
    if (c.value == 13) s += playable(p).length > 1 ? 18 : -5;
    if (c.value == 12) s -= p.level == 2 ? 10 : 2; // keep queens for later
    if (c.isZ) s -= 30;
    // prefer keeping a suit we hold many of
    final same = p.hand.where((h) => h.suit == c.suit).length;
    s += same * (p.level == 2 ? 2.5 : 1.2);
    if (p.level == 1) s += rnd.nextDouble() * 6;
    return s;
  }
}
