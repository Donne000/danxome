import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../game/model.dart';
import '../game/online.dart';
import '../game/levels.dart';
import '../game/account.dart';
import 'common.dart';
import 'fx.dart';
import 'ar.dart';
import 'hologram.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class TableScreen extends StatefulWidget {
  final int opponents;
  final int level;
  final OnlineGame? online;
  final bool tutorial;
  final LevelDef? campaign;
  const TableScreen({super.key, required this.opponents, required this.level, this.online, this.tutorial = false, this.campaign});
  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> with TickerProviderStateMixin {
  late Game game;
  bool _aiBusy = false;
  int _lastTick = -1;
  int _lastCurrent = -1;
  Timer? _punish;

  final _rootKey = GlobalKey();
  final _marketKey = GlobalKey();
  final _pileKey = GlobalKey();
  final _handKey = GlobalKey();
  final Map<int, GlobalKey> _oppKeys = {};

  final List<FlyerData> _flyers = [];
  final List<BurstData> _bursts = [];
  int _fxId = 0;
  int _prevTopId = -999;
  int _prevRound = -1;
  List<int> _prevCounts = [];
  int _prevCurrent = -1;
  bool _hideTop = false;
  bool _handHidden = false;

  String? _bigText;
  Color _bigColor = kRed;
  late final AnimationController _bigAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  late final AnimationController _sheen = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  late final AnimationController _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  double _dirTurns = 0;

  // mode caméra (réalité augmentée)
  // 0 = normal, 1 = caméra, 2 = projection sur la table (vidéoprojecteur)
  int _view = 0;
  bool get _ar => _view == 1;
  bool get _proj => _view == 2;
  int _projRot = 0;
  bool _projFlip = false;
  final _tilt = ValueNotifier<double>(0.52);
  late final TiltTracker _tracker = TiltTracker((v) => _tilt.value = v);

  void _setView(int v) {
    setState(() => _view = v);
    if (v == 1) {
      _tracker.start();
    } else {
      _tracker.stop();
      _tracker.value = 0.52;
      _tilt.value = v == 2 ? 0 : 0.52;
    }
    if (v == 2) {
      WakelockPlus.enable();
    } else {
      WakelockPlus.disable();
    }
  }

  void _chooseView() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xF21E130C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        Widget opt(IconData ic, String t, String sub, VoidCallback f, bool on) => ListTile(
              leading: Icon(ic, color: on ? kGold : kCream),
              title: Text(t, style: inter(15, bold: true, color: on ? kGold : kCream)),
              subtitle: Text(sub, style: inter(12, color: kMuted)),
              onTap: () {
                Navigator.pop(ctx);
                f();
              },
            );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('AFFICHAGE', style: inter(12, color: kGold, bold: true, ls: 3)),
              const SizedBox(height: 6),
              opt(Icons.table_restaurant_rounded, 'Normal', 'La table royale classique', () => _setView(0), _view == 0),
              opt(Icons.view_in_ar_rounded, 'Caméra', 'Les cartes sur l\'image de la caméra', () => _setView(1), _view == 1),
              opt(Icons.videocam_rounded, 'Projection sur la table',
                  'Avec un mini vidéoprojecteur : fond noir, grandes cartes. Partage l\'écran vers le projecteur.', () => _setView(2), _view == 2),
              opt(Icons.change_history_rounded, 'Hologramme', 'Pour une pyramide transparente posée sur l\'écran',
                  () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HologramScreen(game: game))), false),
            ]),
          ),
        );
      },
    );
  }

  String? _coach;
  final Set<String> _coachSeen = {};

  // mode campagne
  LevelDef? get _lv => widget.campaign;
  int _myTurns = 0, _penalties = 0, _roundsWon = 0, _oppWins = 0;
  Timer? _turnTimer;
  int _timeLeft = 0;
  bool _levelDone = false, _levelWon = false, _firstWin = false;
  int _reward = 0, _roundGain = 0;
  int _levelStars = 0;

  static const _names = ['Afi', 'Codjo', 'Sènami'];
  static const _colors = [Color(0xFF1F5C45), Color(0xFF2F4E86), Color(0xFF8A5A1C)];

  @override
  void initState() {
    super.initState();
    if (widget.online != null) {
      game = widget.online!;
      _lastTick = game.evTick;
      _snapshot();
      game.addListener(_onGame);
      return;
    }
    final players = <Player>[Player('Toi', human: true, color: const Color(0xFF7A2E1D))];
    final n = widget.tutorial ? 1 : (_lv?.opponents ?? widget.opponents);
    final lvl = widget.tutorial ? 0 : (_lv?.ai ?? widget.level);
    for (int i = 0; i < n; i++) {
      players.add(Player(_names[i], level: lvl, color: _colors[i]));
    }
    game = Game(players);
    game.agojieDraw = _lv?.agojieDraw ?? 3;
    game.addListener(_onGame);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      game.newRound();
      if (widget.tutorial) _rigTutorial();
    });
  }

  void _rigTutorial() {
    final h = game.human, ai = game.players[1];
    final top = game.top;
    final all = [...h.hand, ...ai.hand, ...game.drawPile];
    PCard take(bool Function(PCard) f) {
      final c = all.firstWhere(f, orElse: () => all.first);
      all.remove(c);
      return c;
    }

    final want = <PCard>[
      take((c) => c.suit == top.suit && c.value >= 2 && c.value <= 9 && c.value != 7),
      take((c) => c.value == 11 && c.suit != top.suit),
      take((c) => c.value == 12),
      take((c) => c.value == 13 && c.suit == top.suit),
      take((c) => c.isZ),
      take((c) => c.value == 1 && c.suit != top.suit),
    ];
    final aiWant = <PCard>[
      take((c) => c.value == 11),
      take((c) => c.value == 5),
      take((c) => c.value == 6),
      take((c) => c.value == 8),
      take((c) => c.value == 4),
      take((c) => c.value == 3),
    ];
    h.hand
      ..clear()
      ..addAll(want);
    ai.hand
      ..clear()
      ..addAll(aiWant);
    game.drawPile
      ..clear()
      ..addAll(all..shuffle());
    game.current = 0;
    game.message = 'Bienvenue dans le tutoriel !';
    _say('start',
        'Bienvenue ! Le but : poser toutes tes cartes. Les cartes que tu peux jouer brillent en doré. Pose une carte de la même enseigne ou de la même valeur que le Marché (au centre).');
    _snapshot();
    setState(() {});
  }

  void _say(String key, String text) {
    if (!widget.tutorial || _coachSeen.contains(key)) return;
    _coachSeen.add(key);
    setState(() => _coach = text);
  }

  void _tutorialHints() {
    if (!widget.tutorial || game.roundOver || !game.cur.human) return;
    final h = game.human;
    if (game.pendingDraw > 0) {
      _say('attack',
          'On t\'attaque (+${game.pendingDraw}) ! Réponds avec un 1 ou une Agojie pour renvoyer l\'attaque, ou avec le Zangbéto pour l\'annuler. Sinon, touche la pioche pour prendre les cartes.');
    } else if (game.replay) {
      _say('king', 'Le Roi te fait rejouer immédiatement ! Pose une autre carte (ou pioche si tu ne peux pas).');
    } else if (h.hand.length == 2) {
      _say('call', 'Plus que 2 cartes : appuie sur le bouton rouge DANXOMÈ ! avant de poser ta prochaine carte, sinon +2 cartes de pénalité.');
    } else if (game.forcedSuit != null) {
      _say('queen', 'Une Reine-mère a imposé l\'enseigne ${suitName[game.forcedSuit]}. Joue cette enseigne (ou une Reine-mère, ou un Zangbéto).');
    } else if (game.playable(h).isEmpty) {
      _say('draw', 'Aucune carte possible : touche la pioche, à gauche du Marché.');
    } else if (h.hand.any((c) => c.value == 12) && _coachSeen.length >= 2) {
      _say('queen2', 'Astuce : la Reine-mère se pose sur n\'importe quelle carte et te laisse choisir l\'enseigne suivante.');
    }
  }

  // ---------- chrono (campagne) ----------
  void _syncTimer() {
    final secs = _lv?.turnSeconds ?? 0;
    final active = secs > 0 && _myTurn && _coach == null;
    if (!active) {
      _turnTimer?.cancel();
      _turnTimer = null;
      return;
    }
    if (_turnTimer != null) return;
    _timeLeft = secs;
    _turnTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || !_myTurn) {
        t.cancel();
        _turnTimer = null;
        return;
      }
      setState(() => _timeLeft--);
      if (_timeLeft <= 3 && _timeLeft > 0) Sfx.play('turn', volume: 0.35);
      if (_timeLeft <= 0) {
        t.cancel();
        _turnTimer = null;
        if (game.hasDrawn && game.pendingDraw == 0) {
          game.pass();
        } else {
          game.draw();
          if (game.cur.human && game.hasDrawn && game.pendingDraw == 0) game.pass();
        }
      }
    });
  }

  void _onRoundEnd() {
    final lv = _lv;
    if (lv == null || game.roundWinner == null) return;
    if (game.players[game.roundWinner!].human) {
      _roundsWon++;
    } else {
      _oppWins++;
    }
    if (_roundsWon >= lv.roundsToWin) {
      _levelDone = true;
      _levelWon = true;
      _levelStars = 1 + (_myTurns <= 12 * lv.roundsToWin ? 1 : 0) + (_penalties == 0 ? 1 : 0);
      Account.act('level', {'level': lv.n, 'stars': _levelStars}).then((r) {
        if (mounted) {
          setState(() {
            _firstWin = r['first'] == true;
            _reward = (r['reward'] as num?)?.toInt() ?? 0;
          });
        }
      });
    } else if (_oppWins >= lv.roundsToWin || game.gameOver) {
      _levelDone = true;
      _levelWon = false;
    }
  }

  @override
  void dispose() {
    _tracker.stop();
    _tilt.dispose();
    if (_proj) WakelockPlus.disable();
    _turnTimer?.cancel();
    _punish?.cancel();
    game.removeListener(_onGame);
    widget.online?.leave();
    _bigAnim.dispose();
    _shake.dispose();
    _sheen.dispose();
    _glow.dispose();
    super.dispose();
  }

  Rect? _rectOf(GlobalKey? k) {
    final ctx = k?.currentContext;
    final root = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    if (ctx == null || root == null) return null;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return null;
    final tl = box.localToGlobal(Offset.zero, ancestor: root);
    final br = box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: root);
    return Rect.fromPoints(tl, br);
  }

  Rect _cardRectAt(Rect? r, double w) {
    final c = r?.center ?? const Offset(200, 400);
    return Rect.fromCenter(center: c, width: w, height: w * 1.4);
  }

  double get _cardW => min(MediaQuery.of(context).size.width * 0.22, 100.0);

  Rect _playerRect(int i) {
    if (game.players[i].human) {
      final h = _rectOf(_handKey);
      if (h == null) return _cardRectAt(null, _cardW);
      return Rect.fromCenter(center: Offset(h.center.dx, h.center.dy + 10), width: _cardW, height: _cardW * 1.4);
    }
    return _cardRectAt(_rectOf(_oppKeys[i]), _cardW * 0.45);
  }

  void _snapshot() {
    _prevCounts = [for (final p in game.players) p.hand.length];
    _prevTopId = game.pile.isEmpty ? -999 : game.top.id;
    _prevRound = game.round;
    _prevCurrent = game.current;
  }

  void _burst(BurstKind k, Offset at) => _bursts.add(BurstData(_fxId++, k, at));

  Offset get _marketCenter => _rectOf(_marketKey)?.center ?? const Offset(200, 380);

  void _animateDiff() {
    if (game.pile.isEmpty) return;
    final cw = _cardW;
    final pileR = _cardRectAt(_rectOf(_pileKey), cw * 1.15);
    final marketR = _cardRectAt(_rectOf(_marketKey), cw * 1.15);
    if (game.round != _prevRound) {
      _handHidden = true;
      int k = 0;
      for (int r = 0; r < 6; r++) {
        for (final i in game.activeIdx) {
          _flyers.add(FlyerData(
              id: _fxId++, face: Store.back, back: Store.back, faceDown: true, from: pileR, to: _playerRect(i), delayMs: k * 55, rotTo: game.players[i].human ? 0 : 0.4));
          k++;
        }
      }
      _flyers.add(FlyerData(id: _fxId++, face: game.top.asset, back: Store.back, flip: true, from: pileR, to: marketR, delayMs: k * 55 + 100));
      _hideTop = true;
      Sfx.play('draw', volume: 0.5);
      Future.delayed(Duration(milliseconds: k * 55 + 350), () {
        if (mounted) setState(() => _handHidden = false);
      });
      _snapshot();
      return;
    }
    final counts = [for (final p in game.players) p.hand.length];
    if (game.top.id != _prevTopId) {
      int actor = _prevCurrent;
      for (int i = 0; i < counts.length && i < _prevCounts.length; i++) {
        if (counts[i] < _prevCounts[i]) {
          actor = i;
          break;
        }
      }
      if (actor < 0 || actor >= game.players.length) actor = 0;
      final isMe = game.players[actor].human;
      final rotTo = (((game.top.id * 37) % 21) - 10) / 110;
      _flyers.add(FlyerData(id: _fxId++, face: game.top.asset, back: Store.back, flip: !isMe, from: _playerRect(actor), to: marketR, rotFrom: isMe ? 0 : 0.5, rotTo: rotTo));
      _hideTop = true;
    }
    for (int i = 0; i < counts.length && i < _prevCounts.length; i++) {
      final d = counts[i] - _prevCounts[i];
      if (d > 0) {
        for (int k = 0; k < min(d, 8); k++) {
          _flyers.add(FlyerData(id: _fxId++, face: Store.back, back: Store.back, faceDown: true, from: pileR, to: _playerRect(i), delayMs: 80 + k * 110, rotTo: 0.3));
        }
      }
    }
    _snapshot();
  }

  void _flash(String t, Color c) {
    _bigText = t;
    _bigColor = c;
    _bigAnim.forward(from: 0);
  }

  void _onGame() {
    if (!mounted) return;
    final newEvent = game.evTick != _lastTick;
    final ev = game.lastEv;
    final pending = game.pendingDraw;
    final forced = game.forcedSuit;
    _lastTick = game.evTick;
    _animateDiff();
    if (newEvent && ev == Ev.win) _onRoundEnd();
    if (newEvent) {
      final mc = _marketCenter;
      Future.delayed(const Duration(milliseconds: 380), () {
        if (!mounted) return;
        switch (ev) {
          case Ev.play:
            break;
          case Ev.draw:
            Sfx.play('draw');
            break;
          case Ev.attack:
            Sfx.play('attack');
            _flash('+$pending', kRed);
            _burst(BurstKind.sparks, mc);
            _shake.forward(from: 0);
            break;
          case Ev.reverse:
            _dirTurns += 0.5;
            _flash('⟲', kGold);
            break;
          case Ev.skip:
            _flash('PIROGUE', kGold);
            break;
          case Ev.replay:
            _burst(BurstKind.gold, mc);
            _flash('REJOUE', kGold);
            break;
          case Ev.queen:
            _burst(BurstKind.rays, mc);
            if (forced != null) _flash(suitName[forced]!.toUpperCase(), suitColor[forced]!);
            break;
          case Ev.zangbeto:
            Sfx.play('attack', volume: 0.6);
            _burst(BurstKind.smoke, mc);
            _flash('ZANGBÉTO', const Color(0xFF8A5A1C));
            break;
          case Ev.danxome:
            Sfx.play('danxome');
            _burst(BurstKind.rays, _rectOf(_handKey)?.center ?? mc);
            _flash('DANXOMÈ !', kGold);
            break;
          case Ev.penalty:
            _penalties++;
            Sfx.play('attack', volume: 0.7);
            _shake.forward(from: 0);
            _flash('+2', kRed);
            break;
          case Ev.win:
            Sfx.play(_lv != null && game.roundWinner != null && !game.players[game.roundWinner!].human ? 'attack' : 'win');
            _burst(BurstKind.confetti, Offset.zero);
            _burst(BurstKind.gold, mc);
            _award();
            break;
          case Ev.none:
            break;
        }
        setState(() {});
      });
    }
    if (game.current != _lastCurrent && !game.roundOver) {
      _lastCurrent = game.current;
      if (game.cur.human) {
        _myTurns++;
        Sfx.play('turn', volume: 0.5);
      }
    }
    _tutorialHints();
    setState(() {});
    _scheduleAi();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncTimer();
    });
  }

  Future<void> _award() async {
    if (game.roundWinner == null) return;
    if (_lv == null && widget.online == null) {
      _roundGain = -1;
      final won = game.players[game.roundWinner!].human;
      final r = await Account.act('round', {'won': won, 'gain': game.lastRoundGain, 'gameOver': game.gameOver});
      if (mounted) setState(() => _roundGain = (r['gain'] as num?)?.toInt() ?? 0);
    }
    if (widget.tutorial) {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('tutoDone', true);
    }
  }

  void _scheduleAi() {
    if (widget.online != null) return;
    if (_aiBusy || game.roundOver || game.cur.human) return;
    if (widget.tutorial && _coach != null) return;
    _aiBusy = true;
    final d = 950 + Random().nextInt(600) + (game.replay ? 300 : 0) + (_handHidden ? 1800 : 0);
    Future.delayed(Duration(milliseconds: d), () {
      _aiBusy = false;
      if (!mounted || game.roundOver || game.cur.human) return;
      if (widget.tutorial && _coach != null) return;
      game.aiMove();
    });
  }

  bool get _myTurn => !game.roundOver && game.cur.human && !_handHidden;

  Future<void> _tapCard(PCard c) async {
    if (!_myTurn || !game.canPlay(c)) return;
    Suit? chosen;
    if (c.value == 12) {
      chosen = await _pickSuit();
      if (chosen == null) return;
    }
    game.play(c, chosen: chosen);
    final h = game.human;
    if (widget.online == null && !game.roundOver && h.hand.length == 1 && !h.called) {
      _punish?.cancel();
      _punish = Timer(Duration(milliseconds: widget.tutorial ? 6000 : 2600), () {
        if (mounted && !game.roundOver) game.punishHuman();
      });
    }
  }

  Future<Suit?> _pickSuit() => showModalBottomSheet<Suit>(
        context: context,
        backgroundColor: const Color(0xFF1E130C),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (_) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('La Reine-mère choisit l\'enseigne', style: playfair(19)),
            const SizedBox(height: 18),
            Row(children: [
              for (final s in [Suit.cauris, Suit.recade, Suit.tambour, Suit.calebasse]) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context, s),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: suitColor[s]!.withValues(alpha: 0.25),
                        border: Border.all(color: suitColor[s]!, width: 2),
                      ),
                      child: Column(children: [
                        ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.asset('assets/cards/${suitCode[s]}_1.webp', width: 54)),
                        const SizedBox(height: 6),
                        Text(suitName[s]!, style: inter(12, bold: true)),
                      ]),
                    ),
                  ),
                ),
                if (s != Suit.calebasse) const SizedBox(width: 8),
              ]
            ]),
          ]),
        ),
      );

  void _quit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1E130C),
        title: Text('Quitter la partie ?', style: playfair(20)),
        content: Text('La partie en cours sera perdue.', style: inter(14, color: kMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Rester', style: inter(14, color: kCream))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text('Quitter', style: inter(14, color: kGold, bold: true))),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.pop(context);
  }

  void _showPowers() => showModalBottomSheet(
        context: context,
        backgroundColor: const Color(0xFF1E130C),
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (_) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.all(20), children: [
            Text('Les pouvoirs', style: playfair(22)),
            const SizedBox(height: 12),
            for (final p in powersList)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  CardImage(p.$1, width: 46),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.$2, style: inter(15, bold: true, color: kGold)),
                      Text(p.$3, style: inter(13, color: kMuted)),
                    ]),
                  ),
                ]),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final cardW = min(size.width * 0.22, 100.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncTimer();
    });
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _quit();
      },
      child: Scaffold(
        body: AnimatedBuilder(
          animation: _shake,
          builder: (_, child) {
            final t = _shake.value;
            final dx = (t == 0 || t == 1) ? 0.0 : sin(t * 46) * 9 * (1 - t);
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: RotatedBox(
            quarterTurns: _proj ? _projRot : 0,
            child: Transform.flip(
            flipX: _proj && _projFlip,
            child: Stack(key: _rootKey, fit: StackFit.expand, children: [
            if (_proj)
              const ColoredBox(color: Colors.black)
            else if (_ar)
              const ArBackground()
            else
              Image.asset('assets/img/iroko.jpg', fit: BoxFit.cover),
            if (_view == 0) const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(center: Alignment(0, -0.1), radius: 1.05, colors: [Color(0x00000000), Color(0xD9000000)], stops: [0.25, 1]),
              ),
            ),
            if (game.pile.isNotEmpty)
              SafeArea(
                child: Column(children: [
                  _topBar(),
                  const SizedBox(height: 6),
                  _opponents(),
                  Expanded(child: _center(cardW)),
                  if (_spectator) _spectatorBar() else ...[
                    _actions(),
                    const SizedBox(height: 6),
                    _hand(size.width, cardW),
                  ],
                  const SizedBox(height: 10),
                ]),
              ),
            for (final f in _flyers)
              Positioned.fill(
                key: ValueKey('f${f.id}'),
                child: IgnorePointer(child: Flyer(
                  d: f,
                  onDone: () {
                    if (!mounted) return;
                    setState(() {
                      _flyers.remove(f);
                      _hideTop = _flyers.any((x) => !x.faceDown);
                    });
                    if (!f.faceDown) Sfx.play('card', volume: 0.7);
                  },
                )),
              ),
            for (final b in _bursts)
              Positioned.fill(
                key: ValueKey('b${b.id}'),
                child: IgnorePointer(child: Burst(
                  d: b,
                  onDone: () {
                    if (mounted) setState(() => _bursts.remove(b));
                  },
                )),
              ),
            _bigOverlay(),
            if (_coach != null) _coachBubble(),
            if (game.roundOver && _flyers.isEmpty) _roundPanel(),
          ]),
          ),
          ),
        ),
      ),
    );
  }

  Widget _coachBubble() => Positioned(
        left: 16,
        right: 16,
        top: MediaQuery.of(context).padding.top + 70,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xF21E130C),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: kGold, width: 1.5),
              boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.35), blurRadius: 24)],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.school, color: kGold),
                const SizedBox(width: 8),
                Text('TUTORIEL', style: inter(12, color: kGold, bold: true, ls: 3)),
              ]),
              const SizedBox(height: 8),
              Text(_coach!, style: inter(14).copyWith(height: 1.45)),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: () {
                    setState(() => _coach = null);
                    _scheduleAi();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
                    decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(18)),
                    child: Text('COMPRIS', style: inter(13, bold: true, color: kDark)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );

  Widget _topBar() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: GlassBox(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          radius: 24,
          border: Colors.white10,
          child: Row(children: [
            IconButton(onPressed: _quit, icon: const Icon(Icons.arrow_back_ios_new, size: 20, color: kCream)),
            Expanded(
                child: Text(
                    widget.tutorial
                        ? 'Tutoriel'
                        : _spectator
                            ? '👁 En direct · ${game.round > 0 ? 'Manche ${game.round}' : ''}'
                            : (_lv != null ? 'Niveau ${_lv!.n} · ${_lv!.king}${_lv!.roundsToWin > 1 ? '  ($_roundsWon/${_lv!.roundsToWin})' : ''}' : 'Manche ${game.round}  ·  100 pts'),
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: inter(14, bold: true))),
            if (widget.online != null && !_spectator)
              IconButton(onPressed: _inviteWatch, icon: const Icon(Icons.visibility_outlined, size: 22, color: kCream), tooltip: 'Inviter à regarder'),
            if (_proj) ...[
              IconButton(
                  onPressed: () => setState(() => _projRot = (_projRot + 1) % 4),
                  tooltip: 'Tourner l\'image',
                  icon: const Icon(Icons.screen_rotation_rounded, size: 22, color: kGold)),
              IconButton(
                  onPressed: () => setState(() => _projFlip = !_projFlip),
                  tooltip: 'Miroir',
                  icon: const Icon(Icons.flip_rounded, size: 22, color: kGold)),
            ],
            IconButton(
              onPressed: _chooseView,
              tooltip: 'Affichage',
              icon: Icon(_view == 0 ? Icons.view_in_ar_rounded : Icons.videocam_rounded, size: 22, color: _view == 0 ? kCream : kGold),
            ),
            IconButton(onPressed: _showPowers, icon: const Icon(Icons.help_outline_rounded, size: 22, color: kCream)),
            IconButton(
              onPressed: () => setState(() => Sfx.on = !Sfx.on),
              icon: Icon(Sfx.on ? Icons.volume_up_rounded : Icons.volume_off_rounded, size: 22, color: kCream),
            ),
          ]),
        ),
      );

  bool get _spectator => widget.online?.spectator ?? false;

  Future<void> _inviteWatch() async {
    final g = widget.online!;
    final link = '$kShareBase${g.code}?watch=1';
    final text = 'Regarde ma partie de Danxomè en direct ! 👁🃏\n$link';
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xF21E130C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('INVITER À REGARDER', style: inter(12, color: kGold, bold: true, ls: 3)),
            const SizedBox(height: 4),
            Text('Ta place est gardée si tu quittes le jeu un instant.', style: inter(12, color: kMuted)),
            ListTile(
              leading: const Icon(Icons.copy_rounded, color: kGold),
              title: Text('Copier le lien', style: inter(15, bold: true)),
              subtitle: Text('Tu le colles où tu veux, sans quitter la partie', style: inter(12, color: kMuted)),
              onTap: () async {
                Navigator.pop(ctx);
                await Clipboard.setData(ClipboardData(text: text));
                _flash('LIEN COPIÉ', kGold);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_rounded, color: kGold),
              title: Text('Envoyer sur WhatsApp', style: inter(15, bold: true)),
              onTap: () async {
                Navigator.pop(ctx);
                final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
                try {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                } catch (_) {
                  await Clipboard.setData(ClipboardData(text: text));
                }
              },
            ),
          ]),
        ),
      ),
    );
  }

  Widget _spectatorBar() {
    final g = widget.online!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      child: GlassBox(
        radius: 20,
        border: kGold,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          AnimatedBuilder(
            animation: _glow,
            builder: (_, __) => Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(color: Color.lerp(kRed, const Color(0xFFFF6B5A), _glow.value), shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: 10),
          Text('EN DIRECT', style: inter(13, bold: true, color: kRed, ls: 2)),
          const Spacer(),
          const Icon(Icons.visibility, color: kCream, size: 18),
          const SizedBox(width: 6),
          Text('${g.spectators} spectateur${g.spectators > 1 ? 's' : ''}', style: inter(13, bold: true)),
        ]),
      ),
    );
  }

  Widget _opponents() {
    final ops = [for (int i = 0; i < game.players.length; i++) if (!game.players[i].human) i];
    return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [for (final i in ops) _opp(i)]);
  }

  Widget _opp(int i) {
    final p = game.players[i];
    final active = game.current == i && !game.roundOver;
    final key = _oppKeys.putIfAbsent(i, () => GlobalKey());
    final hidden = _lv?.hiddenCounts ?? false;
    final n = hidden ? 3 : min(p.hand.length, 7);
    return Opacity(
      opacity: p.out ? 0.35 : 1,
      child: SizedBox(
        width: 100,
        child: Column(children: [
          SizedBox(
            width: 100,
            height: 66,
            child: Stack(clipBehavior: Clip.none, children: [
              for (int k = 0; k < n; k++)
                Positioned(
                  top: 0,
                  left: 36 + (k - (n - 1) / 2) * 7,
                  child: Transform(
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.002)
                      ..rotateX(0.5)
                      ..rotateZ((k - (n - 1) / 2) * 0.16),
                    child: CardImage(Store.back, width: 28),
                  ),
                ),
              Positioned(
                left: 25,
                top: 14,
                child: AnimatedBuilder(
                  animation: _glow,
                  builder: (_, child) => Transform.scale(scale: active ? 1 + _glow.value * 0.06 : 1, child: child),
                  child: KeyedSubtree(key: key, child: Avatar(p.name[0], p.color, size: 50, active: active)),
                ),
              ),
              Positioned(
                right: 12,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: kRed, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white24)),
                  child: Text(hidden ? '?' : '${p.hand.length}', style: inter(12, bold: true, color: Colors.white)),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 2),
          Text(p.name, style: inter(12, bold: true), overflow: TextOverflow.ellipsis),
          Text(p.out ? 'Éliminé' : '${p.score} pts', style: inter(10, color: kMuted)),
          if (p.called && p.hand.length == 1)
            Container(
              margin: const EdgeInsets.only(top: 2),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(8)),
              child: Text('DANXOMÈ', style: inter(9, bold: true, color: kDark)),
            ),
        ]),
      ),
    );
  }

  double _rot(int id) => (((id * 37) % 21) - 10) / 110;

  Widget _center(double cardW) {
    final top = game.top;
    final pile = game.pile;
    final under = pile.length >= 2 ? pile[pile.length - 2] : null;
    final shownTop = _hideTop ? under : top;
    final myTurn = _myTurn;
    final mustDraw = myTurn && game.playable(game.human).isEmpty;
    final w = cardW * (_proj ? 1.6 : 1.15);
    final table = Container(
      padding: const EdgeInsets.fromLTRB(26, 22, 26, 22),
      decoration: _proj ? null : BoxDecoration(
        borderRadius: BorderRadius.circular(34),
        gradient: RadialGradient(
            colors: _ar ? [const Color(0x993B5A3A), const Color(0x661C2E1C)] : [const Color(0xFF3B5A3A), const Color(0xFF1C2E1C)], radius: 0.9),
        border: Border.all(color: const Color(0xFF8A5A1C), width: 6),
        boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 40, offset: Offset(0, 24))],
      ),
      child: Stack(clipBehavior: Clip.none, children: [
        if (!_proj) Positioned.fill(
          child: Opacity(opacity: 0.08, child: ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.asset('assets/img/tissu.jpg', fit: BoxFit.cover))),
        ),
        Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          GestureDetector(
            onTap: myTurn ? game.draw : null,
            child: SizedBox(
              key: _pileKey,
              width: w + 10,
              height: w * 1.4 + 10,
              child: Stack(children: [
                for (int k = 0; k < 5; k++)
                  Positioned(
                    left: k * 1.6,
                    top: (4 - k) * 1.6,
                    child: AnimatedBuilder(
                      animation: _glow,
                      builder: (_, __) => Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(w * 0.07),
                          boxShadow: k == 4 && (mustDraw || (myTurn && game.pendingDraw > 0))
                              ? [BoxShadow(color: kGold.withValues(alpha: 0.4 + 0.5 * _glow.value), blurRadius: 22, spreadRadius: 2)]
                              : const [],
                        ),
                        child: CardImage(Store.back, width: w),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(width: 34),
          SizedBox(
            key: _marketKey,
            width: w * 1.25,
            height: w * 1.4 + 14,
            child: Stack(alignment: Alignment.center, children: [
              if (pile.length >= 3) Transform.rotate(angle: _rot(pile[pile.length - 3].id), child: CardImage(pile[pile.length - 3].asset, width: w)),
              if (under != null && !_hideTop) Transform.rotate(angle: _rot(under.id), child: CardImage(under.asset, width: w)),
              if (shownTop != null) Transform.rotate(angle: _rot(shownTop.id), child: CardImage(shownTop.asset, width: w)),
            ]),
          ),
        ]),
      ]),
    );
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      ValueListenableBuilder<double>(
        valueListenable: _tilt,
        builder: (_, tilt, child) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateX(tilt),
          child: child,
        ),
        child: table,
      ),
      const SizedBox(height: 4),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('PIOCHE · ${game.drawPile.length}', style: inter(10, color: kCream, bold: true, ls: 2)),
        const SizedBox(width: 40),
        Text('MARCHÉ', style: inter(10, color: kGold, bold: true, ls: 3)),
      ]),
      const SizedBox(height: 10),
      Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
        if (game.forcedSuit != null) _chip('Enseigne : ${suitName[game.forcedSuit]}', suitColor[game.forcedSuit]!),
        if (game.free) _chip('Zangbéto : tout est permis', const Color(0xFF8A5A1C)),
        if (game.pendingDraw > 0) _chip('Attaque : +${game.pendingDraw}', kRed),
        AnimatedRotation(
          turns: _dirTurns,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutBack,
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
            child: Icon(game.dir == 1 ? Icons.rotate_right : Icons.rotate_left, color: kGold, size: 18),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      if (_turnTimer != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SizedBox(
            width: 46,
            height: 46,
            child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(
                value: (_timeLeft / max(1, _lv?.turnSeconds ?? 1)).clamp(0.0, 1.0),
                strokeWidth: 5,
                backgroundColor: Colors.black45,
                color: _timeLeft <= 3 ? kRed : kGold,
              ),
              Text('$_timeLeft', style: inter(16, bold: true, color: _timeLeft <= 3 ? kRed : kCream)),
            ]),
          ),
        ),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: Container(
          key: ValueKey('${game.current}-${game.message}-$myTurn'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: myTurn ? kGold : Colors.black54,
            borderRadius: BorderRadius.circular(18),
            boxShadow: myTurn ? [BoxShadow(color: kGold.withValues(alpha: 0.55), blurRadius: 18)] : const [],
          ),
          child: Text(
            myTurn
                ? (game.pendingDraw > 0
                    ? 'Attaque +${game.pendingDraw} : contre-attaque ou pioche'
                    : (mustDraw ? (game.hasDrawn ? 'Rien à jouer : passe ton tour' : 'Aucune carte possible : touche la pioche') : 'C\'est ton tour'))
                : (game.message.isNotEmpty ? game.message : '${game.cur.name} réfléchit…'),
            textAlign: TextAlign.center,
            style: inter(13, bold: true, color: myTurn ? const Color(0xFF2A1606) : kCream),
          ),
        ),
      ),
    ]);
  }

  Widget _chip(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white24)),
        child: Text(t, style: inter(11, bold: true, color: Colors.white)),
      );

  Widget _actions() {
    final h = game.human;
    final canCall = !game.roundOver && h.hand.length <= 2 && !h.called;
    final canPass = _myTurn && game.hasDrawn && game.pendingDraw == 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        Text('${h.score} pts', style: inter(12, color: kMuted, bold: true)),
        const Spacer(),
        if (canPass)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: GestureDetector(
              onTap: game.pass,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(22), border: Border.all(color: kCream.withValues(alpha: 0.5))),
                child: Text('PASSER', style: inter(13, bold: true)),
              ),
            ),
          ),
        AnimatedBuilder(
          animation: _glow,
          builder: (_, child) => Transform.scale(scale: canCall ? 1 + 0.06 * _glow.value : 1, child: child),
          child: GestureDetector(
            onTap: canCall ? () => game.callDanxome(h) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: canCall ? [const Color(0xFFE0473A), const Color(0xFF8E1F17)] : [Colors.black45, Colors.black45]),
                borderRadius: BorderRadius.circular(22),
                boxShadow: canCall ? [const BoxShadow(color: Color(0x99E0473A), blurRadius: 18)] : const [],
                border: Border.all(color: canCall ? Colors.white30 : Colors.white10),
              ),
              child: Text('DANXOMÈ !', style: inter(13, bold: true, color: canCall ? Colors.white : Colors.white38)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _hand(double width, double cardW) {
    final h = game.human;
    final cards = [...h.hand]..sort((a, b) {
        final sa = a.isZ ? 9 : a.suit.index, sb = b.isZ ? 9 : b.suit.index;
        if (sa != sb) return sa - sb;
        return a.value - b.value;
      });
    final n = cards.length;
    final avail = width - 24 - cardW;
    final step = n <= 1 ? 0.0 : min(cardW * 0.82, avail / (n - 1));
    final total = step * (n - 1) + cardW;
    final left0 = (width - total) / 2;
    final myTurn = _myTurn;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: _handHidden ? 0 : 1,
      child: Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0011)
          ..rotateX(-0.22),
        child: SizedBox(
          key: _handKey,
          height: cardW * 1.4 + 34,
          width: width,
          child: Stack(clipBehavior: Clip.none, children: [
            for (int i = 0; i < n; i++)
              () {
                final c = cards[i];
                final ok = myTurn && game.canPlay(c);
                final mid = (n - 1) / 2;
                final ang = n <= 1 ? 0.0 : (i - mid) * min(0.07, 0.55 / n);
                final dy = ((i - mid).abs() * (n > 1 ? 20 / n : 0)) - (ok ? 24 : 0) + 24;
                return AnimatedPositioned(
                  key: ValueKey(c.id),
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutBack,
                  left: left0 + i * step,
                  top: dy,
                  child: GestureDetector(
                    onTap: () => _tapCard(c),
                    child: Transform.rotate(
                      angle: ang,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: myTurn && !ok ? 0.55 : 1,
                        child: Stack(children: [
                          CardImage(c.asset, width: cardW, glow: ok),
                          if (ok) Positioned.fill(child: Sheen(anim: _sheen, radius: cardW * 0.07)),
                        ]),
                      ),
                    ),
                  ),
                );
              }(),
          ]),
        ),
      ),
    );
  }

  Widget _bigOverlay() => IgnorePointer(
        child: AnimatedBuilder(
          animation: _bigAnim,
          builder: (_, __) {
            final t = _bigAnim.value;
            if (_bigText == null || _bigText!.isEmpty || t == 0 || t == 1) return const SizedBox();
            final scale = t < 0.25 ? 0.4 + (t / 0.25) * 0.8 : 1.2 - (t - 0.25) * 0.2;
            final op = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3);
            return Center(
              child: Opacity(
                opacity: op.clamp(0.0, 1.0),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.002)
                    ..rotateX((1 - min(1.0, t * 4)) * 0.9)
                    ..scale(scale),
                  child: Text(
                    _bigText!,
                    style: cinzel(_bigText!.length <= 3 ? 110 : 44, color: Colors.white).copyWith(
                      shadows: [Shadow(color: _bigColor, blurRadius: 30), Shadow(color: _bigColor, blurRadius: 60)],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );

  Widget _levelPanel() {
    final lv = _lv!;
    final won = _levelWon;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Container(
        color: Colors.black.withValues(alpha: 0.75 * t.clamp(0.0, 1.0)),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(22),
        child: Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0015)
              ..rotateX((1 - t) * 0.8)
              ..scale(0.85 + 0.15 * t),
            child: child,
          ),
        ),
      ),
      child: GlassBox(
        fill: const Color(0xF21E130C),
        border: won ? kGold : kRed,
        radius: 26,
        padding: const EdgeInsets.all(22),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('NIVEAU ${lv.n} · ${lv.king.toUpperCase()}', style: inter(12, color: kGold, bold: true, ls: 2)),
          const SizedBox(height: 8),
          Text(won ? 'Règne conquis !' : 'Défaite…', style: cinzel(30, color: won ? kGold : kCream)),
          const SizedBox(height: 14),
          if (won)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (int i = 0; i < 3; i++)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 500 + i * 350),
                  curve: Curves.elasticOut,
                  builder: (_, v, __) => Transform.scale(
                    scale: i < _levelStars ? v : 1,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: i == 1 ? 14 : 0, left: 4, right: 4),
                      child: Icon(i < _levelStars ? Icons.star_rounded : Icons.star_outline_rounded, color: i < _levelStars ? kGold : Colors.white24, size: i == 1 ? 64 : 52),
                    ),
                  ),
                ),
            ])
          else
            const Icon(Icons.shield_outlined, color: kRed, size: 60),
          const SizedBox(height: 10),
          if (won) ...[
            Text('Tours joués : $_myTurns  ·  Pénalités : $_penalties', style: inter(13, color: kMuted)),
            if (_firstWin) ...[
              const SizedBox(height: 6),
              Text('+$_reward cauris', style: inter(16, color: kGold, bold: true)),
            ],
            if (lv.n < levels.length) ...[
              const SizedBox(height: 6),
              Text('Niveau ${lv.n + 1} débloqué : ${levels[lv.n].king}', style: inter(13, color: kCream, bold: true)),
            ],
          ] else
            Text('Ne lâche rien : les rois aussi ont connu des défaites.', textAlign: TextAlign.center, style: inter(13, color: kMuted)),
          const SizedBox(height: 18),
          GoldButton(won ? 'CONTINUER' : 'RETOUR À LA CARTE', height: 52, fontSize: 16, onTap: () => Navigator.pop(context)),
        ]),
      ),
    );
  }

  Widget _roundPanel() {
    if (_lv != null && _levelDone) return _levelPanel();
    final w = game.roundWinner ?? 0;
    final winner = game.players[w];
    final order = [for (int i = 0; i < game.players.length; i++) i]..sort((a, b) => game.players[a].score - game.players[b].score);
    String title;
    if (widget.tutorial) {
      title = winner.human ? 'Bravo, tu as gagné ta première manche !' : 'Afi gagne cette fois… mais tu connais maintenant les règles !';
    } else if (game.gameOver) {
      final alive = game.activeIdx;
      final champ = alive.isNotEmpty ? game.players[alive.first] : winner;
      title = champ.human ? 'Tu es sacré Roi du Danxomè !' : '${champ.name} est sacré${champ.name == 'Afi' || champ.name == 'Sènami' ? 'e' : ''} Roi du Danxomè';
      if (game.human.out) title = 'Tu es éliminé… ${champ.human ? '' : champ.name} règne.';
    } else {
      title = winner.human ? 'Tu gagnes la manche !' : '${winner.name} gagne la manche';
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Container(
        color: Colors.black.withValues(alpha: 0.72 * t.clamp(0.0, 1.0)),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(22),
        child: Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0015)
              ..rotateX((1 - t) * 0.8)
              ..scale(0.85 + 0.15 * t),
            child: child,
          ),
        ),
      ),
      child: GlassBox(
        fill: const Color(0xF21E130C),
        border: kGold,
        radius: 26,
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.workspace_premium, color: kGold, size: 54),
          const SizedBox(height: 8),
          Text(title, textAlign: TextAlign.center, style: playfair(22)),
          if (winner.human && !game.gameOver) ...[
            const SizedBox(height: 6),
            Text(_roundGain > 0 ? '+$_roundGain cauris' : (_roundGain == 0 ? 'Limite de cauris du jour atteinte' : '…'), style: inter(14, color: kGold, bold: true)),
          ],
          const SizedBox(height: 16),
          for (final i in order)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: i == w ? kGold.withValues(alpha: 0.16) : Colors.black38,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: i == w ? kGold : Colors.white10),
              ),
              child: Row(children: [
                Avatar(game.players[i].name[0], game.players[i].color, size: 34),
                const SizedBox(width: 10),
                Expanded(child: Text(game.players[i].name, style: inter(15, bold: true))),
                Text('+${game.lastRoundPoints[i] ?? 0}', style: inter(12, color: kMuted)),
                const SizedBox(width: 12),
                Text(game.players[i].out ? 'Éliminé' : '${game.players[i].score} pts', style: inter(14, bold: true, color: game.players[i].out ? kRed : kGold)),
              ]),
            ),
          const SizedBox(height: 10),
          if (widget.tutorial)
            GoldButton('TERMINER LE TUTORIEL', height: 54, fontSize: 16, onTap: () => Navigator.pop(context))
          else if (widget.online != null && !game.gameOver)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kGold)),
                const SizedBox(width: 10),
                Text('Prochaine manche dans quelques secondes…', style: inter(13, color: kMuted)),
              ]),
            )
          else if (widget.online != null)
            GoldButton('RETOUR AU MENU', height: 54, fontSize: 16, onTap: () => Navigator.pop(context))
          else if (!game.gameOver)
            GoldButton('MANCHE SUIVANTE', height: 54, fontSize: 16, onTap: () => game.newRound())
          else ...[
            GoldButton('REJOUER', height: 54, fontSize: 16, onTap: () {
              Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TableScreen(opponents: widget.opponents, level: widget.level)));
            }),
            const SizedBox(height: 10),
            TextButton(onPressed: () => Navigator.pop(context), child: Text('Retour au menu', style: inter(14, color: kCream))),
          ],
        ]),
      ),
    );
  }
}

const powersList = <(String, String, String)>[
  ('assets/cards/cau_1.webp', '1 · La Récolte', 'Le joueur suivant pioche 2 cartes (cumulable).'),
  ('assets/cards/tam_7.webp', '7 · Le Tam-tam', 'Le sens du jeu change. À 2 joueurs : tu rejoues.'),
  ('assets/cards/rec_10.webp', '10 · La Pirogue', 'Le joueur suivant passe son tour.'),
  ('assets/cards/cau_11.webp', 'Agojie · Attaque', 'Le suivant pioche 3 cartes, sauf s\'il répond par un 1 ou une Agojie : les attaques se cumulent.'),
  ('assets/cards/rec_12.webp', 'Reine-mère (Kpojito)', 'Se pose sur n\'importe quelle carte. Tu choisis l\'enseigne suivante.'),
  ('assets/cards/cal_13.webp', 'Roi', 'Tu rejoues immédiatement. En dernière carte, tu gagnes.'),
  ('assets/cards/z1.webp', 'Zangbéto (joker)', 'Se pose sur tout et annule toute attaque. Ensuite, tout est permis.'),
];
