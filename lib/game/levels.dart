import 'package:shared_preferences/shared_preferences.dart';

/// Un niveau du parcours « Les 12 règnes du Danxomè ».
class LevelDef {
  final int n;
  final String king, dates, title, story, twist;
  final String? emblem; // image d'emblème si disponible
  final int opponents, ai; // ai : 0 apprenti, 1 guerrier, 2 roi
  final int turnSeconds; // 0 = pas de chrono
  final bool hiddenCounts; // nombre de cartes adverses caché
  final int agojieDraw;
  final int roundsToWin;
  final int reward; // cauris gagnés à la 1re victoire
  const LevelDef(this.n, this.king, this.dates, this.title, this.story, this.twist,
      {this.emblem, this.opponents = 1, this.ai = 0, this.turnSeconds = 0, this.hiddenCounts = false, this.agojieDraw = 3, this.roundsToWin = 1, this.reward = 50});
  bool get free => n <= 3;
  int get unlockPrice => 300; // en cauris
}

const levels = <LevelDef>[
  LevelDef(1, 'Houégbadja', 'v. 1645 – 1685', 'La fondation',
      'Houégbadja est considéré comme le fondateur du royaume. Il installe le pouvoir sur le plateau d\'Abomey et pose les bases de la cour royale.',
      'Les règles de base, contre un seul adversaire.',
      opponents: 1, ai: 0, reward: 40),
  LevelDef(2, 'Akaba', '1685 – 1708', 'L\'expansion',
      'Akaba poursuit l\'œuvre de son père et agrandit le royaume par la guerre, vers l\'ouest et le sud.',
      'Deux adversaires autour de la table.',
      opponents: 2, ai: 0, reward: 50),
  LevelDef(3, 'Agadja', '1708 – 1740', 'Les Agojie',
      'Agadja conquiert Allada puis Savi et Ouidah : le Danxomè atteint la mer. C\'est sous son règne que se développe le corps des guerrières, les Agojie.',
      'Adversaires plus rusés : attention aux Agojie !',
      emblem: 'assets/img/emb_caravelle.png', opponents: 2, ai: 1, reward: 60),
  LevelDef(4, 'Tegbessou', '1740 – 1774', 'Le royaume organisé',
      'Tegbessou consolide le royaume, organise l\'administration et le commerce avec la côte.',
      'Deux guerriers rusés.',
      opponents: 2, ai: 1, reward: 70),
  LevelDef(5, 'Kpengla', '1774 – 1789', 'La cour nombreuse',
      'Kpengla règne sur un royaume puissant où la cour et l\'armée tiennent une place centrale.',
      'Trois adversaires : la table est pleine.',
      opponents: 3, ai: 1, reward: 80),
  LevelDef(6, 'Agonglo', '1789 – 1797', 'Le temps compté',
      'Le règne d\'Agonglo est court. Il cherche à apaiser le royaume et allège certaines charges.',
      'Chrono : 10 secondes pour jouer, sinon tu pioches.',
      opponents: 2, ai: 1, turnSeconds: 10, reward: 90),
  LevelDef(7, 'Adandozan', '1797 – 1818', 'Le roi effacé',
      'Adandozan fut longtemps retiré de la liste officielle des rois après sa destitution. Son histoire est aujourd\'hui redécouverte.',
      'Cartes cachées : tu ne vois plus combien de cartes ont tes adversaires.',
      opponents: 2, ai: 1, hiddenCounts: true, reward: 100),
  LevelDef(8, 'Guézo', '1818 – 1858', 'La force du buffle',
      'Guézo prend le pouvoir en 1818. Il renforce l\'armée, les Agojie et l\'agriculture, notamment le palmier à huile.',
      'Mode Buffle : chaque Agojie fait piocher 4 cartes.',
      emblem: 'assets/img/emb_buffle.png', opponents: 2, ai: 2, agojieDraw: 4, reward: 120),
  LevelDef(9, 'Glèlè', '1858 – 1889', 'Le lion',
      'Glèlè, « le lion », règne trente ans. Son règne est marqué par la puissance militaire et les grandes cérémonies.',
      'Mode Lion : trois rois sans pitié.',
      emblem: 'assets/img/emb_lion.png', opponents: 3, ai: 2, reward: 140),
  LevelDef(10, 'Béhanzin', '1889 – 1894', 'Le requin',
      'Béhanzin, « le requin », résiste à la conquête coloniale française avant d\'être exilé.',
      'Mode Requin : 3 rois et seulement 8 secondes par tour.',
      emblem: 'assets/img/emb_requin.png', opponents: 3, ai: 2, turnSeconds: 8, reward: 160),
  LevelDef(11, 'Agoli-Agbo', '1894 – 1900', 'Le dernier règne',
      'Agoli-Agbo monte sur le trône sous l\'autorité coloniale. Il est le dernier roi à régner sur le Danxomè.',
      'Défi : cartes cachées et Agojie à +4.',
      opponents: 3, ai: 2, hiddenCounts: true, agojieDraw: 4, reward: 180),
  LevelDef(12, 'Le Trône', 'Danxomè', 'Le trône du Danxomè',
      'Affronte les plus grands rois réunis. Celui qui remporte deux manches est sacré Roi du Danxomè.',
      'Boss final : gagne 2 manches contre 3 rois.',
      emblem: 'assets/img/emb_lion.png', opponents: 3, ai: 2, roundsToWin: 2, reward: 400),
];

