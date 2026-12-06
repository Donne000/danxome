import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'ui/common.dart';
import 'ui/table.dart';
import 'ui/kings.dart';
import 'ui/online_ui.dart';
import 'game/online.dart';
import 'ui/shop.dart';
import 'ui/rules.dart';
import 'ui/signup.dart';
import 'ui/campaign.dart';
import 'ui/royal_shop.dart';
import 'ui/hologram.dart';
import 'game/pay.dart';
import 'game/account.dart';
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Store.loadBack();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.light));
  runApp(const DanxomeApp());
}

class DanxomeApp extends StatelessWidget {
  const DanxomeApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Danxomè',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: kDark,
          fontFamily: 'Inter',
          colorScheme: const ColorScheme.dark(primary: kGold, secondary: kGold2),
        ),
        home: const SplashScreen(),
        builder: (context, child) => kIsWeb
            ? Listener(onPointerDown: (_) => Sfx.unlock(), onPointerUp: (_) => Sfx.unlock(), child: child)
            : child!,
      );
}

PageRoute<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    );

// ---------------- SPLASH ----------------
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  VideoPlayerController? _c;
  bool _done = false;
  bool _entered = !kIsWeb; // web : un toucher est nécessaire pour avoir le son

  @override
  void initState() {
    super.initState();
    _c = VideoPlayerController.asset('assets/video/splash.mp4');
    _c!.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      if (_entered) _c!.play();
    }).catchError((_) {
      if (_entered) _go();
    });
    _c!.addListener(() {
      final v = _c!.value;
      if (v.isInitialized && v.duration > Duration.zero && v.position >= v.duration - const Duration(milliseconds: 150)) _go();
    });
    if (_entered) Future.delayed(const Duration(seconds: 12), _go);
  }

  void _enter() {
    if (_entered) return;
    Sfx.unlock();
    setState(() => _entered = true);
    final c = _c;
    if (c != null && c.value.isInitialized) {
      c.setVolume(1);
      c.play();
    } else {
      _go();
      return;
    }
    Future.delayed(const Duration(seconds: 12), _go);
  }

  void _go() {
    if (_done || !mounted) return;
    _done = true;
    Store.registered().then((ok) {
      if (!mounted) return;
      // version web : un spectateur peut regarder sans créer de compte
      final w = kIsWeb ? Uri.base.queryParameters['w'] : null;
      if (!ok && w != null) {
        Navigator.of(context).pushReplacement(fadeRoute(WatchScreen(code: w.toUpperCase())));
        return;
      }
      Navigator.of(context).pushReplacement(fadeRoute(ok ? const HomeScreen() : const SignupScreen(next: HomeScreen())));
    });
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _entered ? _go : _enter,
        child: Stack(fit: StackFit.expand, children: [
          SizedBox.expand(
            child: c != null && c.value.isInitialized
                ? FittedBox(fit: BoxFit.cover, child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)))
                : const SizedBox(),
          ),
          if (!_entered)
            Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(colors: [Color(0xFF3A140C), Color(0xFF120C08)], radius: 1.1),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Image.asset('assets/img/logo256.png', width: 120),
                const SizedBox(height: 24),
                Text('DANXOMÈ', style: cinzel(40, color: kGold, ls: 8)),
                const SizedBox(height: 6),
                Text('LE JEU DE CARTES DES ROIS DU BÉNIN', style: inter(11, color: kCream, bold: true, ls: 2)),
                const SizedBox(height: 50),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFF2C863), Color(0xFFB8862F)]),
                    borderRadius: BorderRadius.circular(40),
                    boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.4), blurRadius: 26)],
                  ),
                  child: Text('ENTRER DANS LE ROYAUME', style: inter(15, bold: true, color: kDark, ls: 1)),
                ),
                const SizedBox(height: 16),
                Text('🔊 Monte le son', style: inter(12, color: kMuted)),
              ]),
            ),
        ]),
      ),
    );
  }
}

