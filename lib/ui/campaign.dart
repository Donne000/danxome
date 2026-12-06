import 'dart:math';
import 'package:flutter/material.dart';
import '../game/levels.dart';
import 'common.dart';
import 'table.dart';
import 'voice.dart';
import 'royal_shop.dart';
import '../game/account.dart';
import '../game/pay.dart' show kPlayStore;

class CampaignScreen extends StatefulWidget {
  const CampaignScreen({super.key});
  @override
  State<CampaignScreen> createState() => _CampaignScreenState();
}

class _CampaignScreenState extends State<CampaignScreen> with SingleTickerProviderStateMixin {
  Map<int, int> _stars = {};
  Set<int> _open = {};
  int _lives = 5, _cauris = 0, _next = 0;
  bool _chest = false;
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    Account.refresh().then((_) {
      if (mounted) _load2();
    });
    await _load2();
  }

  Future<void> _load2() async {
    final s = await Progress.stars();
    final o = <int>{};
    for (final l in levels) {
      if (await Progress.isOpen(l.n)) o.add(l.n);
    }
    final lv = await Progress.lives();
    final nx = await Progress.nextLifeIn();
    final c = await Store.cauris();
    final ch = await Progress.chestReady();
    if (!mounted) return;
    setState(() {
      _stars = s;
      _open = o;
      _lives = lv;
      _next = nx;
      _cauris = c;
      _chest = ch;
    });
  }

  int get _current {
    for (final l in levels) {
      if ((_stars[l.n] ?? 0) == 0 && _open.contains(l.n)) return l.n;
    }
    return levels.last.n;
  }

  Future<void> _openChest() async {
    final r = await Account.act('chest');
    if (r['error'] != null) {
      _toast(r['error'].toString());
      _load();
      return;
    }
    final gain = (r['gain'] as num?)?.toInt() ?? 0;
    Sfx.play('win');
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1E130C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: kGold)),
        title: Text('Coffre du jour', style: playfair(22), textAlign: TextAlign.center),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.redeem, color: kGold, size: 64),
          const SizedBox(height: 10),
          Text('+$gain cauris', style: cinzel(28, color: kGold)),
          const SizedBox(height: 6),
          Text('Reviens demain pour un nouveau coffre.', style: inter(13, color: kMuted), textAlign: TextAlign.center),
        ]),
      ),
    );
    _load();
  }

  Future<void> _refill() async {
    final r = await Account.act('refill');
    if (r['error'] == null) {
      await Progress.refill();
      Sfx.play('turn');
    } else {
      _toast(r['error'].toString());
    }
    _load();
  }

  Future<void> _shop() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RoyalShopScreen()));
    _load();
  }

  void _toast(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t, style: inter(14)), backgroundColor: const Color(0xFF3A140C)));

  void _openLevel(LevelDef l) {
    final open = _open.contains(l.n);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E130C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            _medal(l, 86, open: open, done: (_stars[l.n] ?? 0) > 0),
            const SizedBox(height: 10),
            Text('NIVEAU ${l.n}', style: inter(12, color: kGold, bold: true, ls: 3)),
            Text(l.king.toUpperCase(), style: cinzel(28)),
            Text('${l.dates}  ·  ${l.title}', style: playfair(15, italic: true, color: kGold)),
            const SizedBox(height: 8),
            _starsRow(_stars[l.n] ?? 0, 26),
            const SizedBox(height: 14),
            Text(l.story, textAlign: TextAlign.center, style: inter(14).copyWith(height: 1.5)),
            const SizedBox(height: 14),
            GlassBox(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                const Icon(Icons.bolt, color: kGold),
                const SizedBox(width: 10),
                Expanded(child: Text(l.twist, style: inter(13, bold: true))),
              ]),
            ),
            const SizedBox(height: 8),
            Text('★ Gagner   ★★ en moins de 12 tours   ★★★ sans pénalité', style: inter(11, color: kMuted)),
            const SizedBox(height: 16),
            if (open) ...[
              if (_lives > 0)
                GoldButton('JOUER  ·  1 ♥', height: 54, fontSize: 17, onTap: () async {
                  Navigator.pop(ctx);
                  await Progress.useLife();
                  if (!mounted) return;
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TableScreen(opponents: l.opponents, level: l.ai, campaign: l)));
                  _load();
                })
              else ...[
                Text('Plus de vies ! Prochaine vie dans $_next min.', style: inter(14, color: kRed, bold: true)),
                const SizedBox(height: 10),
                GoldButton('RECHARGER 5 ♥  ·  50 cauris', height: 50, fontSize: 15, onTap: () {
                  Navigator.pop(ctx);
                  _refill();
                }),
              ],
            ] else ...[
              Text('Gagne le niveau ${l.n - 1} pour l\'ouvrir gratuitement,\nou débloque-le tout de suite.', textAlign: TextAlign.center, style: inter(13, color: kMuted)),
              const SizedBox(height: 12),
              GoldButton('DÉBLOQUER  ·  ${l.unlockPrice} cauris', height: 52, fontSize: 16, onTap: () async {
                final r = await Account.act('unlock', {'level': l.n});
                if (r['error'] == null) {
                  Sfx.play('win');
                  Voice.say('level', force: true);
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _load();
                } else {
                  if (ctx.mounted) Navigator.pop(ctx);
                  _toast(r['error'] == 'Pas assez de cauris' ? 'Pas assez de cauris. Joue les niveaux ouverts ou ouvre le coffre du jour !' : r['error'].toString());
                }
              }),
              if (!kPlayStore) const SizedBox(height: 10),
              if (!kPlayStore) GestureDetector(
                onTap: () {
                  Navigator.pop(ctx);
                  _shop();
                },
                child: Container(
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(25), border: Border.all(color: kGold)),
                  child: Text('👑  Royaume complet · 3 000 F', style: inter(15, bold: true, color: kGold)),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _starsRow(int s, double size) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (int i = 0; i < 3; i++) Icon(i < s ? Icons.star_rounded : Icons.star_outline_rounded, color: i < s ? kGold : Colors.white24, size: size),
      ]);

  Widget _medal(LevelDef l, double size, {required bool open, required bool done, bool current = false}) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (_, child) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: open ? [const Color(0xFF7A2E1D), const Color(0xFF2A0F08)] : [const Color(0xFF3A3530), const Color(0xFF141210)],
          ),
          border: Border.all(color: open ? kGold : Colors.white24, width: current ? 4 : 3),
          boxShadow: [
            const BoxShadow(color: Colors.black87, blurRadius: 14, offset: Offset(0, 8)),
            if (current) BoxShadow(color: kGold.withValues(alpha: 0.3 + 0.5 * _pulse.value), blurRadius: 30, spreadRadius: 4),
          ],
        ),
        child: child,
      ),
      child: ClipOval(
        child: Stack(alignment: Alignment.center, children: [
          if (l.emblem != null)
            Padding(
              padding: EdgeInsets.all(size * 0.14),
              child: Opacity(opacity: open ? 1 : 0.3, child: Image.asset(l.emblem!, fit: BoxFit.contain)),
            )
          else
            Text(_roman(l.n), style: cinzel(size * 0.3, color: open ? kGold : Colors.white30)),
          if (!open) Icon(Icons.lock_rounded, color: Colors.white70, size: size * 0.34),
        ]),
      ),
    );
  }

  static String _roman(int n) => const ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII'][n - 1];

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    const rowH = 150.0;
    final xs = [0.5, 0.25, 0.5, 0.75];
    Offset pos(int i) => Offset(w * xs[i % 4], 90 + i * rowH);
    final total = levels.length;
    final starsTotal = _stars.values.fold<int>(0, (a, b) => a + b);
    final cur = _current;
    return Scaffold(
      body: Backdrop(
        image: 'assets/img/tissu.jpg',
        dark: 0.85,
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
              child: Row(children: [
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_ios_new, color: kCream)),
                Expanded(child: Text('Les 12 règnes', style: playfair(22))),
                _pill(Icons.favorite, '$_lives', kRed, onTap: _lives < Progress.maxLives ? _refill : null),
                const SizedBox(width: 6),
                _pill(Icons.circle, '$_cauris', kGold, onTap: _shop),
                const SizedBox(width: 6),
                _pill(Icons.star_rounded, '$starsTotal/${total * 3}', kGold),
              ]),
            ),
            if (_chest)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: GestureDetector(
                  onTap: _openChest,
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, child) => Transform.scale(scale: 1 + 0.03 * _pulse.value, child: child),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFF2C863), kGold2]),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(children: [
                        const Icon(Icons.redeem, color: kDark),
                        const SizedBox(width: 10),
                        Expanded(child: Text('Coffre du jour disponible !', style: inter(14, bold: true, color: kDark))),
                        Text('OUVRIR', style: inter(13, bold: true, color: kDark, ls: 1)),
                      ]),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: SingleChildScrollView(
                child: SizedBox(
                  height: 90 + total * rowH,
                  child: Stack(children: [
                    Positioned.fill(child: CustomPaint(painter: _PathPainter([for (int i = 0; i < total; i++) pos(i)], _open.length))),
                    for (int i = 0; i < total; i++)
                      () {
                        final l = levels[i];
                        final p = pos(i);
                        final open = _open.contains(l.n);
                        return Positioned(
                          left: p.dx - 60,
                          top: p.dy - 44,
                          width: 120,
                          child: GestureDetector(
                            onTap: () => _openLevel(l),
                            child: Column(children: [
                              _medal(l, 78, open: open, done: (_stars[l.n] ?? 0) > 0, current: l.n == cur && open),
                              const SizedBox(height: 4),
                              _starsRow(_stars[l.n] ?? 0, 18),
                              Text(l.king, style: inter(13, bold: true, color: open ? kCream : kMuted)),
                              Text(l.dates, style: inter(10, color: kMuted)),
                            ]),
                          ),
                        );
                      }(),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pill(IconData ic, String t, Color c, {VoidCallback? onTap}) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
          child: Row(children: [Icon(ic, color: c, size: 14), const SizedBox(width: 4), Text(t, style: inter(12, bold: true))]),
        ),
      );
}

class _PathPainter extends CustomPainter {
  final List<Offset> pts;
  final int openCount;
  _PathPainter(this.pts, this.openCount);
  @override
  void paint(Canvas canvas, Size size) {
    for (int i = 0; i < pts.length - 1; i++) {
      final a = pts[i], b = pts[i + 1];
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx, a.dy + 70, b.dx, b.dy - 70, b.dx, b.dy);
      final lit = i + 1 < openCount;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = lit ? kGold.withValues(alpha: 0.75) : Colors.white12;
      // pointillés
      for (final m in path.computeMetrics()) {
        double d = 0;
        while (d < m.length) {
          canvas.drawPath(m.extractPath(d, min(d + 14, m.length)), paint);
          d += 24;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PathPainter old) => old.openCount != openCount;
}
