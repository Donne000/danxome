import 'package:flutter/material.dart';
import 'common.dart';
import 'royal_shop.dart';
import 'voice.dart';
import 'package:flutter/services.dart';
import '../game/account.dart';
import '../game/pay.dart' show kPlayStore;

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});
  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _BackItem {
  final String asset, name;
  final int price;
  const _BackItem(this.asset, this.name, this.price);
}

const _backs = [
  _BackItem('assets/cards/dos.webp', 'Tissu d\'Abomey', 0),
  _BackItem('assets/cards/dos_requin.webp', 'Requin royal', 800),
  _BackItem('assets/cards/dos_lion.webp', 'Lion de Glèlè', 1200),
];

class _ShopScreenState extends State<ShopScreen> {
  int cauris = 0, wins = 0, games = 0;
  String name = 'Joueur';
  List<String> owned = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String? recovery;

  Future<void> _load() async {
    await Account.refresh();
    recovery = await Account.savedRecovery();
    final c = await Store.cauris();
    final w = await Store.wins();
    final g = await Store.games();
    final n = await Store.name();
    final o = await Store.owned();
    await Store.loadBack();
    if (mounted) {
      setState(() {
        cauris = c;
        wins = w;
        games = g;
        name = n;
        owned = o;
      });
    }
  }

  Future<void> _editName() async {
    final ctrl = TextEditingController(text: name);
    final r = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1E130C),
        title: Text('Ton nom de joueur', style: playfair(20)),
        content: TextField(controller: ctrl, maxLength: 14, style: inter(16), autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Annuler', style: inter(14))),
          TextButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: Text('Enregistrer', style: inter(14, color: kGold, bold: true))),
        ],
      ),
    );
    if (r != null && r.isNotEmpty) {
      final err = await Store.setName(r);
      if (err != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err, style: inter(14))));
      _load();
    }
  }

  Future<void> _tapBack(_BackItem b) async {
    final had = owned.contains(b.asset);
    final err = await Store.equipBack(b.asset);
    if (!mounted) return;
    if (err == null) {
      if (!had) Sfx.play('win', volume: 0.6);
      _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(err == 'Pas assez de cauris' ? 'Pas assez de cauris : gagne des manches pour en obtenir !' : err, style: inter(14))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Backdrop(
        image: 'assets/img/tissu.jpg',
        dark: 0.8,
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: [
            Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_ios_new, color: kCream)),
              Text('Profil & Boutique', style: playfair(22)),
            ]),
            const SizedBox(height: 10),
            GlassBox(
              radius: 24,
              border: kGold,
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Avatar(name.isEmpty ? 'J' : name[0].toUpperCase(), const Color(0xFF7A2E1D), size: 60),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text(name, style: playfair(22), overflow: TextOverflow.ellipsis)),
                      IconButton(onPressed: _editName, icon: const Icon(Icons.edit, color: kGold, size: 18)),
                    ]),
                    Text('$wins parties gagnées  ·  $games manches jouées', style: inter(12, color: kMuted)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            GlassBox(
              radius: 20,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                const Icon(Icons.circle, color: kGold, size: 14),
                const SizedBox(width: 10),
                Text('$cauris cauris', style: inter(18, bold: true)),
                const Spacer(),
                Text('Gagne des manches pour en obtenir', style: inter(11, color: kMuted)),
              ]),
            ),
            const SizedBox(height: 22),
            Text('DOS DE CARTES', style: inter(12, color: kGold, bold: true, ls: 3)),
            const SizedBox(height: 10),
            Row(children: [
              for (final b in _backs) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () => _tapBack(b),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Store.back == b.asset ? kGold : Colors.white12, width: Store.back == b.asset ? 2 : 1),
                      ),
                      child: Column(children: [
                        CardImage(b.asset, width: 70),
                        const SizedBox(height: 8),
                        Text(b.name, textAlign: TextAlign.center, style: inter(12, bold: true)),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Store.back == b.asset ? kGreen : (owned.contains(b.asset) ? Colors.white24 : kGold),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            Store.back == b.asset ? 'ÉQUIPÉ' : (owned.contains(b.asset) ? 'ÉQUIPER' : '${b.price} cauris'),
                            style: inter(11, bold: true, color: Store.back == b.asset || owned.contains(b.asset) ? Colors.white : kDark),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
                if (b != _backs.last) const SizedBox(width: 10),
              ]
            ]),
            const SizedBox(height: 22),
            GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RoyalShopScreen())).then((_) => _load()),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(colors: [Color(0xFF7A2E1D), Color(0xFF2A0E08)]),
                  border: Border.all(color: kGold.withValues(alpha: 0.7)),
                ),
                child: Row(children: [
                  const Icon(Icons.storefront, color: kGold, size: 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Boutique royale', style: playfair(18)),
                      Text('Cauris, Pass Roi, Royaume complet', style: inter(12, color: const Color(0xFFE9C98A))),
                      const SizedBox(height: 6),
                      Text(kPlayStore ? 'Bientôt disponible' : 'Paiement MTN · Moov · Celtiis', style: inter(11, color: kGold, bold: true)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: kCream),
                ]),
              ),
            ),
            const SizedBox(height: 22),
            GlassBox(
              radius: 20,
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.shield_outlined, color: kGold),
                  const SizedBox(width: 8),
                  Text('Code de récupération', style: inter(15, bold: true)),
                ]),
                const SizedBox(height: 6),
                Text('Note-le précieusement : il te permet de retrouver ton compte, tes cauris et tes achats sur un autre téléphone.',
                    style: inter(12, color: kMuted)),
                const SizedBox(height: 10),
                if (recovery != null)
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: recovery!));
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Code copié', style: inter(14))));
                    },
                    child: Row(children: [
                      Text(recovery!, style: cinzel(24, color: kGold, ls: 2)),
                      const Spacer(),
                      const Icon(Icons.copy, color: kCream, size: 18),
                    ]),
                  )
                else
                  Text('Compte ID : ${Account.id}', style: inter(13, color: kCream)),
              ]),
            ),
            const SizedBox(height: 22),
            GlassBox(
              radius: 20,
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.record_voice_over_rounded, color: kGold),
                  const SizedBox(width: 8),
                  Text('Commentateur', style: inter(15, bold: true)),
                ]),
                const SizedBox(height: 6),
                Text('La voix royale qui commente tes parties.', style: inter(12, color: kMuted)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, children: [
                  for (final o in const [['fr', 'Français'], ['fon', 'Fon'], ['off', 'Sans voix']])
                    ChoiceChip(
                      label: Text(o[0] == 'fon' && !Voice.fonReady ? 'Fon (bientôt)' : o[1], style: inter(13, bold: true, color: Voice.lang == o[0] ? kDark : kCream)),
                      selected: Voice.lang == o[0],
                      selectedColor: kGold,
                      backgroundColor: Colors.black26,
                      onSelected: o[0] == 'fon' && !Voice.fonReady ? null : (_) async {
                        await Voice.setLang(o[0]);
                        setState(() {});
                      },
                    ),
                ]),
              ]),
            ),
            const SizedBox(height: 30),
          ]),
        ),
      ),
    );
  }
}
