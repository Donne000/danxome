import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../game/model.dart';
import '../game/online.dart';
import 'common.dart';

class TableScreen extends StatefulWidget {
  final int opponents;
  final int level;
  final OnlineGame? online;
  const TableScreen({super.key, required this.opponents, required this.level, this.online});
  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> with TickerProviderStateMixin {
  late Game game;
  bool _aiBusy = false;
  int _lastTick = -1;
  int _lastCurrent = -1;
  Timer? _punish;
  bool _awarded = false;

  // overlays
  String? _bigText;
  Color _bigColor = kRed;
  late final AnimationController _bigAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  static const _names = ['Afi', 'Codjo', 'Sènami'];
  static const _colors = [Color(0xFF1F5C45), Color(0xFF2F4E86), Color(0xFF8A5A1C)];

  @override
  void initState() {
    super.initState();
    if (widget.online != null) {
      game = widget.online!;
      _lastTick = game.evTick;
      game.addListener(_onGame);
      return;
    }
    final players = <Player>[Player('Toi', human: true, color: const Color(0xFF7A2E1D))];
    for (int i = 0; i < widget.opponents; i++) {
      players.add(Player(_names[i], level: widget.level, color: _colors[i]));
    }
    game = Game(players);
    game.addListener(_onGame);
    WidgetsBinding.instance.addPostFrameCallback((_) => game.newRound());
  }

  @override
  void dispose() {
    _punish?.cancel();
    game.removeListener(_onGame);
    widget.online?.leave();
    _bigAnim.dispose();
    super.dispose();
  }

  void _flash(String t, Color c) {
    _bigText = t;
    _bigColor = c;
    _bigAnim.forward(from: 0);
  }

  void _onGame() {
    if (!mounted) return;
    if (game.evTick != _lastTick) {
      _lastTick = game.evTick;
      switch (game.lastEv) {
        case Ev.play:
          Sfx.play('card');
          break;
        case Ev.draw:
          Sfx.play('draw');
          break;
        case Ev.attack:
          Sfx.play('attack');
          _flash('+${game.pendingDraw}', kRed);
          break;
        case Ev.reverse:
          Sfx.play('card');
          _flash('⟲', kGold);
          break;
        case Ev.skip:
          Sfx.play('card');
          _flash('PIROGUE', kGold);
          break;
        case Ev.replay:
          Sfx.play('card');
          _flash('REJOUE', kGold);
          break;
        case Ev.queen:
          Sfx.play('card');
          _flash(suitName[game.forcedSuit]!.toUpperCase(), suitColor[game.forcedSuit]!);
          break;
        case Ev.zangbeto:
          Sfx.play('attack', volume: 0.6);
          _flash('ZANGBÉTO', const Color(0xFF8A5A1C));
          break;
        case Ev.danxome:
          Sfx.play('danxome');
          _flash('DANXOMÈ !', kGold);
          break;
        case Ev.penalty:
          Sfx.play('attack', volume: 0.7);
          _flash('+2', kRed);
          break;
        case Ev.win:
          Sfx.play('win');
          _award();
          break;
        case Ev.none:
          break;
      }
    }
    if (game.current != _lastCurrent && !game.roundOver) {
      _lastCurrent = game.current;
      if (game.cur.human) Sfx.play('turn', volume: 0.5);
    }
    setState(() {});
    _scheduleAi();
  }

  Future<void> _award() async {
    if (game.roundWinner == null) return;
    await Store.addGame();
    if (game.players[game.roundWinner!].human) {
      await Store.addCauris(max(10, game.lastRoundGain));
      if (game.gameOver) await Store.addWin();
    }
    _awarded = true;
  }

  void _scheduleAi() {
    if (widget.online != null) return;
    if (_aiBusy || game.roundOver || game.cur.human) return;
    _aiBusy = true;
    final d = 750 + Random().nextInt(650) + (game.replay ? 250 : 0);
    Future.delayed(Duration(milliseconds: d), () {
      _aiBusy = false;
      if (!mounted || game.roundOver || game.cur.human) return;
      game.aiMove();
    });
  }

  bool get _myTurn => !game.roundOver && game.cur.human;

  Future<void> _tapCard(PCard c) async {
    if (!_myTurn || !game.canPlay(c)) {
      if (_myTurn) HapticFeedbackLite.light();
      return;
    }
    Suit? chosen;
    if (c.value == 12) {
      chosen = await _pickSuit();
      if (chosen == null) return;
    }
    game.play(c, chosen: chosen);
    final h = game.human;
    if (widget.online == null && !game.roundOver && h.hand.length == 1 && !h.called) {
      _punish?.cancel();
      _punish = Timer(const Duration(milliseconds: 2600), () {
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

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final cardW = min(size.width * 0.22, 100.0);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _quit();
      },
      child: Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/img/iroko.jpg', fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(radius: 1.0, colors: [Color(0x10000000), Color(0xCC000000)]),
            ),
          ),
          if (game.pile.isNotEmpty)
            SafeArea(
              child: Column(children: [
                _topBar(),
                const SizedBox(height: 6),
                _opponents(),
                Expanded(child: _center(cardW)),
                _actions(),
                const SizedBox(height: 6),
                _hand(size.width, cardW),
                const SizedBox(height: 10),
              ]),
            ),
          _bigOverlay(),
          if (game.roundOver) _roundPanel(),
        ]),
      ),
    );
  }

  Widget _topBar() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: GlassBox(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          radius: 24,
          border: Colors.white10,
          child: Row(children: [
            IconButton(onPressed: _quit, icon: const Icon(Icons.arrow_back_ios_new, size: 20, color: kCream)),
            Expanded(child: Text('Manche ${game.round}  ·  100 pts', textAlign: TextAlign.center, style: inter(14, bold: true))),
            IconButton(
              onPressed: () => Sfx.on = !Sfx.on,
              icon: Icon(Sfx.on ? Icons.volume_up_rounded : Icons.volume_off_rounded, size: 22, color: kCream),
            ),
          ]),
        ),
      );

  Widget _opponents() {
    final ops = [for (int i = 0; i < game.players.length; i++) if (!game.players[i].human) i];
    return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      for (final i in ops) _opp(i),
    ]);
  }

  Widget _opp(int i) {
    final p = game.players[i];
    final active = game.current == i && !game.roundOver;
    return Opacity(
      opacity: p.out ? 0.35 : 1,
      child: SizedBox(
        width: 96,
        child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            Avatar(p.name[0], p.color, size: 56, active: active),
            Positioned(
              right: -8,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: kRed, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white24)),
                child: Text('${p.hand.length}', style: inter(12, bold: true, color: Colors.white)),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Text(p.name, style: inter(12, bold: true)),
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
    final under = game.pile.length >= 2 ? game.pile[game.pile.length - 2] : null;
    final myTurn = _myTurn;
    final mustDraw = myTurn && game.playable(game.human).isEmpty;
    final w = cardW * 1.15;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
        // pioche
        GestureDetector(
          onTap: myTurn ? game.draw : null,
          child: Column(children: [
            SizedBox(
              width: w + 8,
              height: w * 1.4 + 8,
              child: Stack(children: [
                for (int k = 0; k < 3; k++)
                  Positioned(left: k * 2.5, top: k * 2.5, child: CardImage(Store.back, width: w, glow: k == 2 && mustDraw)),
              ]),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
              child: Text(game.pendingDraw > 0 && myTurn ? 'PRENDRE +${game.pendingDraw}' : (game.hasDrawn && myTurn ? 'PASSER' : 'PIOCHE · ${game.drawPile.length}'),
                  style: inter(11, bold: true, color: (mustDraw || game.pendingDraw > 0) && myTurn ? kGold : kCream)),
            ),
          ]),
        ),
        const SizedBox(width: 26),
        // marché
        Column(children: [
          SizedBox(
            width: w * 1.25,
            height: w * 1.4 + 14,
            child: Stack(alignment: Alignment.center, children: [
              if (under != null) Transform.rotate(angle: _rot(under.id), child: CardImage(under.asset, width: w)),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (child, a) => ScaleTransition(scale: Tween(begin: 1.6, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: child)),
                child: Transform.rotate(key: ValueKey(top.id), angle: _rot(top.id), child: CardImage(top.asset, width: w)),
              ),
            ]),
          ),
          const SizedBox(height: 6),
          Text('MARCHÉ', style: inter(10, color: kGold, bold: true, ls: 3)),
        ]),
      ]),
      const SizedBox(height: 14),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 6, children: [
        if (game.forcedSuit != null) _chip('Enseigne : ${suitName[game.forcedSuit]}', suitColor[game.forcedSuit]!),
        if (game.free) _chip('Zangbéto : tout est permis', const Color(0xFF8A5A1C)),
        if (game.pendingDraw > 0) _chip('Attaque : +${game.pendingDraw}', kRed),
        _chip(game.dir == 1 ? 'Sens ↻' : 'Sens ↺', Colors.black54),
      ]),
      const SizedBox(height: 10),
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
                ? (game.message.isNotEmpty && !game.message.startsWith('Tu pioches') ? '${game.message}  ·  À toi !' : (mustDraw ? 'Aucune carte possible : pioche' : 'C\'est ton tour'))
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
        GestureDetector(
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
    return SizedBox(
      height: cardW * 1.4 + 30,
      width: width,
      child: Stack(clipBehavior: Clip.none, children: [
        for (int i = 0; i < n; i++)
          () {
            final c = cards[i];
            final ok = myTurn && game.canPlay(c);
            final mid = (n - 1) / 2;
            final ang = n <= 1 ? 0.0 : (i - mid) * min(0.06, 0.5 / n);
            final dy = ((i - mid).abs() * (n > 1 ? 18 / n : 0)) - (ok ? 22 : 0) + 22;
            return AnimatedPositioned(
              key: ValueKey(c.id),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              left: left0 + i * step,
              top: dy,
              child: GestureDetector(
                onTap: () => _tapCard(c),
                child: Transform.rotate(
                  angle: ang,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: myTurn && !ok ? 0.55 : 1,
                    child: CardImage(c.asset, width: cardW, glow: ok),
                  ),
                ),
              ),
            );
          }(),
      ]),
    );
  }

  Widget _bigOverlay() => IgnorePointer(
        child: AnimatedBuilder(
          animation: _bigAnim,
          builder: (_, __) {
            final t = _bigAnim.value;
            if (_bigText == null || t == 0 || t == 1) return const SizedBox();
            final scale = t < 0.25 ? 0.4 + (t / 0.25) * 0.8 : 1.2 - (t - 0.25) * 0.2;
            final op = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3);
            return Center(
              child: Opacity(
                opacity: op.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: scale,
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

  Widget _roundPanel() {
    final w = game.roundWinner ?? 0;
    final winner = game.players[w];
    final order = [for (int i = 0; i < game.players.length; i++) i]..sort((a, b) => game.players[a].score - game.players[b].score);
    String title;
    if (game.gameOver) {
      final alive = game.activeIdx;
      final champ = alive.isNotEmpty ? game.players[alive.first] : winner;
      title = champ.human ? 'Tu es sacré Roi du Danxomè !' : '${champ.name} est sacré${champ.name == 'Afi' || champ.name == 'Sènami' ? 'e' : ''} Roi du Danxomè';
      if (game.human.out) title = 'Tu es éliminé… ${champ.human ? '' : champ.name} règne.';
    } else {
      title = winner.human ? 'Tu gagnes la manche !' : '${winner.name} gagne la manche';
    }
    return Container(
      color: Colors.black.withValues(alpha: 0.72),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(22),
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
            Text('+${max(10, game.lastRoundGain)} cauris', style: inter(14, color: kGold, bold: true)),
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
          if (widget.online != null && !game.gameOver)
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
            GoldButton('MANCHE SUIVANTE', height: 54, fontSize: 16, onTap: () {
              _awarded = false;
              game.newRound();
            })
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

class HapticFeedbackLite {
  static void light() {}
}
