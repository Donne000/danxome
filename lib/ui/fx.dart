import 'dart:math';
import 'package:flutter/material.dart';
import 'common.dart';

/// Une carte qui vole d'un point à un autre en arc, avec rotation et retournement 3D.
class FlyerData {
  final int id;
  final String face;
  final String back;
  final bool flip; // part de dos et se retourne
  final bool faceDown; // reste de dos (cartes reçues par un adversaire)
  final Rect from, to;
  final int delayMs;
  final double rotFrom, rotTo;
  FlyerData({required this.id, required this.face, required this.back, required this.from, required this.to,
      this.flip = false, this.faceDown = false, this.delayMs = 0, this.rotFrom = 0, this.rotTo = 0});
}

class Flyer extends StatefulWidget {
  final FlyerData d;
  final VoidCallback onDone;
  final int durationMs;
  const Flyer({super.key, required this.d, required this.onDone, this.durationMs = 520});
  @override
  State<Flyer> createState() => _FlyerState();
}

class _FlyerState extends State<Flyer> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.durationMs));
  bool started = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.d.delayMs), () {
      if (!mounted) return;
      setState(() => started = true);
      c.forward().whenComplete(widget.onDone);
    });
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!started) return const SizedBox.shrink();
    final d = widget.d;
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) {
        final t = Curves.easeInOutCubic.transform(c.value);
        final w = d.from.width + (d.to.width - d.from.width) * t;
        final h = w * 1.4;
        final cx = d.from.center.dx + (d.to.center.dx - d.from.center.dx) * t;
        final lift = sin(pi * t) * min(140.0, (d.to.center - d.from.center).distance * 0.35);
        final cy = d.from.center.dy + (d.to.center.dy - d.from.center.dy) * t - lift;
        final scale = 1 + sin(pi * t) * 0.18;
        final rot = d.rotFrom + (d.rotTo - d.rotFrom) * t + sin(pi * t) * 0.35;
        // retournement
        double ry = 0;
        bool showFace = !d.faceDown;
        if (d.flip) {
          final ft = ((t - 0.25) / 0.55).clamp(0.0, 1.0);
          ry = pi * (1 - ft);
          showFace = ry < pi / 2;
        }
        final m = Matrix4.identity()
          ..setEntry(3, 2, 0.0016)
          ..rotateZ(rot)
          ..rotateY(showFace ? ry : ry - pi)
          ..scale(scale);
        return Stack(clipBehavior: Clip.none, children: [Positioned(
          left: cx - w / 2,
          top: cy - h / 2,
          child: IgnorePointer(
            child: Transform(
              alignment: Alignment.center,
              transform: m,
              child: Container(
                width: w,
                height: h,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(w * 0.07),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 10 + 22 * sin(pi * t), offset: Offset(0, 6 + 26 * sin(pi * t)))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(w * 0.07),
                  child: Image.asset(showFace ? d.face : d.back, fit: BoxFit.cover, gaplessPlayback: true),
                ),
              ),
            ),
          ),
        )]);
      },
    );
  }
}

enum BurstKind { sparks, smoke, gold, confetti, rays }

class BurstData {
  final int id;
  final BurstKind kind;
  final Offset at;
  BurstData(this.id, this.kind, this.at);
}

class Burst extends StatefulWidget {
  final BurstData d;
  final VoidCallback onDone;
  const Burst({super.key, required this.d, required this.onDone});
  @override
  State<Burst> createState() => _BurstState();
}

class _P {
  double x, y, vx, vy, r, rot, vr;
  Color c;
  _P(this.x, this.y, this.vx, this.vy, this.r, this.c, this.rot, this.vr);
}

class _BurstState extends State<Burst> with SingleTickerProviderStateMixin {
  late final AnimationController c;
  final List<_P> ps = [];
  final rnd = Random();