// ---------------- HOME ----------------
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  int cauris = 0;
  String name = 'Joueur';
  int avatar = 0xFF7A2E1D;
  StreamSubscription<Uri>? _links;
  late final AnimationController _float = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _load();
    _firstLaunch();
    // partie en ligne interrompue (retour de WhatsApp, page rechargée…) : on y retourne
    Net.pendingSeat().then((seat) {
      if (seat == null || !mounted) return;
      Navigator.of(context).push(fadeRoute(ResumeScreen(code: seat[0], rt: seat[1]))).then((_) => _load());
    });
    if (kIsWeb) {
      // version web : /jouer/?j=CODE ou ?w=CODE ou ?boutique
      final q = Uri.base.queryParameters;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (q['w'] != null) {
          Navigator.of(context).push(fadeRoute(WatchScreen(code: q['w']!.toUpperCase()))).then((_) => _load());
        } else if (q['j'] != null) {
          Navigator.of(context).push(fadeRoute(OnlineLobby(mode: 'join', code: q['j']!.toUpperCase()))).then((_) => _load());
        } else if (q.containsKey('boutique')) {
          Navigator.of(context).push(fadeRoute(const RoyalShopScreen())).then((_) => _load());
        }
      });
      return;
    }
    _links = AppLinks().uriLinkStream.listen((uri) {
      // danxome://j/CODE  → rejoindre le salon
      final seg = [uri.host, ...uri.pathSegments].where((e) => e.isNotEmpty).toList();
      if (seg.isNotEmpty && seg.first == 'boutique' && mounted) {
        Navigator.of(context).push(fadeRoute(const RoyalShopScreen())).then((_) => _load());
        return;
      }
      final w = seg.indexOf('w');
      if (w >= 0 && w + 1 < seg.length && mounted) {
        Navigator.of(context).push(fadeRoute(WatchScreen(code: seg[w + 1].toUpperCase()))).then((_) => _load());
        return;
      }
      final i = seg.indexOf('j');
      if (i >= 0 && i + 1 < seg.length && mounted) {
        Navigator.of(context).push(fadeRoute(OnlineLobby(mode: 'join', code: seg[i + 1].toUpperCase()))).then((_) => _load());
      }
    }, onError: (_) {});
  }

  Future<void> _firstLaunch() async {
    final sp = await SharedPreferences.getInstance();
    if (sp.getBool('tutoAsked') == true || sp.getBool('tutoDone') == true) return;
    await sp.setBool('tutoAsked', true);
    await Future.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1E130C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: kGold)),
        title: Text('Première partie ?', style: playfair(22)),
        content: Text('Apprends les règles du Danxomè en 2 minutes avec une partie guidée.', style: inter(14, color: kCream)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Plus tard', style: inter(14, color: kMuted))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text('Comment jouer', style: inter(14, color: kGold, bold: true))),
        ],
      ),
    );
    if (go == true && mounted) Navigator.of(context).push(fadeRoute(const RulesScreen()));
  }

  Future<void> _load() async {
    Pay.resume().then((d) {
      if (d.isNotEmpty && mounted) _load();
    });
    await Account.refresh();
    final c = await Store.cauris();
    final n = await Store.name();
    final a = await Store.avatarColor();
    if (mounted) {
      setState(() {
        cauris = c;
        avatar = a;
        name = n;
      });
    }
  }

  @override
  void dispose() {
    _links?.cancel();
    _float.dispose();
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final cw = w * 0.30;
    return Scaffold(
      body: Backdrop(
        image: 'assets/img/tissu.jpg',
        dark: 0.55,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(children: [
              const SizedBox(height: 10),
              Row(children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).push(fadeRoute(const ShopScreen())).then((_) => _load()),
                  child: Row(children: [
                    Avatar(name.isEmpty ? 'J' : name[0].toUpperCase(), Color(avatar), size: 44),
                    const SizedBox(width: 10),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: inter(16, bold: true)),
                      Text('Profil & boutique', style: inter(12, color: kGold)),
                    ]),
                  ]),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.of(context).push(fadeRoute(const RoyalShopScreen())).then((_) => _load()),
                  child: GlassBox(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    radius: 18,
                    child: Row(children: [
                      const Icon(Icons.circle, size: 10, color: kGold),
                      const SizedBox(width: 6),
                      Text('$cauris', style: inter(14, bold: true)),
                      const SizedBox(width: 6),
                      const Icon(Icons.add_circle, size: 18, color: kGold),
                    ]),
                  ),
                ),
              ]),
              const Spacer(),
              AnimatedBuilder(
                animation: _float,
                builder: (_, __) {
                  final dy = (_float.value - 0.5) * 10;
                  return SizedBox(
                    height: cw * 1.6,
                    child: Stack(alignment: Alignment.center, children: [
                      Transform.translate(offset: Offset(-cw * 0.75, 18 + dy), child: Transform.rotate(angle: -0.28, child: CardImage('assets/cards/tam_11.webp', width: cw * 0.9))),
                      Transform.translate(offset: Offset(cw * 0.75, 18 - dy), child: Transform.rotate(angle: 0.28, child: CardImage('assets/cards/z1.webp', width: cw * 0.9))),
                      Transform.translate(offset: Offset(0, dy * 0.6), child: CardImage('assets/cards/cal_13.webp', width: cw, glow: true)),
                    ]),
                  );
                },
              ),
              const SizedBox(height: 18),
              Text('DANXOMÈ', style: cinzel(50, ls: 4)),
              const SizedBox(height: 6),
              Text('LE JEU DE CARTES DU BÉNIN', style: inter(12, color: kGold, bold: true, ls: 4)),
              const Spacer(),
              GoldButton('JOUER', icon: Icons.castle_outlined, onTap: () => Navigator.of(context).push(fadeRoute(const CampaignScreen())).then((_) => _load())),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _tile(Icons.smart_toy_outlined, 'Solo · IA', () => Navigator.of(context).push(fadeRoute(const ModeScreen())).then((_) => _load()))),
                const SizedBox(width: 10),
                Expanded(child: _tile(Icons.public, 'En ligne', () => Navigator.of(context).push(fadeRoute(const OnlineLobby(mode: 'quick'))).then((_) => _load()))),
                const SizedBox(width: 10),
                Expanded(child: _tile(Icons.groups_outlined, 'Amis', () => Navigator.of(context).push(fadeRoute(const FriendsScreen())).then((_) => _load()))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _tile(Icons.menu_book_rounded, 'Comment jouer', () => Navigator.of(context).push(fadeRoute(const RulesScreen())).then((_) => _load()))),
                const SizedBox(width: 10),
                Expanded(
                  child: _tile(Icons.school_rounded, 'Tutoriel', () => Navigator.of(context)
                      .push(fadeRoute(const TableScreen(opponents: 1, level: 0, tutorial: true)))
                      .then((_) => _load())),
                ),
                const SizedBox(width: 10),
                Expanded(child: _tile(Icons.live_tv_rounded, 'En direct', () => Navigator.of(context).push(fadeRoute(const LiveScreen())).then((_) => _load()))),
                const SizedBox(width: 10),
                Expanded(child: _tile(Icons.change_history_rounded, 'Hologramme', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HologramScreen())))),
              ]),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => Navigator.of(context).push(fadeRoute(const KingsScreen())),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: const LinearGradient(colors: [Color(0xFF7A2E1D), Color(0xFF3A140C)]),
                    border: Border.all(color: kGold.withValues(alpha: 0.45)),
                  ),
                  child: Row(children: [
                    const Icon(Icons.workspace_premium, color: kGold, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Les Rois du Danxomè', style: inter(15, bold: true)),
                        Text('Agadja, Guézo, Glèlè, Béhanzin : leur histoire', style: inter(12, color: const Color(0xFFE9C98A))),
                      ]),
                    ),
                    const Icon(Icons.chevron_right, color: kCream),
                  ]),
                ),
              ),
              const SizedBox(height: 18),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _tile(IconData ic, String label, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: GlassBox(
          padding: const EdgeInsets.symmetric(vertical: 14),
          radius: 18,
          child: Column(children: [Icon(ic, color: kGold, size: 26), const SizedBox(height: 6), Text(label, style: inter(12, bold: true))]),
        ),
      );
}

