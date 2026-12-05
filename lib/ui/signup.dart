import 'package:flutter/material.dart';
import 'common.dart';
import '../game/account.dart';

/// Inscription rapide : pseudo + couleur d'avatar (+ WhatsApp facultatif).
class SignupScreen extends StatefulWidget {
  final Widget next;
  const SignupScreen({super.key, required this.next});
  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  static const _colors = [0xFF7A2E1D, 0xFF1F5C45, 0xFF2F4E86, 0xFF8A5A1C, 0xFF5B2A6E, 0xFF9E2B25];
  int _color = _colors.first;
  String? _err;
  bool _busy = false;

  Future<void> _recover() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1E130C),
        title: Text('Récupérer mon compte', style: playfair(20)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Entre ton code de récupération (affiché dans Profil & boutique de ton ancien téléphone).', style: inter(13, color: kMuted)),
          const SizedBox(height: 12),
          TextField(controller: ctrl, style: inter(18, bold: true), textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(hintText: 'XXXX-XXXX-XXXX')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Annuler', style: inter(14))),
          TextButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: Text('Récupérer', style: inter(14, color: kGold, bold: true))),
        ],
      ),
    );
    if (code == null || code.isEmpty) return;
    setState(() => _busy = true);
    final err = await Account.recover(code);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _err = err;
      });
      return;
    }
    await Store.loadBack();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => widget.next));
  }

  Future<void> _go() async {
    final n = _name.text.trim();
    if (n.length < 2) {
      setState(() => _err = 'Choisis un pseudo (2 lettres minimum).');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    final err = await Account.register(n.length > 16 ? n.substring(0, 16) : n, _color, _phone.text.trim());
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _err = err;
      });
      return;
    }
    await Store.loadBack();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => widget.next));
  }

  InputDecoration _dec(String hint, IconData ic) => InputDecoration(
        hintText: hint,
        hintStyle: inter(15, color: kMuted),
        prefixIcon: Icon(ic, color: kGold),
        filled: true,
        fillColor: Colors.black45,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0x55E2B04A))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0x55E2B04A))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: kGold, width: 2)),
      );

  @override
  Widget build(BuildContext context) {
    final n = _name.text.trim();
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Backdrop(
        image: 'assets/img/tissu.jpg',
        dark: 0.82,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 30, 24, 24),
            child: Column(children: [
              Text('DANXOMÈ', style: cinzel(40, ls: 4)),
              const SizedBox(height: 4),
              Text('CRÉE TON PROFIL DE JOUEUR', style: inter(12, color: kGold, bold: true, ls: 3)),
              const SizedBox(height: 30),
              Avatar(n.isEmpty ? '?' : n[0].toUpperCase(), Color(_color), size: 96),
              const SizedBox(height: 18),
              Wrap(spacing: 12, children: [
                for (final c in _colors)
                  GestureDetector(
                    onTap: () => setState(() => _color = c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(color: c == _color ? kGold : Colors.white24, width: c == _color ? 3 : 1),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 26),
              TextField(
                controller: _name,
                maxLength: 16,
                style: inter(16, bold: true),
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() => _err = null),
                decoration: _dec('Ton pseudo', Icons.person_outline).copyWith(counterText: ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                style: inter(16),
                decoration: _dec('WhatsApp (facultatif)', Icons.phone_outlined),
              ),
              if (_err != null) ...[
                const SizedBox(height: 10),
                Text(_err!, style: inter(13, color: kRed, bold: true)),
              ],
              const SizedBox(height: 26),
              _busy
                  ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(color: kGold))
                  : GoldButton('COMMENCER', height: 56, fontSize: 18, onTap: _go),
              const SizedBox(height: 8),
              TextButton(onPressed: _busy ? null : _recover, child: Text('J\'ai déjà un compte', style: inter(14, color: kGold, bold: true))),
              const SizedBox(height: 14),
              Text('🎁 100 cauris offerts à l\'inscription', style: inter(13, color: kGold)),
            ]),
          ),
        ),
      ),
    );
  }
}
