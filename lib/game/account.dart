import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';

const kApiBase = 'https://danxomejeu.alwaysdata.net';

/// Compte joueur gardé sur le serveur (cauris, achats, étoiles, déblocages).
/// Le téléphone garde seulement une copie du profil pour l'affichage hors ligne.
class Account {
  static Map<String, dynamic> profile = {};
  static String? _token;

  static Future<SharedPreferences> get _sp => SharedPreferences.getInstance();

  static Future<void> load() async {
    final sp = await _sp;
    _token = sp.getString('acc_token');
    final raw = sp.getString('acc_profile');
    if (raw != null) {
      try {
        profile = (jsonDecode(raw) as Map).cast<String, dynamic>();
      } catch (_) {}
    }
  }

  static bool get hasAccount => _token != null && _token!.isNotEmpty;
  static String? get token => _token;
  static String? get recoveryCode => _recovery;
  static String? _recovery;

  static Future<void> _store(Map j) async {
    final sp = await _sp;
    if (j['token'] != null) {
      _token = j['token'] as String;
      await sp.setString('acc_token', _token!);
    }
    if (j['recovery'] != null) {
      _recovery = j['recovery'] as String;
      await sp.setString('acc_recovery', _recovery!);
    }
    if (j['profile'] is Map) {
      profile = (j['profile'] as Map).cast<String, dynamic>();
      await sp.setString('acc_profile', jsonEncode(profile));
      await sp.setString('name', profile['name']?.toString() ?? 'Joueur');
      if (profile['color'] is int) await sp.setInt('avatar', profile['color'] as int);
      await sp.setString('back', profile['back']?.toString() ?? 'assets/cards/dos.webp');
      await sp.setBool('registered', true);
    }
  }

  static Future<String?> savedRecovery() async => _recovery ??= (await _sp).getString('acc_recovery');

  static Future<Map<String, dynamic>> _req(String method, String path, [Map<String, dynamic>? body]) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 40);
    try {
      final r = await c.openUrl(method, Uri.parse('$kApiBase$path'));
      r.headers.contentType = ContentType.json;
      if (_token != null) r.headers.set('authorization', 'Bearer $_token');
      if (body != null) r.write(jsonEncode(body));
      final res = await r.close().timeout(const Duration(seconds: 45));
      final txt = await res.transform(utf8.decoder).join();
      final j = (jsonDecode(txt.isEmpty ? '{}' : txt) as Map).cast<String, dynamic>();
      if (res.statusCode >= 400) j['error'] ??= 'Erreur ${res.statusCode}';
      j['_status'] = res.statusCode;
      return j;
    } catch (_) {
      return {'error': 'Pas de connexion internet. Réessaie.', '_status': 0};
    } finally {
      c.close();
    }
  }

  /// Crée le compte sur le serveur.
  static Future<String?> register(String name, int color, String phone) async {
    final j = await _req('POST', '/api/register', {'name': name, 'color': color, 'phone': phone});
    if (j['error'] != null) return j['error'].toString();
    await _store(j);
    return null;
  }

  /// Restaure un compte avec son code de récupération (nouveau téléphone).
  static Future<String?> recover(String code) async {
    final j = await _req('POST', '/api/recover', {'code': code});
    if (j['error'] != null) return j['error'].toString();
    await _store(j);
    return null;
  }

  static Future<void> refresh() async {
    if (!hasAccount) return;
    final j = await _req('GET', '/api/me');
    if (j['profile'] != null) await _store(j);
  }

  /// Action côté serveur. Renvoie la réponse (avec 'error' en cas de refus).
  static Future<Map<String, dynamic>> act(String a, [Map<String, dynamic>? d]) async {
    final j = await _req('POST', '/api/act', {'a': a, 'd': d ?? {}});
    if (j['profile'] != null) await _store(j);
    return j;
  }

  static Future<void> applyProfile(Map j) => _store(j);

  // ---- lecture du profil en cache ----
  static int get cauris => (profile['cauris'] as num?)?.toInt() ?? 0;
  static List<String> get owned => ((profile['owned'] as List?) ?? ['assets/cards/dos.webp']).map((e) => e.toString()).toList();
  static Map<int, int> get stars {
    final m = <int, int>{};
    ((profile['stars'] as Map?) ?? {}).forEach((k, v) => m[int.tryParse(k.toString()) ?? 0] = (v as num).toInt());
    return m;
  }

  static Set<int> get bought => ((profile['bought'] as List?) ?? []).map((e) => (e as num).toInt()).toSet();
  static int get passUntil => (profile['passUntil'] as num?)?.toInt() ?? 0;
  static bool get passActive => passUntil > DateTime.now().millisecondsSinceEpoch;
  static bool get chestReady => profile['chestReady'] == true;
  static int get games => (profile['games'] as num?)?.toInt() ?? 0;
  static int get wins => (profile['wins'] as num?)?.toInt() ?? 0;
  static String get id => profile['id']?.toString() ?? '';
}
