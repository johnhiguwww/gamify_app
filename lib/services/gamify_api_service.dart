import 'dart:convert';
// ## kIsWeb: diz se o app está rodando no navegador (true) ou no Android (false)
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import '../models/attribute.dart';
import '../models/user_profile.dart';
import '../models/mission.dart';
import '../models/task.dart';
import '../models/store_item.dart';
import 'auth_service.dart';
import 'current_user.dart';
import 'task_icon_storage.dart';

// #$ GamifyApiService — encapsula as chamadas HTTP pra sua API Java
// (Spring Boot). #!! troque baseUrl pela URL onde a API estiver hospedada.
// Enquanto estiver testando local, use http://localhost:8080.
class GamifyApiService {
  GamifyApiService._();
  static final GamifyApiService instance = GamifyApiService._();

  // #v endereço FIXO da API informado na hora do build (vazio se não informado)
  // ## ex.: flutter build web --dart-define=API_BASE_URL=https://minha-api.com/api
  static const String _apiFromBuild = String.fromEnvironment('API_BASE_URL');

  // #v id do Gist do GitHub onde o servidor publica o endereço atual da API
  // ## ex.: flutter build web --dart-define=API_GIST_ID=0123abcd...
  // #!! usado com o túnel rápido da Cloudflare, cujo endereço MUDA a cada
  // reinício do PC velho: o iniciar.sh grava o endereço novo nesse Gist
  static const String _apiGistId = String.fromEnvironment('API_GIST_ID');

  // #v endereço descoberto no Gist (null = ainda não descoberto ou falhou)
  static String? _discoveredUrl;

  // #f discoverBaseUrl — lê no Gist o endereço atual da API
  // ## chamado UMA vez no main(), antes de abrir o app
  // ## o Gist guarda o arquivo gamify-api.json: {"apiBaseUrl": "https://....trycloudflare.com/api"}
  // #!! se falhar (sem internet, Gist fora do ar), o app segue com o endereço
  // padrão (mesma origem + /api) e as telas mostram erro ao chamar a API
  static Future<void> discoverBaseUrl() async {
    // #if o build não trouxe o id do Gist (ex.: rodando local): nada a descobrir
    if (_apiGistId.isEmpty) return;
    try {
      // ## API do GitHub: sempre devolve a versão mais nova do Gist (sem cache longo)
      final uri = Uri.parse('https://api.github.com/gists/$_apiGistId');
      final response = await http
          .get(uri, headers: {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 8));
      // #if o GitHub não respondeu 200: mantém o padrão
      if (response.statusCode != 200) return;
      // #v corpo do Gist (lista de arquivos e o conteúdo de cada um)
      final gist = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      // #v texto do arquivo gamify-api.json (é um JSON dentro de texto)
      final content = (gist['files']?['gamify-api.json']?['content'] ?? '').toString();
      // #if arquivo vazio: mantém o padrão
      if (content.isEmpty) return;
      // #v endereço publicado pelo servidor
      final url = (jsonDecode(content) as Map<String, dynamic>)['apiBaseUrl']?.toString() ?? '';
      // #if veio um endereço https: passa a usar ele
      if (url.startsWith('https://')) _discoveredUrl = url;
    } catch (_) {
      // ## qualquer falha (timeout, JSON inválido): mantém o padrão
    }
  }

  // #f baseUrl — endereço base da API, sem "/" no final
  // ## ordem de preferência:
  //    1) API_BASE_URL do build (endereço fixo)
  //    2) endereço descoberto no Gist (túnel rápido da Cloudflare)
  //    3) mesma origem do site + "/api" (local com web_dev_config.yaml, ou Caddy)
  // #r ex.: https://algo.trycloudflare.com/api ou http://localhost:5000/api
  static String get baseUrl {
    // #if o build trouxe o endereço fixo: usa ele
    if (_apiFromBuild.isNotEmpty) return _apiFromBuild;
    // #elseif o Gist informou o endereço: usa ele
    if (_discoveredUrl != null) return _discoveredUrl!;
    // #if Android/celular/tablet: não existe "origem do site" (Uri.base.origin
    // quebraria); usa a API do PC pelo cabo USB (adb reverse tcp:8080 tcp:8080)
    if (!kIsWeb) return 'http://localhost:8080';
    // #else navegador: mesma origem do site, caminho /api
    return '${Uri.base.origin}/api';
  }

