import 'package:flutter/material.dart';
import 'common.dart';

class KingInfo {
  final String name, dates, suit, card, emblem, emblemName, motto, bio;
  final List<String> traits;
  const KingInfo(this.name, this.dates, this.suit, this.card, this.emblem, this.emblemName, this.motto, this.bio, this.traits);
}

const kings = [
  KingInfo('AGADJA', '1708 – 1740', 'Cauris', 'assets/cards/cau_13.webp', 'assets/img/emb_caravelle.png', 'La caravelle',
      'Le roi qui ouvrit le Danxomè sur la mer.',
      'Conquérant et visionnaire, Agadja s\'empara d\'Allada puis de Savi et Ouidah (1724 – 1727). Le royaume atteignit alors la côte et le commerce maritime. Son emblème, le navire, rappelle cette ouverture sur l\'océan.',
      ['Conquérant', 'Visionnaire', 'Bâtisseur']),
  KingInfo('GUÉZO', '1818 – 1858', 'Récade', 'assets/cards/rec_13.webp', 'assets/img/emb_buffle.png', 'Le buffle',
      'Le buffle qui libéra le royaume.',
      'Réformateur et stratège, Guézo mit fin au tribut payé à l\'empire d\'Oyo, réorganisa l\'armée et développa l\'agriculture, notamment le palmier à huile. Son règne marque l\'apogée de la puissance du Danxomè.',
      ['Stratège', 'Réformateur', 'Puissant']),
  KingInfo('GLÈLÈ', '1858 – 1889', 'Tambour', 'assets/cards/tam_13.webp', 'assets/img/emb_lion.png', 'Le lion',
      'Le lion qui fit trembler ses ennemis.',
      'Fils de Guézo, Glèlè consolida le royaume et défendit son indépendance face aux pressions européennes. Le lion, son emblème, symbolise sa force et la fierté du Danxomè.',
      ['Fier', 'Protecteur', 'Puissant']),
  KingInfo('BÉHANZIN', '1889 – 1894', 'Calebasse', 'assets/cards/cal_13.webp', 'assets/img/emb_requin.png', 'Le requin',
      'Le requin en colère trouble la barre.',
      'Fils du roi Glèlè, Béhanzin a défendu le Danxomè contre la conquête française. Exilé en Martinique puis en Algérie, il reste le symbole de la résistance, de la force et de la bravoure.',
      ['Courageux', 'Résistant', 'Déterminé']),
];

class KingsScreen extends StatefulWidget {
  const KingsScreen({super.key});
  @override
  State<KingsScreen> createState() => _KingsScreenState();
}

class _KingsScreenState extends State<KingsScreen> {
  final _pc = PageController(viewportFraction: 1);
  int page = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Backdrop(
        image: 'assets/img/tissu.jpg',
        dark: 0.8,
        child: SafeArea(
          child: Column(children: [
            Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_ios_new, color: kCream)),
              Text('Les Rois du Danxomè', style: playfair(22)),
            ]),
            Expanded(
              child: PageView.builder(
                controller: _pc,
                itemCount: kings.length,
                onPageChanged: (p) => setState(() => page = p),
                itemBuilder: (_, i) => _page(kings[i]),
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (int i = 0; i < kings.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.all(4),
                  width: page == i ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(color: page == i ? kGold : Colors.white24, borderRadius: BorderRadius.circular(4)),
                )
            ]),
            const SizedBox(height: 16),
          ]),
        ),
      ),
    );
  }

  Widget _page(KingInfo k) {
    final w = MediaQuery.of(context).size.width;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Column(children: [
        CardImage(k.card, width: w * 0.48, glow: true),
        const SizedBox(height: 20),
        GlassBox(
          padding: const EdgeInsets.all(18),
          radius: 24,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(k.name, style: playfair(30)),
                  const SizedBox(height: 4),
                  Text('${k.dates}  ·  ENSEIGNE ${k.suit.toUpperCase()}', style: inter(11, color: kGold, bold: true, ls: 1.5)),
                ]),
              ),
              Column(children: [
                Container(
                  width: 58,
                  height: 58,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: kGold.withValues(alpha: 0.12), border: Border.all(color: kGold.withValues(alpha: 0.6))),
                  child: Image.asset(k.emblem),
                ),
                const SizedBox(height: 4),
                Text(k.emblemName, style: inter(10, color: kMuted)),
              ]),
            ]),
            const SizedBox(height: 14),
            Text(k.motto, style: playfair(16, color: const Color(0xFFE9C98A), italic: true)),
            const SizedBox(height: 10),
            Text(k.bio, style: inter(14, color: const Color(0xFFD9C6A8)).copyWith(height: 1.5)),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in k.traits)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: kGold.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
                  child: Text(t, style: inter(12, color: kGold, bold: true)),
                )
            ]),
          ]),
        ),
      ]),
    );
  }
}