/// Progression du joueur (étoiles, niveaux débloqués, vies).
class Progress {
  static const maxLives = 5;
  static const regenMinutes = 20;

  static Future<bool> passActive() async =>
      ((await SharedPreferences.getInstance()).getInt('pass_until') ?? 0) > DateTime.now().millisecondsSinceEpoch;

  static Future<Map<int, int>> stars() async {
    final sp = await SharedPreferences.getInstance();
    final m = <int, int>{};
    for (final l in levels) {
      m[l.n] = sp.getInt('stars_${l.n}') ?? 0;
    }
    return m;
  }

  static Future<int> totalStars() async => (await stars()).values.fold<int>(0, (a, b) => a + b);

  static Future<Set<int>> bought() async =>
      ((await SharedPreferences.getInstance()).getStringList('lvl_bought') ?? []).map(int.parse).toSet();

  static Future<bool> isOpen(int n) async {
    if (n <= 3) return true;
    if (await passActive()) return true;
    final s = await stars();
    if ((s[n - 1] ?? 0) > 0) return true;
    return (await bought()).contains(n);
  }

  /// Enregistre un résultat ; renvoie true si c'est la première victoire.
  static Future<bool> saveStars(int n, int st) async {
    final sp = await SharedPreferences.getInstance();
    final old = sp.getInt('stars_$n') ?? 0;
    if (st > old) await sp.setInt('stars_$n', st);
    return old == 0 && st > 0;
  }

  static Future<void> unlock(int n) async {
    final sp = await SharedPreferences.getInstance();
    final b = sp.getStringList('lvl_bought') ?? [];
    if (!b.contains('$n')) b.add('$n');
    await sp.setStringList('lvl_bought', b);
  }

  /// Vies actuelles (avec régénération dans le temps).
  static Future<int> lives() async {
    final sp = await SharedPreferences.getInstance();
    var l = sp.getInt('lives') ?? maxLives;
    var t = sp.getInt('lives_t') ?? DateTime.now().millisecondsSinceEpoch;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (l < maxLives) {
      final gained = (now - t) ~/ (regenMinutes * 60000);
      if (gained > 0) {
        l = (l + gained).clamp(0, maxLives);
        t = t + gained * regenMinutes * 60000;
      }
    } else {
      t = now;
    }
    await sp.setInt('lives', l);
    await sp.setInt('lives_t', t);
    return l;
  }

  /// Minutes avant la prochaine vie.
  static Future<int> nextLifeIn() async {
    final sp = await SharedPreferences.getInstance();
    final t = sp.getInt('lives_t') ?? DateTime.now().millisecondsSinceEpoch;
    final left = regenMinutes * 60000 - (DateTime.now().millisecondsSinceEpoch - t);
    return (left / 60000).ceil().clamp(0, regenMinutes);
  }

  static Future<void> useLife() async {
    final l = await lives();
    final sp = await SharedPreferences.getInstance();
    if (l >= maxLives) await sp.setInt('lives_t', DateTime.now().millisecondsSinceEpoch);
    await sp.setInt('lives', (l - 1).clamp(0, maxLives));
  }

  static Future<void> refill() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setInt('lives', maxLives);
    await sp.setInt('lives_t', DateTime.now().millisecondsSinceEpoch);
  }

  // coffre du jour
  static Future<bool> chestReady() async {
    final sp = await SharedPreferences.getInstance();
    final d = sp.getString('chest_day');
    return d != _today();
  }

  static Future<void> openChest() async => (await SharedPreferences.getInstance()).setString('chest_day', _today());

  static String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }
}