  // #f _headers — cabeçalhos de TODA chamada à API nova
  // #!! a API nova exige login: cada pedido leva o token JWT do Supabase no
  // cabeçalho "Authorization: Bearer <token>". A API descobre QUEM é o usuário
  // pelo token (campo "sub"), por isso as rotas usam /me e o corpo não leva
  // mais userId/profileUuid.
  // ## o Supabase renova o token sozinho; aqui sempre pegamos o atual
  // #p json: true quando o pedido tem corpo JSON (POST/PUT com dados)
  // #r mapa de cabeçalhos pronto para o http
  static Map<String, String> _headers({bool json = false}) {
    // #v token do usuário logado (null se ninguém estiver logado)
    final token = AuthService.instance.currentSession?.accessToken;
    return {
      // #if tem corpo JSON: avisa o formato
      if (json) 'Content-Type': 'application/json',
      // #if tem token: manda; sem token a API responde 401
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  // #f _check401 — erro claro quando o token foi recusado
  // #p response: resposta da API
  // #!! 401 = token ausente, vencido ou inválido (ex.: API sem SUPABASE_URL)
  static void _check401(http.Response response) {
    // #if a API recusou o login: pede para entrar de novo
    if (response.statusCode == 401) {
      throw Exception('Sessão expirada ou não autorizada (401). Saia e entre de novo.');
    }
  }

  // #f fetchProfile — GET /profiles/me (usuário vem do token); null se 404
  // #p userId: mantido só por compatibilidade com as telas (a API não usa mais)
  Future<UserProfile?> fetchProfile(String userId) async {
    final uri = Uri.parse('$baseUrl/profiles/me');
    final response = await http.get(uri, headers: _headers());
    _check401(response);
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw Exception('Erro ao buscar perfil (${response.statusCode}): ${response.body}');
    }
    return UserProfile.fromApi(jsonDecode(response.body));
  }

  // #f _refreshCurrentProfile — recarrega o perfil e atualiza o CurrentUser
  Future<void> _refreshCurrentProfile() async {
    try {
      final userId = AuthService.instance.currentUser?.id;
      if (userId == null) return;
      final profile = await fetchProfile(userId);
      if (profile != null) CurrentUser.profile = profile;
    } catch (_) {
      // ## falhar ao atualizar o cabeçalho não pode atrapalhar a operação
    }
  }

  // #f updateProfile — PUT /profiles/me, corpo {name, avatarUrl}
  // #!! a API SEMPRE grava os dois campos juntos e valida: name não pode ser
  // vazio e avatarUrl não pode ser vazio e precisa ser uma URL válida (400).
  // Para mudar só um dos dois, reenvie o valor atual do outro.
  // ## a API responde 200 com corpo vazio; por isso recarregamos o perfil
  // depois, e o CurrentUser avisa as telas (dashboard e perfil)
  // #p userId: id do usuário (igual ao id do perfil)
  // #p name: nome novo (ou o atual)
  // #p avatarUrl: link da foto nova (ou o atual)
  Future<void> updateProfile({
    required String userId,
    required String name,
    required String avatarUrl,
  }) async {
    final uri = Uri.parse('$baseUrl/profiles/me');
    final response = await http.put(
      uri,
      headers: _headers(json: true),
      body: jsonEncode({'name': name, 'avatarUrl': avatarUrl}),
    );
    _check401(response);
    // #if 404: o perfil não existe na API
    if (response.statusCode == 404) {
      throw Exception('Perfil não encontrado na API.');
    }
    // #if outro status: mostra código e corpo (utf8 para manter os acentos)
    if (response.statusCode != 200) {
      throw Exception(
          'Erro ao atualizar perfil (${response.statusCode}): ${utf8.decode(response.bodyBytes)}');
    }
    // ## recarrega o perfil para a tela mostrar o novo nome e a nova foto
    final profile = await fetchProfile(userId);
    if (profile == null) {
      throw Exception('Perfil salvo, mas não foi possível recarregar.');
    }
    CurrentUser.profile = profile;
  }

  // #f createOrGetProfile — POST /profiles/new (chamado após o login)
  // #!! essa rota NÃO existe no ProfileController do Java (conferido);
  // hoje essa chamada deve falhar e o AuthGate cai no perfil temporário
  Future<UserProfile> createOrGetProfile({
    required String userId,
    required String email,
    required String name,
    String avatarUrl = '',
  }) async {
    final uri = Uri.parse('$baseUrl/profiles/new');
    final response = await http.post(
      uri,
      headers: _headers(json: true),
      body: jsonEncode({
        'userId': userId,
        'email': email,
        'name': name,
        'avatarUrl': avatarUrl,
      }),
    );
    _check401(response);
    if (response.statusCode != 200) {
      throw Exception('Erro ao criar perfil (${response.statusCode}): ${response.body}');
    }
    return UserProfile.fromApi(jsonDecode(response.body));
  }

  // #f createTask — POST /tasks/newtask (TasksInputDTO)
  // frequency: UNIQUE, DAILY, WEEKLY ou MONTHLY; attributes: snake_case
  // #p partOfMission: true quando a tarefa será vinculada a uma missão
  // #!!! na Nova Missão NÃO esquecer o partOfMission: true
  // #r id (UUID em texto) da tarefa criada, lido do TasksOutPutDTO
  Future<String> createTask({
    required String profileUuid,
    required String title,
    required String description,
    required int reward,
    required int experience,
    required String attributes,
    required String frequency,
    List<String>? daysOfWeek,
    bool partOfMission = false,
  }) async {
    final uri = Uri.parse('$baseUrl/tasks/newtask');
    final response = await http.post(
      uri,
      headers: _headers(json: true),
      body: jsonEncode({
        // ## profileUuid não vai mais: a API usa o usuário do token
        'title': title,
        'description': description,
        'reward': reward,
        'experience': experience,
        'attributes': attributes,
        'frequency': frequency,
        if (daysOfWeek != null) 'daysOfWeek': daysOfWeek,
        'partOfMission': partOfMission,
      }),
    );
    _check401(response);
    if (response.statusCode != 201 && response.statusCode != 200) {
      throw Exception(
          'Erro ao criar tarefa (${response.statusCode}): ${utf8.decode(response.bodyBytes)}');
    }
    // ## o TasksOutPutDTO traz o campo "id" (UUID)
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final id = data['id'];
    // #if a API não devolveu o id: não dá para vincular a missão
    if (id == null) {
      throw Exception('A API criou a tarefa mas não devolveu o id.');
    }
    return id.toString();
  }

  // #f updateTask — PUT /tasks/update?taskId={id}, corpo TasksInputDTO
  // #!! a API devolve o TasksOutPutDTO (200); 404 se a tarefa não existe;
  // 400 se os dados forem inválidos (ex.: expirationDate no passado)
  // #p taskId: id da tarefa a editar (vai na query, não no corpo)
  Future<void> updateTask({
    required String taskId,
    required String profileUuid,
    required String title,
    required String description,
    required int reward,
    required int experience,
    required String attributes,
    required String frequency,
    List<String>? daysOfWeek,
    bool partOfMission = false,
  }) async {
    final uri = Uri.parse('$baseUrl/tasks/update').replace(queryParameters: {'taskId': taskId});
    final response = await http.put(
      uri,
      headers: _headers(json: true),
      body: jsonEncode({
        // ## profileUuid não vai mais: a API usa o usuário do token
        'title': title,
        'description': description,
        'reward': reward,
        'experience': experience,
        'attributes': attributes,
        'frequency': frequency,
        if (daysOfWeek != null) 'daysOfWeek': daysOfWeek,
        'partOfMission': partOfMission,
      }),
    );
    _check401(response);
    // #if 404: tarefa não encontrada
    if (response.statusCode == 404) {
      throw Exception('Tarefa não encontrada na API.');
    }
    if (response.statusCode != 200) {
      throw Exception(
          'Erro ao editar tarefa (${response.statusCode}): ${utf8.decode(response.bodyBytes)}');
    }
  }

  // #f fetchTasks — GET /profiles/me/my_tasks (lista de TasksDTO)
  // #r tarefas com o ícone/atributo do navegador já aplicados
  Future<List<GamifyTask>> fetchTasks(String userId) async {
    final uri = Uri.parse('$baseUrl/profiles/me/my_tasks');
    final response = await http.get(uri, headers: _headers());
    _check401(response);
    if (response.statusCode != 200) {
      throw Exception('Erro ao listar tarefas (${response.statusCode}): ${response.body}');
    }
    final list = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
    // #v tarefas como vieram da API (ícone padrão, sem atributo)
    final tasks = [for (final e in list) GamifyTask.fromJson(e as Map<String, dynamic>)];
    // ## aplica o ícone e o atributo guardados no navegador (TaskIconStorage)
    return TaskIconStorage.applyIcons(tasks);
  }

  // #f deleteTask — DELETE /tasks/delete?taskId={id}
  // ## confirmado no TaskController/TaskService: 200 sem corpo; 404 se não
  // existe; 400 se a tarefa já estiver ENCERRADA (finished) — a API não deixa
  // apagar tarefa concluída de vez
  // #!! a API não verifica missão: apagar uma tarefa vinculada a uma missão
  // deve falhar no banco (chave estrangeira) e voltar erro 500 (NÃO testado)
  // ## depois de apagar, remove o ícone/atributo guardados no navegador
  // #p taskId: id da tarefa
  Future<void> deleteTask(String taskId) async {
    final uri = Uri.parse('$baseUrl/tasks/delete').replace(queryParameters: {'taskId': taskId});
    final response = await http.delete(uri, headers: _headers());
    _check401(response);
    // #if 404: a tarefa já não existe
    if (response.statusCode == 404) {
      throw Exception('Tarefa não encontrada na API.');
    }
    // #elseif 400: tarefa encerrada não pode ser apagada
    if (response.statusCode == 400) {
      throw Exception('Tarefa já concluída não pode ser excluída.');
    }
    // #elseif 500: o mais provável é a tarefa estar vinculada a uma missão
    if (response.statusCode == 500) {
      throw Exception('A API recusou (500). Talvez a tarefa esteja vinculada a uma missão.');
    }
    // #elseif qualquer outro erro
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(
          'Erro ao excluir tarefa (${response.statusCode}): ${utf8.decode(response.bodyBytes)}');
    }
    await TaskIconStorage.remove(taskId);
  }

