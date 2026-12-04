import 'package:flutter/material.dart';
import 'common.dart';
import 'table.dart';

class _Page {
  final String title, subtitle;
  final List<String> cards;
  final List<String> points;
  const _Page(this.title, this.subtitle, this.cards, this.points);
}

const _pages = <_Page>[
  _Page('Le but du jeu', 'Sois le premier à vider ta main', ['assets/cards/cau_5.webp', 'assets/cards/rec_8.webp', 'assets/cards/cal_13.webp'], [
    '2 à 4 joueurs, 54 cartes : 4 enseignes (Cauris, Récade, Tambour, Calebasse) de 1 à 13, plus 2 Zangbéto.',
    'Chaque joueur reçoit 6 cartes. Une carte est retournée au centre : c\'est le Marché.',
    'Le premier qui pose toutes ses cartes gagne la manche.',
  ]),
  _Page('Poser une carte', 'Même enseigne ou même valeur', ['assets/cards/tam_4.webp', 'assets/cards/tam_9.webp', 'assets/cards/cau_9.webp'], [
    'À ton tour, pose sur le Marché une carte de la même enseigne OU de la même valeur.',
    'Exemple : sur un 4 de Tambour, tu peux poser n\'importe quel Tambour, ou un 4 d\'une autre enseigne.',
    'Si tu ne peux pas jouer, pioche une carte. Si elle convient, pose-la ; sinon, passe ton tour.',
  ]),
  _Page('Les attaques', 'Le 1 et l\'Agojie', ['assets/cards/cau_1.webp', 'assets/cards/rec_11.webp'], [
    '1 · La Récolte : le joueur suivant pioche 2 cartes.',
    'Agojie (amazone) : le joueur suivant pioche 3 cartes.',
    'On peut contre-attaquer avec un 1 ou une Agojie : les attaques se cumulent (+2, +5, +8…). Celui qui ne peut pas répondre pioche tout.',
  ]),
  _Page('Les cartes spéciales', 'Tam-tam, Pirogue, Reine-mère, Roi', ['assets/cards/tam_7.webp', 'assets/cards/rec_10.webp', 'assets/cards/cal_12.webp', 'assets/cards/cau_13.webp'], [
    '7 · Tam-tam : le sens du jeu change (à 2 joueurs, tu rejoues).',
    '10 · Pirogue : le joueur suivant saute son tour.',
    'Reine-mère (12) : se pose sur tout ; tu choisis l\'enseigne suivante.',
    'Roi (13) : tu rejoues immédiatement. En dernière carte, il te fait gagner.',
  ]),
  _Page('Le Zangbéto', 'Le gardien de la nuit (joker)', ['assets/cards/z1.webp', 'assets/cards/z2.webp'], [
    'Le Zangbéto se pose sur n\'importe quelle carte.',
    'Il annule toute attaque en cours : personne ne pioche.',
    'Après lui, le joueur suivant peut poser la carte de son choix.',
  ]),
  _Page('Danxomè ! et les points', 'N\'oublie pas d\'annoncer', ['assets/cards/cal_1.webp', 'assets/cards/z1.webp'], [
    'Quand il te reste 2 cartes, appuie sur DANXOMÈ ! avant de poser l\'avant-dernière. Oubli = +2 cartes.',
    'Fin de manche : les perdants comptent leurs cartes (valeur ; figures 15 ; Zangbéto 25).',
    'À 100 points, un joueur est éliminé. Le dernier en jeu est sacré Roi du Danxomè.',
  ]),
];

class RulesScreen extends StatefulWidget {
  const RulesScreen({super.key});
  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  final _pc = PageController();
  double _page = 0;

  @override
  void initState() {
    super.initState();
    _pc.addListener(() => setState(() => _page = _pc.page ?? 0));
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _tuto() {
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const TableScreen(opponents: 1, level: 0, tutorial: true)));
  }

  @override
  Widget build(BuildContext context) {
    final last = _page.round() == _pages.length - 1;
    return Scaffold(
      body: Backdrop(
        image: 'assets/img/tissu.jpg',
        dark: 0.8,
        child: SafeArea(
          child: Column(children: [
            Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_ios_new, color: kCream)),
              Expanded(child: Text('Comment jouer', textAlign: TextAlign.center, style: playfair(22))),
              TextButton(onPressed: _tuto, child: Text('Tutoriel', style: inter(13, color: kGold, bold: true))),
            ]),
            Expanded(
              child: PageView.builder(
                controller: _pc,
                itemCount: _pages.length,
                itemBuilder: (_, i) {
                  final p = _pages[i];
                  final d = (i - _page).clamp(-1.0, 1.0);
                  return Transform(
                    alignment: d > 0 ? Alignment.centerLeft : Alignment.centerRight,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0012)
                      ..rotateY(-d * 0.6),
                    child: Opacity(opacity: (1 - d.abs() * 0.6).clamp(0.0, 1.0), child: _pageView(p, i)),
                  );
                },
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (int i = 0; i < _pages.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _page.round() == i ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(color: _page.round() == i ? kGold : Colors.white24, borderRadius: BorderRadius.circular(4)),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: GoldButton(last ? 'LANCER LE TUTORIEL' : 'SUIVANT', height: 54, fontSize: 16, onTap: () {
                if (last) {
                  _tuto();
                } else {
                  _pc.nextPage(duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
                }
              }),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pageView(_Page p, int i) {
    final n = p.cards.length;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Column(children: [
        const SizedBox(height: 10),
        Text('${i + 1} / ${_pages.length}', style: inter(12, color: kGold, bold: true, ls: 3)),
        const SizedBox(height: 14),
        SizedBox(
          height: 190,
          child: Stack(alignment: Alignment.center, children: [
            for (int k = 0; k < n; k++)
              Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0015)
                  ..translate((k - (n - 1) / 2) * 62.0, ((k - (n - 1) / 2).abs()) * 8.0)
                  ..rotateX(0.15)
                  ..rotateZ((k - (n - 1) / 2) * 0.14),
                child: CardImage(p.cards[k], width: 110, glow: k == n - 1),
              ),
          ]),
        ),
        const SizedBox(height: 18),
        Text(p.title, textAlign: TextAlign.center, style: cinzel(24)),
        const SizedBox(height: 4),
        Text(p.subtitle, textAlign: TextAlign.center, style: playfair(15, italic: true, color: kGold)),
        const SizedBox(height: 18),
        GlassBox(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            for (final t in p.points)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 5), child: Icon(Icons.diamond, size: 10, color: kGold)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t, style: inter(14).copyWith(height: 1.45))),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}
