import 'package:flutter/material.dart';
import '../data/mock_data.dart';
import '../models/mission.dart';
import '../models/task.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/current_user.dart';
import '../services/gamify_api_service.dart';
import '../theme/responsive.dart';
import '../theme/app_colors.dart';
import '../widgets/attribute_row.dart';
import '../widgets/gamify_progress_bar.dart';
import '../widgets/mission_card.dart';
import '../widgets/rank_badge.dart';
import '../widgets/reward_popup.dart';
import '../widgets/section_card.dart';
import '../widgets/task_tile.dart';
import '../widgets/user_avatar.dart';
import 'new_mission_screen.dart';
import 'new_task_screen.dart';

// #$ DashboardScreen — tela inicial
class DashboardScreen extends StatefulWidget {
  final VoidCallback? onSeeAllMissions;
  final VoidCallback? onSeeAllTasks;

  const DashboardScreen({super.key, this.onSeeAllMissions, this.onSeeAllTasks});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // #v missões ativas vindas da API (máx. 3)
  List<Mission> _missions = [];
  bool _loadingMissions = true;
  String? _missionsError;

  // #v tarefas pendentes vindas da API (máx. 4)
  List<GamifyTask> _tasks = [];
  bool _loadingTasks = true;
  String? _tasksError;
  // #v id da tarefa sendo concluída (trava cliques repetidos)
  String? _completingTaskId;

  @override
  void initState() {
    super.initState();
    _loadMissions();
    _loadTasks();
  }

  // #f _loadMissions — GET /profiles/{userUuid}/my_missions, só as não concluídas
  Future<void> _loadMissions() async {
    setState(() {
      _loadingMissions = true;
      _missionsError = null;
    });
    try {
      final userId = AuthService.instance.currentUser?.id;
      if (userId == null) throw Exception('Sessão expirada, faça login novamente.');
      final all = await GamifyApiService.instance.fetchMissions(userId);
      // ## "ativa" = finished false na API
      final active = all.where((m) => m.status == MissionStatus.ativa).take(3).toList();
      if (mounted) setState(() => _missions = active);
    } catch (e) {
      if (mounted) setState(() => _missionsError = 'Erro ao carregar missões');
    } finally {
      if (mounted) setState(() => _loadingMissions = false);
    }
  }

  // #f _loadTasks — GET /profiles/{uuid}/my_tasks, só as pendentes
  Future<void> _loadTasks() async {
    setState(() {
      _loadingTasks = true;
      _tasksError = null;
    });
    try {
      final userId = AuthService.instance.currentUser?.id;
      if (userId == null) throw Exception('Sessão expirada, faça login novamente.');
      final all = await GamifyApiService.instance.fetchTasks(userId);
      // ## pendente = não encerrada (finished) e fora do período de espera
      // (recorrente concluída volta sozinha depois de 24 h / 7 dias / 30 dias)
      final pending = all.where((t) => !t.isDone).take(4).toList();
      if (mounted) setState(() => _tasks = pending);
    } catch (e) {
      if (mounted) setState(() => _tasksError = 'Erro ao carregar tarefas');
    } finally {
      if (mounted) setState(() => _loadingTasks = false);
    }
  }

