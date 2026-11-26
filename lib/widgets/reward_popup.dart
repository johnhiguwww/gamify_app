import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/attribute.dart';
import '../theme/app_colors.dart';
import 'attribute_row.dart';

// #f showRewardPopup — mostra o pop-up animado de recompensa (XP e Gold)
// ## usado ao concluir tarefa ou missão: recompensa imediata e visível
// (reforço positivo, importante para quem tem TDAH)
// #p context: contexto da tela que concluiu
// #p title: texto principal (ex.: "Tarefa concluída!")
// #p xp: XP ganho
// #p gold: Gold ganho
// #p attribute: atributo que ganhou XP (opcional; aparece como etiqueta)
// #p subtitle: texto extra embaixo (opcional; ex.: "Volta em 24 h")
// #p attributeLevel: nível do atributo depois de ganhar o XP (opcional)
// #p leveledUp: true quando o atributo subiu de nível (mostra destaque)
// #r Future que termina quando o pop-up fecha
Future<void> showRewardPopup(
  BuildContext context, {
  required String title,
  required int xp,
  required int gold,
  AttributeType? attribute,
  String? subtitle,
  int? attributeLevel,
  bool leveledUp = false,
}) {
  // ## vibração curta no celular/tablet (no navegador não faz nada)
  HapticFeedback.mediumImpact();
  return showGeneralDialog<void>(
    context: context,
    // ## tocar fora do cartão fecha o pop-up
    barrierDismissible: true,
    barrierLabel: 'Fechar',
    // #v fundo escurecido atrás do cartão
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 450),
    pageBuilder: (_, __, ___) => _RewardPopup(
      title: title,
      xp: xp,
      gold: gold,
      attribute: attribute,
      subtitle: subtitle,
      attributeLevel: attributeLevel,
      leveledUp: leveledUp,
    ),
    // ## entrada: o cartão "pula" (cresce com efeito elástico) e aparece
    transitionBuilder: (_, anim, __, child) {
      // #v curva elástica só na entrada; na saída, fade simples
      final scale = CurvedAnimation(parent: anim, curve: Curves.elasticOut, reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: Tween(begin: 0.6, end: 1.0).animate(scale), child: child),
      );
    },
  );
}

// #$ _RewardPopup — o cartão de recompensa com partículas e contadores
class _RewardPopup extends StatefulWidget {
  // #p title: texto principal
  final String title;
  // #p xp: XP ganho
  final int xp;
  // #p gold: Gold ganho
  final int gold;
  // #p attribute: atributo que recebeu o XP (pode ser null)
  final AttributeType? attribute;
  // #p subtitle: texto extra (pode ser null)
  final String? subtitle;
  // #p attributeLevel: nível do atributo depois do XP (pode ser null)
  final int? attributeLevel;
  // #p leveledUp: true quando o atributo subiu de nível
  final bool leveledUp;

  const _RewardPopup({
    required this.title,
    required this.xp,
    required this.gold,
    this.attribute,
    this.subtitle,
    this.attributeLevel,
    this.leveledUp = false,
  });

  @override
  State<_RewardPopup> createState() => _RewardPopupState();
}

class _RewardPopupState extends State<_RewardPopup> with SingleTickerProviderStateMixin {
  // #v animação das partículas (explosão de brilhos atrás do troféu)
  late final AnimationController _burst =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();

  // #v timer que fecha o pop-up sozinho
  Timer? _autoClose;

  // #v as partículas são sorteadas uma vez só (posição, cor e tamanho fixos)
  final List<_Particle> _particles = _Particle.burst(28);

  @override
  void initState() {
    super.initState();
    // ## fecha sozinho depois de 2,8 s (o usuário também pode tocar para fechar)
    _autoClose = Timer(const Duration(milliseconds: 2800), _close);
  }

