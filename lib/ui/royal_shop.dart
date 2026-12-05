import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../game/pay.dart';
import 'common.dart';

/// Boutique royale : achats en F CFA par Mobile Money (SasPay).
class RoyalShopScreen extends StatefulWidget {
  const RoyalShopScreen({super.key});
  @override
  State<RoyalShopScreen> createState() => _RoyalShopScreenState();
}

class _RoyalShopScreenState extends State<RoyalShopScreen> {
  int cauris = 0, passDays = 0;

  @override
  void initState() {
    super.initState();
    _load();
    Pay.resume().then((done) {
      if (done.isNotEmpty && mounted) {
        _toast('Achat livré ! Merci pour ton soutien 👑');
        _load();
      }
    });
  }

  Future<void> _load() async {
    final c = await Store.cauris();
    final d = await Pay.passDaysLeft();
    if (mounted) {
      setState(() {
        cauris = c;
        passDays = d;
      });
    }
  }

  void _toast(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t, style: inter(14)), backgroundColor: const Color(0xFF3A140C)));

  Future<void> _buy(Product p) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E130C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => _PaySheet(product: p),
    );
    if (ok == true) {
      Sfx.play('win');
      _toast('${p.name} : livré ! Merci 👑');
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Backdrop(
        image: 'assets/img/tissu.jpg',
        dark: 0.82,
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(18, 4, 18, 30), children: [
            Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_ios_new, color: kCream)),
              Expanded(child: Text('Boutique royale', style: playfair(22))),
              GlassBox(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                radius: 16,
                child: Row(children: [const Icon(Icons.circle, size: 10, color: kGold), const SizedBox(width: 6), Text('$cauris', style: inter(14, bold: true))]),
              ),
            ]),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.phone_android, color: kGold, size: 16),
              const SizedBox(width: 6),
              Text(kPlayStore ? 'Bientôt disponible' : 'Paiement MTN · Moov · Celtiis', style: inter(12, color: kGold, bold: true)),
            ]),
            if (passDays > 0) ...[
              const SizedBox(height: 12),
              GlassBox(
                border: kGold,
                child: Row(children: [
                  const Icon(Icons.workspace_premium, color: kGold),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Pass Roi actif · encore $passDays jour${passDays > 1 ? 's' : ''}', style: inter(14, bold: true))),
                ]),
              ),
            ],
            const SizedBox(height: 16),
            if (kPlayStore)
              GlassBox(
                border: kGold,
                padding: const EdgeInsets.all(18),
                child: Column(children: [
                  const Icon(Icons.storefront, color: kGold, size: 40),
                  const SizedBox(height: 10),
                  Text('La boutique arrive bientôt sur cette version.', textAlign: TextAlign.center, style: inter(15, bold: true)),
                  const SizedBox(height: 6),
                  Text('En attendant, gagne des cauris en jouant, en ouvrant le coffre du jour et en conquérant les 12 règnes.',
                      textAlign: TextAlign.center, style: inter(13, color: kMuted)),
                ]),
              )
            else
              for (final p in products) _item(p),
            const SizedBox(height: 10),
            Text('Les achats sont liés à ce téléphone. Les cauris ne s\'échangent pas contre de l\'argent.',
                textAlign: TextAlign.center, style: inter(11, color: kMuted)),
          ]),
        ),
      ),
    );
  }

  Widget _item(Product p) {
    final best = p.id == 'royaume3000' || p.id == 'pass1000';
    return GestureDetector(
      onTap: () => _buy(p),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(colors: best ? [const Color(0xFF7A2E1D), const Color(0xFF2A0E08)] : [const Color(0xCC1E130C), const Color(0xCC120C08)]),
          border: Border.all(color: best ? kGold : Colors.white12, width: best ? 1.5 : 1),
          boxShadow: best ? [BoxShadow(color: kGold.withValues(alpha: 0.25), blurRadius: 18)] : const [],
        ),
        child: Row(children: [
          Transform.rotate(angle: -0.08, child: CardImage(p.icon, width: 52)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(p.name, style: inter(16, bold: true))),
                if (best) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(8)),
                    child: Text('TOP', style: inter(9, bold: true, color: kDark)),
                  ),
                ],
              ]),
              const SizedBox(height: 2),
              Text(p.desc, style: inter(12, color: const Color(0xFFE9C98A))),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFF2C863), kGold2]), borderRadius: BorderRadius.circular(16)),
            child: Text('${p.price} F', style: inter(14, bold: true, color: kDark)),
          ),
        ]),
      ),
    );
  }
}