  // #f _completeTask — conclui pela rota certa da frequência e recarrega a lista
  // ## Única: POST /tasks/complete (encerra). Recorrente: PUT /tasks/complete-cycle
  // (some do dashboard e volta sozinha quando o período acabar — regra do app)
  // ## o cabeçalho (ouro) atualiza pelo CurrentUser
  Future<void> _completeTask(GamifyTask task) async {
    // #if já tem uma conclusão em andamento, ou a tarefa já está concluída
    // (o dashboard só lista pendentes, mas a lista pode estar desatualizada)
    if (_completingTaskId != null || task.isDone) return;
    setState(() => _completingTaskId = task.id);
    try {
      // #v o que a conclusão deu (atributo que subiu e nível)
      final reward = await GamifyApiService.instance.concludeTask(task);
      await _loadTasks();
      if (!mounted) return;
      // #v aviso extra para recorrente: quando ela volta
      final back = task.isRecurring ? ' Volta em ${_cycleText(task.frequency)}.' : '';
      // ## pop-up animado de recompensa (XP, Gold e atributo)
      await showRewardPopup(
        context,
        title: 'Tarefa concluída!',
        xp: task.xpReward,
        gold: task.goldReward,
        attribute: reward.attribute,
        attributeLevel: reward.level,
        leveledUp: reward.leveledUp,
        // #v recorrente: avisa quando volta; única: sem texto extra
        subtitle: back.isEmpty ? null : back.trim(),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível concluir a tarefa: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _completingTaskId = null);
    }
  }

  // #f _cycleText — texto do período de renovação de cada frequência
  // #p f: frequência da tarefa
  // #r ex.: "24 h", "7 dias", "30 dias"
  String _cycleText(TaskFrequency f) => switch (f) {
        TaskFrequency.daily => '24 h',
        TaskFrequency.weekly => '7 dias',
        TaskFrequency.monthly => '30 dias',
        TaskFrequency.once => '',
      };

  // #f _editTask — abre a tarefa no formulário de edição e recarrega ao voltar
  // #p task: tarefa tocada no dashboard (sempre pendente aqui)
  Future<void> _editTask(GamifyTask task) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => NewTaskScreen(task: task)));
    if (mounted) _loadTasks();
  }

  // #f _openNewMission — abre a Nova Missão e recarrega a lista ao voltar
  Future<void> _openNewMission() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const NewMissionScreen()));
    if (mounted) _loadMissions();
  }

  // #f _openNewTask — abre a Nova Tarefa e recarrega a lista ao voltar
  Future<void> _openNewTask() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const NewTaskScreen()));
    if (mounted) _loadTasks();
  }

  // #f _missionsBody — carregando, erro, vazio ou a lista
  Widget _missionsBody() {
    // #if carregando
    if (_loadingMissions) return const _Loading();
    // #if erro
    if (_missionsError != null) return _EmptyHint(text: _missionsError!);
    // #if vazio
    if (_missions.isEmpty) return const _EmptyHint(text: 'Nenhuma missão');
    return Column(children: [for (final m in _missions) MissionCard(mission: m)]);
  }

  // #f _tasksBody — carregando, erro, vazio ou a lista
  Widget _tasksBody() {
    // #if carregando
    if (_loadingTasks) return const _Loading();
    // #if erro
    if (_tasksError != null) return _EmptyHint(text: _tasksError!);
    // #if vazio
    if (_tasks.isEmpty) return const _EmptyHint(text: 'Nenhuma tarefa');
    return Column(
      children: [
        // ## toque no corpo = editar; toque no círculo = concluir
        for (final t in _tasks)
          TaskTile(task: t, onToggle: (_) => _completeTask(t), onTap: () => _editTask(t)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // ## redesenha sozinho quando o CurrentUser.profile muda (XP, ouro, nível)
    return ValueListenableBuilder<UserProfile?>(
      valueListenable: CurrentUser.notifier,
      builder: (context, profile, _) {
        final user = profile ?? MockData.user;

        // #v cartão de Missões Ativas
        final missionsCard = SectionCard(
          icon: Icons.track_changes_rounded,
          iconColor: AppColors.danger,
          title: 'Missões Ativas',
          onSeeAll: widget.onSeeAllMissions,
          child: Column(
            children: [
              _missionsBody(),
              const SizedBox(height: 4),
              _AddLink(label: '+ Nova Missão', onTap: _openNewMission),
            ],
          ),
        );

        // #v cartão de Tarefas do Dia
        final tasksCard = SectionCard(
          icon: Icons.checklist_rounded,
          iconColor: AppColors.primaryGreen,
          title: 'Tarefas do Dia',
          onSeeAll: widget.onSeeAllTasks,
          child: Column(
            children: [
              _tasksBody(),
              const SizedBox(height: 4),
              _AddLink(label: '+ Nova Tarefa', onTap: _openNewTask),
            ],
          ),
        );

        // #v cartão de Atributos
        final attributesCard = SectionCard(
          icon: Icons.bar_chart_rounded,
          iconColor: AppColors.naturalista,
          title: 'Atributos',
          onSeeAll: () {},
          child: Column(
            children: [
              // ## atributos reais do perfil (campo `atributes` da API)
              for (final a in user.attributes)
                AttributeRow(progress: a, color: attributeColor(a.type)),
            ],
          ),
        );

        // #v tela larga ou tablet deitado: 3 colunas lado a lado
        final threeColumns = Responsive.dashboardThreeColumns(context);
        // #v tablet: um pouco mais de respiro nas laterais
        final side = Responsive.isTablet(context) ? 24.0 : 16.0;

        return SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(side, 12, side, 24),
            children: [
              _Header(user: user),
              const SizedBox(height: 16),
              _XpCard(user: user),
              const SizedBox(height: 14),
              // #if tela larga: Missões | Tarefas | Atributos na mesma linha
              if (threeColumns)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: missionsCard),
                    const SizedBox(width: 12),
                    Expanded(child: tasksCard),
                    const SizedBox(width: 12),
                    Expanded(child: attributesCard),
                  ],
                )
              // #else celular / tablet em pé: Missões | Tarefas, e Atributos embaixo
              else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: missionsCard),
                    const SizedBox(width: 12),
                    Expanded(child: tasksCard),
                  ],
                ),
                const SizedBox(height: 14),
                attributesCard,
              ],
            ],
          ),
        );
      },
    );
  }
}