  // #f completeTask — POST /tasks/complete (corpo {"taskId"})
  // #!! a API marca a tarefa como finished para sempre; uma segunda chamada
  // na mesma tarefa dá 400 ("já concluída"). Por isso o app só usa esta rota
  // para tarefas ÚNICAS (ver concludeTask).
  // ## soma reward no ouro e experience no ATRIBUTO da tarefa
  // ## o ProfileDTO devolvido atualiza o CurrentUser (ouro, atributos)
  // #r mapa do ProfileDTO atualizado
  Future<Map<String, dynamic>> completeTask(String taskId) async {
    final uri = Uri.parse('$baseUrl/tasks/complete');
    final response = await http.post(
      uri,
      headers: _headers(json: true),
      body: jsonEncode({'taskId': taskId}),
    );
    _check401(response);
    if (response.statusCode != 200) {
      throw Exception('Erro ao concluir tarefa (${response.statusCode}): ${response.body}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    CurrentUser.profile = UserProfile.fromApi(data);
    return data;
  }

  // #f completeTaskCycle — PUT /tasks/complete-cycle?taskId={id}
  // ## conclui UM ciclo de tarefa recorrente: a API soma reward no ouro e
  // experience no atributo, grava lastCompletedAt e NÃO encerra a tarefa
  // #!! a API não limita repetições (dá para chamar sem parar); quem trava
  // por 24 h / 7 dias / 30 dias é o APP (GamifyTask.isDone). Citar no TCC.
  // #!! 400 se a tarefa já estiver encerrada (finished); 404 se não existe
  // ## a resposta é a tarefa (TaskOutPutDTO), não o perfil: recarregamos o
  // perfil depois para o cabeçalho (ouro) atualizar
  // #p taskId: id da tarefa
  Future<void> completeTaskCycle(String taskId) async {
    final uri = Uri.parse('$baseUrl/tasks/complete-cycle').replace(queryParameters: {'taskId': taskId});
    final response = await http.put(uri, headers: _headers());
    _check401(response);
    // #if status diferente de 200: mostra código e corpo
    if (response.statusCode != 200) {
      throw Exception(
          'Erro ao concluir tarefa (${response.statusCode}): ${utf8.decode(response.bodyBytes)}');
    }
    await _refreshCurrentProfile();
  }

  // #f concludeTask — escolhe a rota certa de conclusão pela frequência
  // ## Única -> POST /tasks/complete (encerra de vez)
  // ## Diária/Semanal/Mensal -> PUT /tasks/complete-cycle (renova depois)
  // #!! a tela deve checar task.isDone ANTES de chamar (trava do período)
  // #p task: tarefa tocada na tela
  // #r TaskReward: qual atributo subiu (descoberto comparando o perfil antes/depois)
  Future<TaskReward> concludeTask(GamifyTask task) async {
    // #v pontos de cada atributo ANTES de concluir (foto do perfil atual)
    final before = CurrentUser.profile?.attributes ?? const <AttributeProgress>[];
    // #if recorrente: conclui só o ciclo atual
    if (task.isRecurring) {
      await completeTaskCycle(task.id);
    } else {
      // #else única: encerra para sempre
      await completeTask(task.id);
    }
    // ## as duas rotas acima já atualizam o CurrentUser com o perfil novo
    // #v pontos de cada atributo DEPOIS de concluir
    final after = CurrentUser.profile?.attributes ?? const <AttributeProgress>[];
    return TaskReward.compare(before, after, fallback: task.attribute);
  }

  // #f createMission — POST /missions/new
  // #p taskId: id da tarefa vinculada (opcional; a API guarda UMA tarefa só)
  // #!! se o taskId não existir na API, ela responde 400
  Future<void> createMission({
    required String userId,
    required String title,
    required int reward,
    required int experience,
    String? taskId,
  }) async {
    final uri = Uri.parse('$baseUrl/missions/new');
    final response = await http.post(
      uri,
      headers: _headers(json: true),
      body: jsonEncode({
        // ## userId não vai mais: a API usa o usuário do token
        'title': title,
        'reward': reward,
        'experience': experience,
        // ## sem tarefa vinculada, o campo nem é enviado (Optional vazio no Java)
        if (taskId != null) 'taskId': taskId,
      }),
    );
    _check401(response);
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          'Erro ao criar missão (${response.statusCode}): ${utf8.decode(response.bodyBytes)}');
    }
  }

