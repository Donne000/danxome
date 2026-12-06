import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../game/model.dart';
import 'common.dart';

/// Mode hologramme : 4 vues pour une pyramide transparente posée sur l'écran.
/// L'image semble flotter au-dessus du téléphone.
class HologramScreen extends StatefulWidget {
  /// Si une partie est donnée, on affiche sa carte du marché en direct ; sinon une démo.
  final Game? game;
  const HologramScreen({super.key, this.game});
  @override
  State<HologramScreen> createState() => _HologramScreenState();
}

class _HologramScreenState extends State<HologramScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();
  static const _demo = [
    'assets/cards/z1.webp', 'assets/cards/cal_11.webp', 'assets/cards/cal_13.webp', 'assets/cards/cal_1.webp',
    'assets/cards/z2.webp', 'assets/cards/cal_12.webp', 'assets/cards/cal_7.webp',
  ];
  int _i = 0;
  bool _mirror = false;
  bool _help = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    _spin.addStatusListener((_) {});
    _spin.addListener(_tick);
    widget.game?.addListener(_onGame);
    Future.delayed(const Duration(seconds: 6), () {
      if (mounted) setState(() => _help = false);
    });
  }

  double _last = 0;
  void _tick() {
    if (_spin.value < _last && widget.game == null) setState(() => _i = (_i + 1) % _demo.length);
    _last = _spin.value;
  }

  void _onGame() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.game?.removeListener(_onGame);
    _spin.dispose();
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  String get _asset {
    final g = widget.game;
    if (g != null && g.pile.isNotEmpty) return g.top.asset;
    return _demo[_i];
  }

  Widget _view(double s) {
    return AnimatedBuilder(
      animation: _spin,
      builder: (_, __) {
        final t = _spin.value;
        final angle = sin(t * 2 * pi) * 0.9; // la carte pivote doucement
        final bob = sin(t * 4 * pi) * s * 0.03;
        return SizedBox(
          width: s,
          height: s,
          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            Transform.translate(
              offset: Offset(0, bob),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.002)
                  ..rotateY(angle),
                child: Container(
                  decoration: BoxDecoration(boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.35), blurRadius: s * 0.12)]),
                  child: CardImage(_asset, width: s * 0.46),
                ),
              ),
            ),
            SizedBox(height: s * 0.05),
            Text('DANXOMÈ', style: cinzel(s * 0.1, color: kGold, ls: 2)),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final side = min(size.width, size.height);
    final s = side * 0.36; // taille de chaque vue
    final v = _view(s);
    // Le haut de chaque image pointe vers le centre de l'écran.
    Widget at(Alignment a, int turns) => Align(
          alignment: a,
          child: Transform.flip(flipX: _mirror, child: RotatedBox(quarterTurns: turns, child: v)),
        );
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => Navigator.pop(context),
        onLongPress: () => setState(() => _mirror = !_mirror),
        onTap: () => setState(() => _help = !_help),
        child: Stack(children: [
          Center(
            child: SizedBox(
              width: side,
              height: side,
              child: Stack(children: [
                at(Alignment.bottomCenter, 0),
                at(Alignment.topCenter, 2),
                at(Alignment.centerLeft, 1),
                at(Alignment.centerRight, 3),
                // repère pour poser la pointe de la pyramide
                Center(child: Container(width: 8, height: 8, decoration: BoxDecoration(color: Colors.white24, shape: BoxShape.circle))),
              ]),
            ),
          ),
          if (_help)
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: Text(
                'Pose la pyramide, pointe en bas, sur le point au centre.\n'
                'Baisse la lumière de la pièce et monte la luminosité.\n'
                'Double-tape : quitter · Appui long : miroir',
                textAlign: TextAlign.center,
                style: inter(12, color: Colors.white54),
              ),
            ),
        ]),
      ),
    );
  }
}
