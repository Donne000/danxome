import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../game/online.dart';
import 'common.dart';
import 'table.dart';

/// mode: 'quick' (partie en ligne), 'create' (salon entre amis), 'join' (rejoindre avec un code)
class OnlineLobby extends StatefulWidget {
  final String mode;
  final String? code;
  const OnlineLobby({super.key, required this.mode, this.code});
  @override
  State<OnlineLobby> createState() => _OnlineLobbyState();
}

class _OnlineLobbyState extends State<OnlineLobby> {
  final net = Net();
  StreamSubscription? _sub;
  String status = 'Connexion au serveur…';
  String? code;
  int? host;
  int? me;
  List<Map<String, dynamic>> players = [];
  bool started = false;
  bool failed = false;
  int wait = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    net.name = await Store.name();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => wait++);
    });
    final ok = await net.connect();
    if (!mounted) return;
    if (!ok) {
      setState(() {
        failed = true;
        status = 'Impossible de joindre le serveur. Vérifie ta connexion internet et réessaie.';
      });
      return;
    }
    _sub = net.stream.listen(_onMsg);
    setState(() {
      wait = 0;
      status = widget.mode == 'quick' ? 'Recherche de joueurs…' : (widget.mode == 'create' ? 'Création du salon…' : 'Connexion au salon…');
    });
    if (widget.mode == 'quick') net.send({'t': 'quick'});
    if (widget.mode == 'create') net.send({'t': 'create'});
    if (widget.mode == 'join') net.send({'t': 'join', 'code': widget.code});
  }

  void _onMsg(Map<String, dynamic> m) {
    if (!mounted) return;
    switch (m['t']) {
      case 'lobby':
        setState(() {
          code = m['code'] as String;
          host = m['host'] as int?;
          me = m['you'] as int?;
          players = (m['players'] as List).cast<Map<String, dynamic>>();
          status = widget.mode == 'quick' ? 'Recherche de joueurs… (des IA rejoignent après 15 s)' : 'En attente des joueurs';
        });
        break;
      case 'state':
        if (started) return;
        started = true;
        _sub?.cancel();
        _t?.cancel();
        final g = OnlineGame.fromState(net, m);
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TableScreen(opponents: g.players.length - 1, level: 1, online: g)));
        break;
      case 'error':
        setState(() {
          failed = true;
          status = m['msg'] as String;
        });
        break;
      case 'closed':
        setState(() {
          failed = true;
          status = 'Connexion perdue.';
        });
        break;
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    _sub?.cancel();
    if (!started) net.close();
    super.dispose();
  }

  bool get isHost => me != null && me == host;

  Future<void> _share() async {
    final c = code ?? '';
    final text = 'Viens jouer à Danxomè avec moi ! 🃏👑\nSalon : $c\n$kShareBase$c';
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.mode == 'quick' ? 'Partie en ligne' : 'Salon entre amis';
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
                Text(title, style: playfair(22)),
              ]),
              const SizedBox(height: 16),
              if (code != null && widget.mode != 'quick')
                GlassBox(
                  radius: 24,
                  border: kGold,
                  padding: const EdgeInsets.all(18),
                  child: Column(children: [
                    Text('CODE DU SALON', style: inter(11, color: kGold, bold: true, ls: 4)),
                    const SizedBox(height: 6),
                    Text(code!, style: playfair(44).copyWith(letterSpacing: 6)),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: _share,
                          child: Container(
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: const Color(0xFF25D366), borderRadius: BorderRadius.circular(23)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.share, color: Colors.white, size: 20),
                              const SizedBox(width: 8),
                              Text('PARTAGER SUR WHATSAPP', style: inter(13, bold: true, color: Colors.white)),
                            ]),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: code!));
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copié')));
                        },
                        child: Container(
                          width: 56,
                          height: 46,
                          decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(23), border: Border.all(color: kGold.withValues(alpha: 0.6))),
                          child: const Icon(Icons.copy, color: kGold),
                        ),
                      ),
                    ]),
                  ]),
                ),
              const SizedBox(height: 18),
              Row(children: [
                if (!failed) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kGold)),
                if (!failed) const SizedBox(width: 10),
                Expanded(child: Text(status + (code == null && !failed && wait > 4 ? '  (le serveur se réveille, jusqu\'à 1 min)' : ''), style: inter(13, color: failed ? kRed : kMuted))),
              ]),
              const SizedBox(height: 14),
              if (players.isNotEmpty) Text('JOUEURS  ${players.length} / 6', style: inter(12, color: kGold, bold: true, ls: 3)),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(children: [
                  for (int i = 0; i < players.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: players[i]['id'] == host ? kGold : Colors.white10),
                      ),
                      child: Row(children: [
                        Avatar((players[i]['name'] as String).isEmpty ? '?' : (players[i]['name'] as String)[0].toUpperCase(),
                            [const Color(0xFF7A2E1D), const Color(0xFF1F5C45), const Color(0xFF2F4E86), const Color(0xFF8A5A1C), const Color(0xFF5B2A6E), const Color(0xFF2E6B6B)][i % 6],
                            size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '${players[i]['name']}${players[i]['id'] == me ? ' (toi)' : ''}',
                            style: inter(15, bold: true),
                          ),
                        ),
                        Text(players[i]['bot'] == true ? 'IA' : (players[i]['id'] == host ? 'Hôte' : 'Prêt'),
                            style: inter(12, color: players[i]['bot'] == true ? kMuted : const Color(0xFF4ADE80), bold: true)),
                      ]),
                    ),
                ]),
              ),
              if (isHost && widget.mode != 'quick') ...[
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: kGold), padding: const EdgeInsets.symmetric(vertical: 14), shape: const StadiumBorder()),
                      onPressed: players.length < 6 ? () => net.send({'t': 'bot'}) : null,
                      icon: const Icon(Icons.smart_toy_outlined, color: kGold),
                      label: Text('Ajouter une IA', style: inter(14, bold: true, color: kGold)),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                GoldButton('LANCER LA PARTIE', onTap: players.length >= 2 ? () => net.send({'t': 'start'}) : null),
              ],
              if (!isHost && widget.mode != 'quick' && code != null)
                Text('L\'hôte va lancer la partie…', textAlign: TextAlign.center, style: inter(13, color: kMuted)),
              if (failed) GoldButton('RÉESSAYER', onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => OnlineLobby(mode: widget.mode, code: widget.code)))),
              const SizedBox(height: 20),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Écran « Amis » : créer un salon ou rejoindre avec un code.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _ctrl = TextEditingController();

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
                Text('Jouer entre amis', style: playfair(22)),
              ]),
              const SizedBox(height: 24),
              GlassBox(
                radius: 24,
                border: kGold,
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.groups, color: kGold, size: 34),
                  const SizedBox(height: 8),
                  Text('Créer un salon', style: playfair(22)),
                  const SizedBox(height: 4),
                  Text('Tu reçois un code à partager sur WhatsApp. Jusqu\'à 6 joueurs, et tu peux ajouter des IA.', style: inter(13, color: kMuted)),
                  const SizedBox(height: 14),
                  GoldButton('CRÉER MON SALON', height: 52, fontSize: 16,
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OnlineLobby(mode: 'create')))),
                ]),
              ),
              const SizedBox(height: 18),
              GlassBox(
                radius: 24,
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Rejoindre un salon', style: playfair(22)),
                  const SizedBox(height: 4),
                  Text('Entre le code reçu de ton ami (ex. DX7K4Q).', style: inter(13, color: kMuted)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _ctrl,
                    textCapitalization: TextCapitalization.characters,
                    textAlign: TextAlign.center,
                    style: playfair(28).copyWith(letterSpacing: 6),
                    maxLength: 8,
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: 'DX····',
                      hintStyle: playfair(28, color: Colors.white24),
                      filled: true,
                      fillColor: Colors.black38,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: kGold.withValues(alpha: 0.6))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: kGold.withValues(alpha: 0.6))),
                    ),
                  ),
                  const SizedBox(height: 14),
                  GoldButton('REJOINDRE', height: 52, fontSize: 16, onTap: () {
                    final c = _ctrl.text.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
                    if (c.length < 4) return;
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnlineLobby(mode: 'join', code: c)));
                  }),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
