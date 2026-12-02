import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';
import 'nativo.dart';
import 'repo.dart';
import 'telas/inicio.dart';
import 'telas/login.dart';
import 'telas/primeiro_acesso.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseKey = String.fromEnvironment('SUPABASE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  Nativo.iniciar();
  if (supabaseUrl.isNotEmpty) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  }
  runApp(const FaturaApp());
}

class FaturaApp extends StatelessWidget {
  const FaturaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final esquema = ColorScheme.fromSeed(
      seedColor: Cores.verde,
      primary: Cores.verde,
      surface: Colors.white,
      onSurface: Cores.tinta,
    );
    return MaterialApp(
      title: 'Acerta',
      debugShowCheckedModeBanner: false,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: esquema,
        scaffoldBackgroundColor: Colors.white,
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFD5DDD9))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFD5DDD9))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Cores.verde, width: 2)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: Cores.verde,
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      home: supabaseUrl.isEmpty ? const _SemConfiguracao() : const _Portao(),
    );
  }
}

/// Decide qual tela mostrar: login, primeiro acesso ou o app.
class _Portao extends StatelessWidget {
  const _Portao();

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        final user = auth.currentUser;
        if (user == null) return const TelaLogin();
        return _ComUsuario(key: ValueKey(user.id));
      },
    );
  }
}

class _ComUsuario extends StatefulWidget {
  const _ComUsuario({super.key});
  @override
  State<_ComUsuario> createState() => _ComUsuarioState();
}

class _ComUsuarioState extends State<_ComUsuario> {
  final repo = Repo();

  @override
  void initState() {
    super.initState();
    repo.iniciar();
  }

  @override
  void dispose() {
    repo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        if (repo.semFamilia) return TelaPrimeiroAcesso(repo: repo);
        if (repo.familia == null && repo.erro != null) return _Erro(repo: repo);
        if (repo.carregando || repo.familia == null) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return TelaInicio(repo: repo);
      },
    );
  }
}

class _Erro extends StatelessWidget {
  final Repo repo;
  const _Erro({required this.repo});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(repo.erro ?? '', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: repo.iniciar, child: const Text('Tentar de novo')),
              TextButton(onPressed: repo.sair, child: const Text('Sair da conta')),
            ]),
          ),
        ),
      );
}

class _SemConfiguracao extends StatelessWidget {
  const _SemConfiguracao();
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Falta configurar o Supabase.\n\nRode o app com:\nflutter run --dart-define-from-file=env.json',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
}