// ---------------- MODE (solo) ----------------
class ModeScreen extends StatefulWidget {
  const ModeScreen({super.key});
  @override
  State<ModeScreen> createState() => _ModeScreenState();
}

class _ModeScreenState extends State<ModeScreen> {
  int opponents = 2;
  int level = 1;
  static const levels = ['Apprenti', 'Guerrier', 'Roi'];
  static const levelInfo = ['Idéal pour apprendre les règles', 'Un adversaire rusé', 'Le niveau des rois : sans pitié'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Backdrop(
        image: 'assets/img/tissu.jpg',
        dark: 0.75,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_ios_new, color: kCream)),
                const SizedBox(width: 4),
                Text('Partie solo contre l\'IA', style: playfair(22)),
              ]),
              const SizedBox(height: 24),
              Text('ADVERSAIRES', style: inter(12, color: kGold, bold: true, ls: 3)),
              const SizedBox(height: 10),
              Row(children: [
                for (int n = 1; n <= 3; n++) ...[
                  Expanded(child: _choice('$n', n == 1 ? '2 joueurs' : '${n + 1} joueurs', opponents == n, () => setState(() => opponents = n))),
                  if (n < 3) const SizedBox(width: 10),
                ]
              ]),
              const SizedBox(height: 26),
              Text('NIVEAU DE L\'IA', style: inter(12, color: kGold, bold: true, ls: 3)),
              const SizedBox(height: 10),
              for (int l = 0; l < 3; l++) ...[
                GestureDetector(
                  onTap: () => setState(() => level = l),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: level == l ? kGold.withValues(alpha: 0.16) : Colors.black45,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: level == l ? kGold : Colors.white12, width: level == l ? 2 : 1),
                    ),
                    child: Row(children: [
                      Image.asset(['assets/img/emb_caravelle.png', 'assets/img/emb_lion.png', 'assets/img/emb_requin.png'][l], width: 44, height: 44),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(levels[l], style: playfair(18)),
                          Text(levelInfo[l], style: inter(12, color: kMuted)),
                        ]),
                      ),
                      if (level == l) const Icon(Icons.check_circle, color: kGold),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              const Spacer(),
              GlassBox(
                child: Text(
                  'Rappel : même enseigne ou même valeur. 1 = pioche 2, 7 = change de sens, 10 = passe ton tour, Agojie = +3, Reine-mère = choisis l\'enseigne, Roi = rejoue, Zangbéto = joker. Crie « Danxomè ! » quand il te reste une carte.',
                  style: inter(12, color: kMuted),
                ),
              ),
              const SizedBox(height: 16),
              GoldButton('LANCER LA PARTIE', onTap: () {
                Navigator.of(context).pushReplacement(fadeRoute(TableScreen(opponents: opponents, level: level)));
              }),
              const SizedBox(height: 20),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _choice(String big, String small, bool sel, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: sel ? kGold.withValues(alpha: 0.16) : Colors.black45,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: sel ? kGold : Colors.white12, width: sel ? 2 : 1),
          ),
          child: Column(children: [Text(big, style: cinzel(26)), Text(small, style: inter(12, color: kMuted))]),
        ),
      );
}