  // #f fetchMissions — GET /profiles/me/my_missions
  Future<List<Mission>> fetchMissions(String userId) async {
    final uri = Uri.parse('$baseUrl/profiles/me/my_missions');
    final response = await http.get(uri, headers: _headers());
    _check401(response);
    // #if a API não devolveu 200: avisa com o código e o corpo
    if (response.statusCode != 200) {
      throw Exception('Erro ao buscar missões (${response.statusCode}): ${response.body}');
    }
    // ## utf8.decode(bodyBytes): sem isso os acentos podem quebrar
    final List<dynamic> data = jsonDecode(utf8.decode(response.bodyBytes));
    return data.map((item) => Mission.fromJson(item as Map<String, dynamic>)).toList();
  }

  // #f completeMission — PUT /missions/complete/{missionId}
  // ## depois de concluir, recarrega o perfil (XP e ouro do cabeçalho)
  Future<void> completeMission(String missionId) async {
    final uri = Uri.parse('$baseUrl/missions/complete/$missionId');
    final response = await http.put(uri, headers: _headers());
    _check401(response);
    if (response.statusCode != 200) {
      throw Exception('Erro ao concluir missão (${response.statusCode}): ${response.body}');
    }
    await _refreshCurrentProfile();
  }

  // ===================== LOJA =====================