  // #f _close — fecha o pop-up, se ainda estiver aberto
  void _close() {
    // #if a tela ainda existe e o pop-up é a rota do topo: fecha
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    // #! sempre cancelar o timer e a animação, senão vazam
    _autoClose?.cancel();
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // #v cor do atributo (ou verde da marca, se não tiver atributo)
    final attrColor = widget.attribute != null ? attributeColor(widget.attribute!) : AppColors.primaryGreen;

    return Center(
      child: GestureDetector(
        // ## tocar no cartão também fecha
        onTap: _close,
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 300,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.6), width: 1.5),
              // ## brilho dourado em volta do cartão
              boxShadow: [
                BoxShadow(color: AppColors.gold.withValues(alpha: 0.25), blurRadius: 32, spreadRadius: 2),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ## troféu com a explosão de partículas atrás
                SizedBox(
                  width: 140,
                  height: 110,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // #v partículas (desenhadas pelo _BurstPainter)
                      AnimatedBuilder(
                        animation: _burst,
                        builder: (_, __) => CustomPaint(
                          size: const Size(140, 110),
                          painter: _BurstPainter(progress: _burst.value, particles: _particles),
                        ),
                      ),
                      // #v troféu que "bate" (cresce e volta) ao aparecer
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.elasticOut,
                        builder: (_, v, child) => Transform.scale(scale: v, child: child),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.gold.withValues(alpha: 0.15),
                          ),
                          child: const Icon(Icons.emoji_events_rounded, color: AppColors.gold, size: 48),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                // #v título (ex.: "Tarefa concluída!")
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.textPrimary, fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                // ## os dois contadores lado a lado: XP e Gold
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _Counter(
                      value: widget.xp,
                      suffix: ' XP',
                      icon: Icons.bolt_rounded,
                      color: AppColors.primaryGreen,
                      delay: 150,
                    ),
                    const SizedBox(width: 12),
                    _Counter(
                      value: widget.gold,
                      suffix: '',
                      icon: Icons.monetization_on_rounded,
                      color: AppColors.gold,
                      delay: 350,
                    ),
                  ],
                ),
                // #if tem atributo: mostra qual atributo foi desenvolvido
                if (widget.attribute != null) ...[
                  const SizedBox(height: 16),
                  // ## frase curta explicando o que subiu
                  const Text('Atributo desenvolvido',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  const SizedBox(height: 6),
                  // ## etiqueta do atributo: entra com um pequeno "pulo" depois dos números
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 900),
                    curve: const Interval(0.4, 1.0, curve: Curves.elasticOut),
                    builder: (_, v, child) => Transform.scale(scale: v, child: child),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: attrColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: attrColor.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(widget.attribute!.icon, color: attrColor, size: 18),
                          const SizedBox(width: 6),
                          Text(widget.attribute!.label,
                              style: TextStyle(color: attrColor, fontSize: 14, fontWeight: FontWeight.w700)),
                          // #if sabe o nível: mostra "· Nv 3" ao lado do nome
                          if (widget.attributeLevel != null) ...[
                            const SizedBox(width: 6),
                            Text('· Nv ${widget.attributeLevel}',
                                style: TextStyle(
                                    color: attrColor.withValues(alpha: 0.85), fontSize: 13)),
                          ],
                          // ## seta para cima: indica que o atributo subiu
                          const SizedBox(width: 4),
                          Icon(Icons.arrow_upward_rounded, color: attrColor, size: 16),
                        ],
                      ),
                    ),
                  ),
                  // #if o atributo passou de nível: destaque extra
                  if (widget.leveledUp && widget.attributeLevel != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      '${widget.attribute!.label} subiu para o nível ${widget.attributeLevel}!',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: AppColors.gold, fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
                // #if tem texto extra: mostra embaixo, mais discreto
                if (widget.subtitle != null) ...[
                  const SizedBox(height: 12),
                  Text(widget.subtitle!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                ],
                const SizedBox(height: 10),
                // ## dica discreta de como fechar
                const Text('toque para continuar',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// #$ _Counter — número que sobe de 0 até o valor ganho ("+0" -> "+50 XP")
class _Counter extends StatelessWidget {
  // #p value: valor final
  final int value;
  // #p suffix: texto depois do número (ex.: " XP")
  final String suffix;
  // #p icon: ícone à esquerda
  final IconData icon;
  // #p color: cor do ícone, do texto e do fundo
  final Color color;
  // #p delay: espera (ms) antes de começar a contar, para não subirem juntos
  final int delay;

  const _Counter({
    required this.value,
    required this.suffix,
    required this.icon,
    required this.color,
    required this.delay,
  });

  @override
  Widget build(BuildContext context) {
    // #v duração total = espera + contagem; a contagem só anda depois da espera
    final total = delay + 900;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, t, __) {
        // #v progresso só da parte da contagem (0 durante a espera)
        final p = ((t * total - delay) / 900).clamp(0.0, 1.0);
        // #v suaviza o final da contagem (desacelera perto do valor)
        final eased = Curves.easeOutCubic.transform(p);
        // #v número mostrado agora
        final shown = (value * eased).round();
        return Opacity(
          // ## aparece aos poucos junto com a contagem
          opacity: (p * 3).clamp(0.0, 1.0),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 6),
                Text(
                  '+$shown$suffix',
                  style: TextStyle(
                    color: color,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    // ## números de largura fixa: o texto não "treme" ao contar
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// #$ _Particle — um brilho da explosão (direção, distância, cor e tamanho)
class _Particle {
  // #v ângulo em radianos (para onde o brilho voa)
  final double angle;
  // #v distância máxima do centro
  final double distance;
  // #v raio do brilho
  final double size;
  // #v cor do brilho
  final Color color;

  const _Particle(this.angle, this.distance, this.size, this.color);

  // #f burst — sorteia [n] partículas espalhadas em círculo
  // #p n: quantidade de partículas
  // #r lista de partículas
  static List<_Particle> burst(int n) {
    // #v gerador de números aleatórios
    final rnd = math.Random();
    // #v cores possíveis (ouro, verde da marca, branco)
    const colors = [AppColors.gold, AppColors.primaryGreen, Colors.white, AppColors.gold];
    return List.generate(n, (i) {
      // ## ângulo distribuído em volta do círculo, com uma variação aleatória
      final angle = (i / n) * 2 * math.pi + rnd.nextDouble() * 0.4;
      return _Particle(
        angle,
        40 + rnd.nextDouble() * 30,
        1.5 + rnd.nextDouble() * 2.5,
        colors[i % colors.length],
      );
    });
  }
}

// #$ _BurstPainter — desenha as partículas saindo do centro e sumindo
class _BurstPainter extends CustomPainter {
  // #p progress: 0 (início) a 1 (fim) da animação
  final double progress;
  // #p particles: partículas sorteadas
  final List<_Particle> particles;

  _BurstPainter({required this.progress, required this.particles});

  @override
  void paint(Canvas canvas, Size size) {
    // #v centro da área de desenho
    final c = Offset(size.width / 2, size.height / 2);
    // #v movimento rápido no começo e lento no fim
    final move = Curves.easeOutCubic.transform(progress);
    // #v as partículas somem na segunda metade da animação
    final fade = (1 - progress).clamp(0.0, 1.0);
    // #wh (for) desenha cada partícula
    for (final p in particles) {
      // #v posição atual da partícula
      final pos = c + Offset(math.cos(p.angle), math.sin(p.angle)) * (p.distance * move);
      final paint = Paint()..color = p.color.withValues(alpha: fade);
      canvas.drawCircle(pos, p.size * (1 - progress * 0.5), paint);
    }
  }

  // #r true: redesenha sempre que o progresso muda
  @override
  bool shouldRepaint(_BurstPainter old) => old.progress != progress;
}
