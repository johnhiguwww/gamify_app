// ## widgets e temas do Flutter
// ## min(): menor de dois números (usado no limite de largura do app)
import 'dart:math' as math;
import 'package:flutter/material.dart';
// ## SystemChrome: libera as orientações da tela (em pé e deitado)
import 'package:flutter/services.dart';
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
// ## larguras de celular, tablet e tela larga
import 'theme/responsive.dart';

void main() async {
  // ## garante que o Flutter está pronto antes de usar plugins
  WidgetsFlutterBinding.ensureInitialized();
  // #!! libera as 4 orientações: o app gira junto com o tablet/celular
  // ## (o layout se adapta pelo Responsive: deitado = abas na lateral)
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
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
      // #!! responsivo: celular e tablet usam a tela inteira; em telas muito
      // largas (computador) o app fica centralizado com no máximo 1200 px.
      // ## o MediaQuery é ajustado para a largura real do app, assim as telas
      // sabem se estão num celular, num tablet ou numa tela larga.
      builder: (context, child) {
        // #v informações da tela (tamanho, margens do sistema)
        final media = MediaQuery.of(context);
        // #v largura do app: a da tela, até o limite de 1200 px
        final width = math.min(media.size.width, Responsive.maxApp);
        return Container(
          color: const Color(0xFF05070B),
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            child: MediaQuery(
              data: media.copyWith(size: Size(width, media.size.height)),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
      home: const AuthGate(),
    );
  }
}