  @override
  void initState() {
    super.initState();
    final k = widget.d.kind;
    final dur = k == BurstKind.confetti ? 3200 : (k == BurstKind.smoke ? 1600 : 1100);
    c = AnimationController(vsync: this, duration: Duration(milliseconds: dur));
    final n = {BurstKind.sparks: 46, BurstKind.smoke: 26, BurstKind.gold: 40, BurstKind.confetti: 120, BurstKind.rays: 24}[k]!;
    for (int i = 0; i < n; i++) {
      final a = rnd.nextDouble() * 2 * pi;
      switch (k) {
        case BurstKind.sparks:
          final s = 180 + rnd.nextDouble() * 420;
          ps.add(_P(0, 0, cos(a) * s, sin(a) * s - 120, 1.5 + rnd.nextDouble() * 2.5,
              [const Color(0xFFFF5A36), const Color(0xFFFFB347), const Color(0xFFFFE08A)][i % 3], 0, 0));
          break;
        case BurstKind.smoke:
          final s = 30 + rnd.nextDouble() * 90;
          ps.add(_P(rnd.nextDouble() * 40 - 20, rnd.nextDouble() * 20, cos(a) * s, sin(a) * s - 60, 18 + rnd.nextDouble() * 26,
              [const Color(0xFF3A2A45), const Color(0xFF5A3A2A), const Color(0xFF2A2A2A)][i % 3], 0, 0));
          break;
        case BurstKind.gold:
          final s = 90 + rnd.nextDouble() * 260;
          ps.add(_P(0, 0, cos(a) * s, sin(a) * s, 1.5 + rnd.nextDouble() * 3, i % 2 == 0 ? kGold : const Color(0xFFFFF1C2), 0, 0));
          break;
        case BurstKind.confetti:
          ps.add(_P(rnd.nextDouble() * 1.0, -0.05 - rnd.nextDouble() * 0.4, (rnd.nextDouble() - 0.5) * 0.15, 0.25 + rnd.nextDouble() * 0.35,
              4 + rnd.nextDouble() * 5, [kGold, kRed, kGreen, kCream, const Color(0xFF2F5E9E)][i % 5], rnd.nextDouble() * 6, (rnd.nextDouble() - 0.5) * 12));
          break;
        case BurstKind.rays:
          ps.add(_P(0, 0, cos(a), sin(a), 0, kGold, a, 0));
          break;
      }
    }
    c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(animation: c, builder: (_, __) => CustomPaint(size: Size.infinite, painter: _BurstPainter(widget.d, ps, c.value, c.duration!.inMilliseconds / 1000))),
      );
}

class _BurstPainter extends CustomPainter {
  final BurstData d;
  final List<_P> ps;
  final double t, secs;
  _BurstPainter(this.d, this.ps, this.t, this.secs);

  @override
  void paint(Canvas canvas, Size size) {
    final time = t * secs;
    final fade = (1 - t).clamp(0.0, 1.0);
    final p = Paint();
    switch (d.kind) {
      case BurstKind.sparks:
      case BurstKind.gold:
        for (final q in ps) {
          final x = d.at.dx + q.vx * time;
          final y = d.at.dy + q.vy * time + 380 * time * time;
          p.color = q.c.withValues(alpha: fade);
          p.maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
          canvas.drawCircle(Offset(x, y), q.r * (0.5 + fade), p);
          p.maskFilter = null;
          canvas.drawLine(Offset(x, y), Offset(x - q.vx * 0.03, y - q.vy * 0.03), p..strokeWidth = q.r * 0.8);
        }
        if (d.kind == BurstKind.gold) {
          p
            ..color = kGold.withValues(alpha: 0.6 * fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4 * fade;
          canvas.drawCircle(d.at, 40 + 220 * t, p);
          p.style = PaintingStyle.fill;
        }
        break;
      case BurstKind.smoke:
        for (final q in ps) {
          final x = d.at.dx + q.x + q.vx * time;
          final y = d.at.dy + q.y + q.vy * time;
          p
            ..color = q.c.withValues(alpha: 0.55 * fade * (t < 0.15 ? t / 0.15 : 1))
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
          canvas.drawCircle(Offset(x, y), q.r * (1 + t * 1.6), p);
        }
        break;
      case BurstKind.confetti:
        for (final q in ps) {
          final x = (q.x + q.vx * time + sin(time * 3 + q.rot) * 0.03) * size.width;
          final y = (q.y + q.vy * time) * size.height;
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(q.rot + q.vr * time);
          p.color = q.c.withValues(alpha: t > 0.8 ? (1 - t) / 0.2 : 1);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: q.r * 1.4, height: q.r * 0.7 * (0.3 + 0.7 * cos(time * 8 + q.rot).abs())), p);
          canvas.restore();
        }
        break;
      case BurstKind.rays:
        for (final q in ps) {
          p
            ..shader = null
            ..color = kGold.withValues(alpha: 0.5 * fade)
            ..strokeWidth = 3;
          final r0 = 30 + 80 * t, r1 = 60 + 260 * t;
          canvas.drawLine(d.at + Offset(q.vx * r0, q.vy * r0), d.at + Offset(q.vx * r1, q.vy * r1), p);
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter old) => true;
}

/// Reflet lumineux qui balaie une carte jouable.
class Sheen extends StatelessWidget {
  final Animation<double> anim;
  final double radius;
  const Sheen({super.key, required this.anim, required this.radius});
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: anim,
          builder: (_, __) {
            final x = -1.6 + anim.value * 3.2;
            return ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment(x - 0.5, -1),
                    end: Alignment(x + 0.5, 1),
                    colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.32), Colors.white.withValues(alpha: 0)],
                    stops: const [0.35, 0.5, 0.65],
                  ),
                ),
              ),
            );
          },
        ),
      );
}