class _PaySheet extends StatefulWidget {
  final Product product;
  const _PaySheet({required this.product});
  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  final _phone = TextEditingController();
  String _op = 'mtn';
  String? _err;
  bool _busy = false, _waiting = false;
  Timer? _poll;
  int _tries = 0;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((sp) {
      final ph = sp.getString('pay_phone') ?? sp.getString('phone') ?? '';
      if (mounted) {
        setState(() {
          _phone.text = ph;
          _op = sp.getString('pay_op') ?? 'mtn';
        });
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _pay() async {
    if (_phone.text.replaceAll(RegExp(r'\D'), '').length < 8) {
      setState(() => _err = 'Entre ton numéro Mobile Money.');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    final r = await Pay.start(widget.product.id, _phone.text, _op);
    if (!mounted) return;
    if (r.error != null) {
      setState(() {
        _busy = false;
        _err = r.error;
      });
      return;
    }
    if (r.checkoutUrl != null && r.checkoutUrl!.isNotEmpty) {
      await launchUrl(Uri.parse(r.checkoutUrl!), mode: LaunchMode.externalApplication);
    }
    setState(() {
      _busy = false;
      _waiting = true;
    });
    _poll = Timer.periodic(const Duration(seconds: 5), (t) async {
      _tries++;
      final st = await Pay.check(r.order!, r.ref!);
      if (!mounted) return;
      if (st == 'SUCCEEDED') {
        t.cancel();
        Navigator.pop(context, true);
      } else if (st == 'FAILED') {
        t.cancel();
        setState(() {
          _waiting = false;
          _err = 'Paiement refusé ou annulé. Tu peux réessayer.';
        });
      } else if (_tries > 36) {
        t.cancel();
        setState(() {
          _waiting = false;
          _err = 'Toujours en attente. Si tu as validé, ton achat arrivera à ta prochaine visite de la boutique.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 18, 22, 22 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 16),
        Text(p.name, style: playfair(22)),
        Text(p.desc, textAlign: TextAlign.center, style: inter(13, color: kMuted)),
        const SizedBox(height: 6),
        Text('${p.price} F CFA', style: cinzel(30, color: kGold)),
        const SizedBox(height: 16),
        if (_waiting) ...[
          const SizedBox(height: 10),
          const CircularProgressIndicator(color: kGold),
          const SizedBox(height: 16),
          Text('Valide le paiement sur ton téléphone', style: inter(15, bold: true)),
          const SizedBox(height: 6),
          Text('Tu vas recevoir une demande de ${p.price} F. Entre ton code secret Mobile Money pour confirmer.',
              textAlign: TextAlign.center, style: inter(13, color: kMuted)),
          const SizedBox(height: 10),
        ] else ...[
          Row(children: [
            for (final o in const [('mtn', 'MTN', Color(0xFFFFCB05)), ('moov', 'Moov', Color(0xFF0066B3)), ('celtiis', 'Celtiis', Color(0xFFE30613))]) ...[
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _op = o.$1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: _op == o.$1 ? o.$3.withValues(alpha: 0.25) : Colors.black38,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _op == o.$1 ? o.$3 : Colors.white12, width: _op == o.$1 ? 2 : 1),
                    ),
                    alignment: Alignment.center,
                    child: Text(o.$2, style: inter(14, bold: true)),
                  ),
                ),
              ),
              if (o.$1 != 'celtiis') const SizedBox(width: 8),
            ]
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            style: inter(16, bold: true),
            decoration: InputDecoration(
              hintText: '01 XX XX XX XX',
              hintStyle: inter(15, color: kMuted),
              prefixIcon: const Icon(Icons.phone_android, color: kGold),
              filled: true,
              fillColor: Colors.black45,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: kGold, width: 2)),
            ),
          ),
          if (_err != null) ...[
            const SizedBox(height: 10),
            Text(_err!, textAlign: TextAlign.center, style: inter(13, color: kRed, bold: true)),
          ],
          const SizedBox(height: 16),
          _busy
              ? const Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(color: kGold))
              : GoldButton('PAYER ${p.price} F', height: 54, fontSize: 17, onTap: _pay),
          const SizedBox(height: 8),
          Text('Paiement sécurisé par SasPay', style: inter(11, color: kMuted)),
        ],
      ]),
    );
  }
}
