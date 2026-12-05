import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'account.dart';
import 'levels.dart';

/// Version Play Store : pas de paiement Mobile Money (règles Google Play).
const kPlayStore = bool.fromEnvironment('PLAY');

const kApi = 'https://danxomejeu.alwaysdata.net';

class Product {
  final String id, name, desc;
  final int price; // F CFA
  final String icon; // asset d'illustration
  const Product(this.id, this.name, this.desc, this.price, this.icon);
}

const products = <Product>[
  Product('sac300', 'Petit sac', '500 cauris', 300, 'assets/cards/cau_1.webp'),
  Product('sac1000', 'Grand sac', '2 200 cauris (+10 % offerts)', 1000, 'assets/cards/cau_10.webp'),
  Product('tresor3000', 'Trésor royal', '7 000 cauris + dos « Lion de Glèlè »', 3000, 'assets/cards/cau_13.webp'),
  Product('pass1000', 'Pass Roi · 30 jours', 'Tous les niveaux ouverts, cauris ×2, gros coffre', 1000, 'assets/cards/rec_13.webp'),
  Product('grands1500', 'Pack Grands Rois', 'Débloque les niveaux 4 à 8', 1500, 'assets/cards/tam_13.webp'),
  Product('royaume3000', 'Royaume complet', 'Débloque les 12 règnes pour toujours', 3000, 'assets/cards/cal_13.webp'),
];

class PayStart {
  final String? order, ref, checkoutUrl, error;
  const PayStart({this.order, this.ref, this.checkoutUrl, this.error});
}

class Pay {
  static Future<Map<String, dynamic>> _req(String method, String path, [Map<String, dynamic>? body]) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 70);
    try {
      final r = await c.openUrl(method, Uri.parse('$kApi$path'));
      r.headers.contentType = ContentType.json;
      if (Account.token != null) r.headers.set('authorization', 'Bearer ${Account.token}');
      if (body != null) r.write(jsonEncode(body));
      final res = await r.close().timeout(const Duration(seconds: 80));
      final txt = await res.transform(utf8.decoder).join();
      final j = (jsonDecode(txt.isEmpty ? '{}' : txt) as Map).cast<String, dynamic>();
      if (res.statusCode >= 400) j['error'] ??= 'Erreur ${res.statusCode}';
      return j;
    } catch (_) {
      return {'error': 'Connexion impossible. Vérifie ta connexion internet.'};
    } finally {
      c.close();
    }
  }

  static Future<PayStart> start(String product, String phone, String operator) async {
    final sp = await SharedPreferences.getInstance();
    final j = await _req('POST', '/pay/init', {
      'product': product,
      'phone': phone,
      'operator': operator,
    });
    if (j['error'] != null) return PayStart(error: j['error'].toString());
    final order = j['order'] as String, ref = j['ref'].toString();
    // on garde la commande pour la reprendre si l'appli est fermée
    final pend = sp.getStringList('pay_pending') ?? [];
    pend.add('$order|$ref');
    await sp.setStringList('pay_pending', pend);
    await sp.setString('pay_phone', phone);
    await sp.setString('pay_op', operator);
    return PayStart(order: order, ref: ref, checkoutUrl: j['checkoutUrl'] as String?);
  }

  /// 'SUCCEEDED' | 'FAILED' | 'PENDING'
  static Future<String> check(String order, String ref) async {
    final j = await _req('GET', '/pay/check?order=${Uri.encodeComponent(order)}&ref=${Uri.encodeComponent(ref)}');
    final st = (j['status'] ?? 'PENDING').toString();
    if (j['profile'] is Map) await Account.applyProfile(j);
    if (st == 'SUCCEEDED' && j['delivered'] == true && order.startsWith('pass1000')) await Progress.refill();
    if (st != 'PENDING') await _forget(order);
    return st;
  }

  /// Vérifie les commandes restées en attente. Renvoie les produits livrés.
  static Future<List<String>> resume() async {
    final sp = await SharedPreferences.getInstance();
    final done = <String>[];
    for (final e in List<String>.from(sp.getStringList('pay_pending') ?? [])) {
      final parts = e.split('|');
      if (parts.length != 2) continue;
      if (await check(parts[0], parts[1]) == 'SUCCEEDED') done.add(parts[0].split('.').first);
    }
    return done;
  }

  static Future<void> _forget(String order) async {
    final sp = await SharedPreferences.getInstance();
    final pend = (sp.getStringList('pay_pending') ?? [])..removeWhere((e) => e.startsWith('$order|'));
    await sp.setStringList('pay_pending', pend);
  }

  static Future<bool> passActive() async => Account.passActive;

  static Future<int> passDaysLeft() async {
    final d = (Account.passUntil - DateTime.now().millisecondsSinceEpoch) / 86400000;
    return d <= 0 ? 0 : d.ceil();
  }
}
