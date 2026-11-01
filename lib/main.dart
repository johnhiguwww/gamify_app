// ## widgets e temas do Flutter
import 'package:flutter/material.dart';
// ## necessário para usar Supabase.instance aqui no main
import 'package:supabase_flutter/supabase_flutter.dart';
// ## tela que decide entre login e app
import 'screens/auth/auth_gate.dart';
// ## inicialização do Supabase
import 'services/supabase_service.dart';
// ## descobre o endereço atual da API (túnel da Cloudflare)
import 'services/gamify_api_service.dart';
// ## tema escuro do app
import 'theme/app_theme.dart';

void main() async {
  // ## garante que o Flutter está pronto antes de usar plugins
  WidgetsFlutterBinding.ensureInitialized();
  // ## inicia o Supabase
  await SupabaseService.init();
  // #!! descobre o endereço atual da API antes de abrir as telas
  // ## (só faz algo quando o build recebeu --dart-define=API_GIST_ID=...)
  await GamifyApiService.discoverBaseUrl();

  // #t apagar este bloco depois de mandar os dados para o João Paulo
  // ## escuta o login: roda toda vez que o estado de autenticação muda
  Supabase.instance.client.auth.onAuthStateChange.listen((data) {
    // ## sessão devolvida pelo login (nula quando ninguém está logado)
    final session = data.session;
    // ## só imprime quando existe alguém logado
    if (session != null) {
      // ## ID do usuário logado
      debugPrint('ID: ${session.user.id}');
      debugPrint('Email: ${session.user.email}');
      // ## confirma se o token veio, sem mostrar o valor
            // ## mostra o token de acesso completo (tratar como senha, enviar só ao João Paulo)
      debugPrint('Token: ${session.accessToken}');
    }
  });

  // ## abre o app
  runApp(const GamifyApp());
}

// #$ widget raiz do app
class GamifyApp extends StatelessWidget {
  const GamifyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gamify',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      // #!! largura máxima pra manter o layout mobile centralizado quando
      // rodando no navegador (Web) em telas largas de desktop.
      builder: (context, child) {
        return Container(
          color: const Color(0xFF05070B),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: child,
            ),
          ),
        );
      },
      home: const AuthGate(),
    );
  }
}