  // #f fetchStore — GET /profiles/me/mystore (StoreOutputDTO)
  // #p userId: id do usuário (igual ao id do perfil)
  // #r lista de itens; null se a API respondeu 404 (perfil ou loja inexistente)
  Future<List<StoreItem>?> fetchStore(String userId) async {
    final uri = Uri.parse('$baseUrl/profiles/me/mystore');
    final response = await http.get(uri, headers: _headers());
    _check401(response);
    // #if 404: perfil ou loja não existem
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw Exception('Erro ao buscar loja (${response.statusCode}): ${response.body}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final items = (data['items'] as List<dynamic>?) ?? [];
    return [for (final e in items) StoreItem.fromJson(e as Map<String, dynamic>)];
  }

  // #f addStoreItem — POST /profiles/me/addItem, corpo {name, value}
  // #r void; a API responde 201 (404 se faltar perfil ou loja)
  Future<void> addStoreItem({
    required String userId,
    required String name,
    required int value,
  }) async {
    final uri = Uri.parse('$baseUrl/profiles/me/addItem');
    final response = await http.post(
      uri,
      headers: _headers(json: true),
      body: jsonEncode({'name': name, 'value': value}),
    );
    _check401(response);
    if (response.statusCode != 201 && response.statusCode != 200) {
      throw Exception('Erro ao adicionar item (${response.statusCode}): ${response.body}');
    }
  }

  // #f updateStoreItem — PUT /profiles/me/updateItem/{itemId}
  // #r void; a API responde 200 (403 se o item não é do perfil)
  Future<void> updateStoreItem({
    required String userId,
    required String itemId,
    required String name,
    required int value,
  }) async {
    final uri = Uri.parse('$baseUrl/profiles/me/updateItem/$itemId');
    final response = await http.put(
      uri,
      headers: _headers(json: true),
      body: jsonEncode({'name': name, 'value': value}),
    );
    _check401(response);
    if (response.statusCode != 200) {
      throw Exception('Erro ao editar item (${response.statusCode}): ${response.body}');
    }
  }

  // #f deleteStoreItem — DELETE /profiles/me/deleteItem/{itemId}
  // #r void; a API responde 204 (409 se o item já foi comprado)
  // #!! decisão do projeto: a loja não deve apagar itens (ficam como registro);
  // o método existe, mas as telas não devem chamá-lo
  Future<void> deleteStoreItem({required String userId, required String itemId}) async {
    final uri = Uri.parse('$baseUrl/profiles/me/deleteItem/$itemId');
    final response = await http.delete(uri, headers: _headers());
    _check401(response);
    if (response.statusCode != 204 && response.statusCode != 200) {
      throw Exception('Erro ao apagar item (${response.statusCode}): ${response.body}');
    }
  }

  // #f purchaseStoreItem — PUT /profiles/me/purchaseItem/{itemId}
  // #!! a API devolve só o item (não o perfil): recarregamos o perfil depois
  // para o ouro do cabeçalho atualizar. 409 = ouro insuficiente.
  Future<void> purchaseStoreItem({required String userId, required String itemId}) async {
    final uri = Uri.parse('$baseUrl/profiles/me/purchaseItem/$itemId');
    final response = await http.put(uri, headers: _headers());
    _check401(response);
    if (response.statusCode != 200) {
      throw Exception('Erro ao comprar item (${response.statusCode}): ${response.body}');
    }
    await _refreshCurrentProfile();
  }
}

// #$ TaskReward — o que a conclusão de uma tarefa deu ao atributo
// #!! a API NÃO devolve o atributo da tarefa no GET; por isso o app descobre
// comparando os pontos de cada atributo do perfil ANTES e DEPOIS de concluir
// (o atributo cujo total aumentou é o que a tarefa desenvolveu). Citar no TCC.
class TaskReward {
  // #v atributo que subiu (null se nenhum subiu e não havia atributo salvo)
  final AttributeType? attribute;
  // #v nível do atributo depois de concluir (null se não deu para saber)
  final int? level;
  // #v true quando o atributo passou para o próximo nível
  final bool leveledUp;