// #$ _Loading — indicador pequeno para os cartões
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryGreen),
        ),
      ),
    );
  }
}

// #$ _EmptyHint — texto discreto para estados vazios
class _EmptyHint extends StatelessWidget {
  final String text;
  const _EmptyHint({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(text, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ),
    );
  }
}

// #$ _Header — foto, nome, rank, nível e ouro
class _Header extends StatelessWidget {
  final UserProfile user;
  const _Header({required this.user});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // ## foto do perfil (ou a inicial do nome quando não há foto)
        UserAvatar(name: user.name, avatarUrl: user.avatarUrl, radius: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(user.name,
                  style: const TextStyle(
                      color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              // ## selo da patente: cor e ícone da patente + próxima patente
              RankBadge(rank: user.rank, level: user.globalLevel, xpToNext: user.xpToNextLevel),
            ],
          ),
        ),
        _LevelBadge(level: user.globalLevel),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(children: [
              const Icon(Icons.monetization_on, color: AppColors.gold, size: 16),
              const SizedBox(width: 4),
              Text('${user.gold}',
                  style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
            ]),
            const Text('Gold', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
          ],
        ),
      ],
    );
  }
}

class _LevelBadge extends StatelessWidget {
  final int level;
  const _LevelBadge({required this.level});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surfaceAlt,
        border: Border.all(color: AppColors.primaryGreen, width: 2),
      ),
      child: Text('$level',
          style: const TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.w800)),
    );
  }
}

class _XpCard extends StatelessWidget {
  final UserProfile user;
  const _XpCard({required this.user});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${user.currentXp} / ${user.maxXp} XP',
                          style: const TextStyle(
                              color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                      Text('Faltam ${user.xpToNextLevel} XP',
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GamifyProgressBar(ratio: user.ratio, height: 10),
                ],
              ),
            ),
            const SizedBox(width: 12),
            const Icon(Icons.emoji_events, color: AppColors.gold, size: 30),
          ],
        ),
      ),
    );
  }
}

class _AddLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _AddLink({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(label,
            style: const TextStyle(
                color: AppColors.primaryGreen, fontWeight: FontWeight.w600, fontSize: 12.5)),
      ),
    );
  }
}