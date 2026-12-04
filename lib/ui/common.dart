import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kGold = Color(0xFFE2B04A);
const kGold2 = Color(0xFFC8922F);
const kDark = Color(0xFF120C08);
const kCream = Color(0xFFF4EAD6);
const kRed = Color(0xFFB8322A);
const kGreen = Color(0xFF2E8B57);
const kMuted = Color(0xFFBFAE96);

TextStyle cinzel(double size, {Color color = kCream, FontWeight w = FontWeight.w900, double ls = 2}) =>
    TextStyle(fontFamily: 'Cinzel', fontSize: size, color: color, fontWeight: w, letterSpacing: ls);
TextStyle playfair(double size, {Color color = kCream, bool italic = false}) => TextStyle(
    fontFamily: 'Playfair',
    fontSize: size,
    color: color,
    fontWeight: italic ? FontWeight.w400 : FontWeight.w700,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal);
TextStyle inter(double size, {Color color = kCream, bool bold = false, double ls = 0}) => TextStyle(
    fontFamily: 'Inter', fontSize: size, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, letterSpacing: ls);

class Sfx {
  static final Map<String, AudioPlayer> _p = {};
  static bool on = true;
  static Future<void> play(String name, {double volume = 0.9}) async {
    if (!on) return;
    try {
      final pl = _p.putIfAbsent(name, () => AudioPlayer()..setReleaseMode(ReleaseMode.stop));
      await pl.stop();
      await pl.setVolume(volume);
      await pl.play(AssetSource('sfx/$name.wav'));
    } catch (_) {}
  }
}

class Store {
  static Future<int> cauris() async => (await SharedPreferences.getInstance()).getInt('cauris') ?? 500;
  static Future<void> addCauris(int n) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setInt('cauris', (sp.getInt('cauris') ?? 500) + n);
  }
  static Future<bool> spend(int n) async {
    final sp = await SharedPreferences.getInstance();
    final c = sp.getInt('cauris') ?? 500;
    if (c < n) return false;
    await sp.setInt('cauris', c - n);
    return true;
  }
  static Future<bool> registered() async => (await SharedPreferences.getInstance()).getBool('registered') ?? false;
  static Future<int> avatarColor() async => (await SharedPreferences.getInstance()).getInt('avatar') ?? 0xFF7A2E1D;
  static Future<void> register(String name, int color, String phone) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('name', name);
    await sp.setInt('avatar', color);
    await sp.setString('phone', phone);
    await sp.setBool('registered', true);
    if (!sp.containsKey('player_id')) {
      await sp.setString('player_id', 'DX${DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}');
    }
  }
  static Future<String> name() async => (await SharedPreferences.getInstance()).getString('name') ?? 'Joueur';
  static Future<void> setName(String n) async => (await SharedPreferences.getInstance()).setString('name', n);
  static String back = 'assets/cards/dos.webp';
  static Future<void> loadBack() async => back = (await SharedPreferences.getInstance()).getString('back') ?? 'assets/cards/dos.webp';
  static Future<void> setBack(String a) async {
    back = a;
    await (await SharedPreferences.getInstance()).setString('back', a);
  }
  static Future<List<String>> owned() async => (await SharedPreferences.getInstance()).getStringList('owned') ?? ['assets/cards/dos.webp'];
  static Future<bool> buy(String asset, int price) async {
    final sp = await SharedPreferences.getInstance();
    final c = sp.getInt('cauris') ?? 500;
    if (c < price) return false;
    await sp.setInt('cauris', c - price);
    final o = sp.getStringList('owned') ?? ['assets/cards/dos.webp'];
    if (!o.contains(asset)) o.add(asset);
    await sp.setStringList('owned', o);
    return true;
  }
  static Future<int> games() async => (await SharedPreferences.getInstance()).getInt('games') ?? 0;
  static Future<void> addGame() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setInt('games', (sp.getInt('games') ?? 0) + 1);
  }
  static Future<int> wins() async => (await SharedPreferences.getInstance()).getInt('wins') ?? 0;
  static Future<void> addWin() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setInt('wins', (sp.getInt('wins') ?? 0) + 1);
  }
}

class Backdrop extends StatelessWidget {
  final String image;
  final double dark;
  final Widget child;
  const Backdrop({super.key, required this.image, this.dark = 0.55, required this.child});
  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      Image.asset(image, fit: BoxFit.cover),
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              kDark.withValues(alpha: dark),
              kDark.withValues(alpha: dark * 0.6),
              const Color(0xFF0B0705).withValues(alpha: 0.97),
            ],
            stops: const [0, 0.45, 1],
          ),
        ),
      ),
      child,
    ]);
  }
}

class GoldButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final double height;
  final double fontSize;
  final IconData? icon;
  const GoldButton(this.label, {super.key, this.onTap, this.height = 60, this.fontSize = 20, this.icon});
  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: enabled ? 1 : 0.45,
        child: Container(
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height / 2),
            gradient: const LinearGradient(colors: [Color(0xFFF2C863), kGold2], begin: Alignment.topCenter, end: Alignment.bottomCenter),
            boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.45), blurRadius: 24), const BoxShadow(color: Colors.black54, blurRadius: 12, offset: Offset(0, 6))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, color: const Color(0xFF2A1606), size: fontSize + 4), const SizedBox(width: 8)],
            Text(label, style: inter(fontSize, color: const Color(0xFF2A1606), bold: true, ls: 1.5)),
          ]),
        ),
      ),
    );
  }
}

class GlassBox extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color border;
  final Color fill;
  const GlassBox({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.radius = 20, this.border = const Color(0x55E2B04A), this.fill = const Color(0x73000000)});
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(radius), border: Border.all(color: border)),
        child: child,
      );
}

class Avatar extends StatelessWidget {
  final String initial;
  final Color color;
  final double size;
  final bool active;
  const Avatar(this.initial, this.color, {super.key, this.size = 52, this.active = false});
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.black, 0.55)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: active ? const Color(0xFF4ADE80) : kGold, width: active ? 3 : 2),
          boxShadow: active ? [const BoxShadow(color: Color(0xAA4ADE80), blurRadius: 18)] : const [],
        ),
        child: Text(initial, style: playfair(size * 0.42)),
      );
}

class CardImage extends StatelessWidget {
  final String asset;
  final double width;
  final bool glow;
  const CardImage(this.asset, {super.key, required this.width, this.glow = false});
  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: width * 1.4,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * 0.07),
          boxShadow: [
            const BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 5)),
            if (glow) BoxShadow(color: kGold.withValues(alpha: 0.85), blurRadius: 18, spreadRadius: 1),
          ],
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(width * 0.07), child: Image.asset(asset, fit: BoxFit.cover, gaplessPlayback: true)),
      );
}