  const TaskReward({this.attribute, this.level, this.leveledUp = false});

  // #f compare — descobre o atributo que subiu
  // #p before: atributos do perfil antes de concluir
  // #p after: atributos do perfil depois de concluir
  // #p fallback: atributo salvo no aparelho (usado se a comparação não achar nada)
  // #r TaskReward com o atributo, o nível novo e se subiu de nível
  static TaskReward compare(
    List<AttributeProgress> before,
    List<AttributeProgress> after, {
    AttributeType? fallback,
  }) {
    // #v maior aumento encontrado até agora
    var bestGain = 0;
    // #v atributo com o maior aumento
    AttributeProgress? best;
    // #v atributo correspondente antes de concluir
    AttributeProgress? bestBefore;
    // #wh (for) compara atributo por atributo
    for (final a in after) {
      // #v o mesmo atributo na foto de antes (null se não existia)
      final old = before.where((b) => b.type == a.type).firstOrNull;
      // #v quanto aumentou (se não existia antes, considera de 0)
      final gain = a.total - (old?.total ?? 0);
      // #if aumentou mais que o melhor até agora: vira o escolhido
      if (gain > bestGain) {
        bestGain = gain;
        best = a;
        bestBefore = old;
      }
    }
    // #if achou o atributo que subiu
    if (best != null) {
      return TaskReward(
        attribute: best.type,
        level: best.level,
        // ## subiu de nível se o nível novo é maior que o antigo
        leveledUp: bestBefore != null && best.level > bestBefore.level,
      );
    }
    // #else não achou (ex.: perfil não carregado): usa o atributo salvo
    return TaskReward(attribute: fallback);
  }
}
