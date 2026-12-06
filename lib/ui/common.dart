import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import '../game/account.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sfx_stub.dart' if (dart.library.js_interop) 'sfx_web.dart';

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
  /// Version web : débloque le son (à appeler pendant un toucher).
  static void unlock() => unlockWebAudio();
  static Future<void> play(String name, {double volume = 0.9}) async {
    if (!on) return;
    if (playWeb(name, volume)) return; // version web
    try {
      final pl = _p.putIfAbsent(name, () => AudioPlayer()..setReleaseMode(ReleaseMode.stop));
      await pl.stop();
      await pl.setVolume(volume);
      await pl.play(AssetSource('sfx/$name.wav'));
    } catch (_) {}
  }
}

class Store {
  // Les valeurs viennent du compte serveur (Account) ; le téléphone n'en garde qu'une copie.
  static Future<int> cauris() async => Account.cauris;
  static Future<bool> registered() async {
    await Account.load();
    return Account.hasAccount;
  }
  static Future<int> avatarColor() async => (await SharedPreferences.getInstance()).getInt('avatar') ?? 0xFF7A2E1D;
  static Future<String> name() async => Account.profile['name']?.toString() ?? (await SharedPreferences.getInstance()).getString('name') ?? 'Joueur';
  static Future<String?> setName(String n) async => (await Account.act('name', {'name': n}))['error']?.toString();
  static String back = 'assets/cards/dos.webp';
  static Future<void> loadBack() async {
    await Account.load();
    back = Account.profile['back']?.toString() ?? (await SharedPreferences.getInstance()).getString('back') ?? 'assets/cards/dos.webp';
  }
  static Future<List<String>> owned() async => Account.owned;
  /// Achète (si besoin) puis équipe un dos de cartes. Renvoie un message d'erreur ou null.
  static Future<String?> equipBack(String asset) async {
    final r = await Account.act('back', {'asset': asset});
    if (r['error'] != null) return r['error'].toString();
    back = asset;
    return null;
  }
  static Future<int> games() async => Account.games;
  static Future<int> wins() async => Account.wins;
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
