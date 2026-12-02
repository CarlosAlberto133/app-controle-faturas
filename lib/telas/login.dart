import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core.dart';
import 'widgets.dart';

/// ID do cliente **Web** criado no Google Cloud (o mesmo colocado no Supabase).
const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

bool _googleIniciado = false;
Future<GoogleSignIn> _google() async {
  final g = GoogleSignIn.instance;
  if (!_googleIniciado) {
    await g.initialize(serverClientId: googleWebClientId);
    _googleIniciado = true;
  }
  return g;
}

/// Chamado ao sair da conta, para o Google perguntar de novo qual conta usar.
Future<void> sairDoGoogle() async {
  if (googleWebClientId.isEmpty) return;
  try {
    await (await _google()).signOut();
  } catch (_) {}
}

class TelaLogin extends StatefulWidget {
  const TelaLogin({super.key});
  @override
  State<TelaLogin> createState() => _TelaLoginState();
}

class _TelaLoginState extends State<TelaLogin> {
  bool _ocupado = false;
  String? _msg;

  Future<void> _entrarComGoogle() async {
    setState(() {
      _ocupado = true;
      _msg = null;
    });
    try {
      final g = await _google();
      final conta = await g.authenticate();
      final idToken = conta.authentication.idToken;
      if (idToken == null) throw const AuthException('Google não devolveu o token.');
      await Supabase.instance.client.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: idToken);
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        setState(() => _msg = 'Não deu para entrar com o Google (${e.code.name}). Tente de novo.');
      }
    } on AuthException catch (e) {
      setState(() => _msg = 'O Supabase recusou o login do Google: ${e.message}');
    } catch (_) {
      setState(() => _msg = 'Sem conexão. Verifique a internet.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Cores.verde,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
          children: [
            const SizedBox(height: 180, child: CartaoIlustrado()),
            const SizedBox(height: 24),
            const Text('Acerta', style: TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: -0.8)),
            const SizedBox(height: 10),
            const Text('Cartão, salário, pix e quem te deve: todo o seu dinheiro em dia.',
                style: TextStyle(color: Cores.textoClaro, fontSize: 17, height: 1.45)),
            const SizedBox(height: 28),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Cores.tinta),
              onPressed: _ocupado || googleWebClientId.isEmpty ? null : _entrarComGoogle,
              icon: const _LogoGoogle(),
              label: const Text('Entrar com Google'),
            ),
            const SizedBox(height: 10),
            const Text('Primeira vez? A conta é criada na hora, com o seu Google.',
                textAlign: TextAlign.center, style: TextStyle(color: Cores.textoClaro, fontSize: 13)),
            if (_ocupado)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Center(child: CircularProgressIndicator(color: Colors.white)),
              ),
            if (_msg != null) ...[
              const SizedBox(height: 12),
              Text(_msg!, style: const TextStyle(color: Cores.lima, fontSize: 14, height: 1.4)),
            ],
            const SizedBox(height: 12),
            const Text('Só você vê as suas compras.',
                textAlign: TextAlign.center, style: TextStyle(color: Cores.textoClaro, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

/// "G" colorido do Google, desenhado (sem imagem externa).
class _LogoGoogle extends StatelessWidget {
  const _LogoGoogle();
  @override
  Widget build(BuildContext context) => SizedBox(width: 22, height: 22, child: CustomPaint(painter: _GPainter()));
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromLTWH(s.width * .1, s.height * .1, s.width * .8, s.height * .8);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * .18;
    const pi = 3.1415926;
    void arco(double ini, double vai, Color c) => canvas.drawArc(r, ini, vai, false, p..color = c);
    arco(-pi * .25, -pi * .5, const Color(0xFFEA4335)); // vermelho (topo)
    arco(-pi * .75, -pi * .5, const Color(0xFFFBBC05)); // amarelo (esquerda)
    arco(pi * .75, -pi * .55, const Color(0xFF34A853)); // verde (baixo)
    arco(pi * .2, -pi * .45, const Color(0xFF4285F4)); // azul (direita)
    canvas.drawLine(Offset(s.width * .5, s.height * .5), Offset(s.width * .92, s.height * .5), p..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
