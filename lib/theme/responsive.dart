import 'dart:math' as math;
import 'package:flutter/material.dart';

// #$ Responsive — tamanhos de tela do app (celular, tablet, tela larga)
// ## celular   : largura < 600   -> layout de sempre (uma coluna, abas embaixo)
// ## tablet    : largura >= 600  -> app ocupa a tela; listas centralizadas
// ## tela larga: largura >= 840  -> abas viram barra lateral (NavigationRail)
// ## dashboard : largura >= 1000 -> Missões, Tarefas e Atributos lado a lado
// #!! as larguras são do app (o main.dart limita o app a 1200 px e ajusta o
// MediaQuery), então MediaQuery.sizeOf(context).width já é a largura real
class Responsive {
  Responsive._();

  // #v a partir desta largura é tablet
  static const double tablet = 600;
  // #v a partir desta largura as abas vão para a lateral
  static const double wide = 840;
  // #v a partir desta largura o dashboard usa 3 colunas
  static const double dashboardColumns = 1000;
  // #v largura máxima do app inteiro (telas de computador muito largas)
  static const double maxApp = 1200;
  // #v largura máxima das listas e formulários (leitura confortável)
  static const double content = 760;

  // #f width — largura disponível para o app
  // #r largura em pixels lógicos
  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;

  // #f isTablet — true em tablet ou tela maior
  static bool isTablet(BuildContext context) => width(context) >= tablet;

  // #f isWide — true quando as abas devem ir para a lateral
  static bool isWide(BuildContext context) => width(context) >= wide;

  // #f isLandscape — true quando o aparelho está deitado (mais largo que alto)
  static bool isLandscape(BuildContext context) =>
      MediaQuery.orientationOf(context) == Orientation.landscape;

  // #f dashboardThreeColumns — true quando o dashboard deve usar 3 colunas
  // ## tela bem larga (>= 1000) OU tablet deitado com largura de tablet (>= 840)
  // #r true: Missões | Tarefas | Atributos lado a lado
  static bool dashboardThreeColumns(BuildContext context) =>
      width(context) >= dashboardColumns || (isLandscape(context) && width(context) >= wide);

  // #f formPadding — espaçamento das telas de formulário (Nova Tarefa etc.)
  // ## no celular: 16 px nas laterais; em telas largas: aumenta as laterais
  //    para o conteúdo nunca passar de [maxWidth] (fica centralizado)
  // #p context: contexto da tela
  // #p maxWidth: largura máxima do conteúdo
  // #r EdgeInsets pronto para o padding do ListView
  static EdgeInsets formPadding(BuildContext context,
      {double maxWidth = content, double top = 8, double bottom = 24}) {
    // #v espaço de cada lateral: no mínimo 16, ou o que sobra dividido por 2
    final side = math.max(16.0, (width(context) - maxWidth) / 2);
    return EdgeInsets.fromLTRB(side, top, side, bottom);
  }
}

// #$ ResponsiveCenter — centraliza o conteúdo e limita a largura dele
// ## usado nas abas de lista (Missões, Tarefas, Loja, Perfil) em tablets
class ResponsiveCenter extends StatelessWidget {
  // #p maxWidth: largura máxima do conteúdo
  final double maxWidth;
  // #p child: a tela a ser centralizada
  final Widget child;

  const ResponsiveCenter({super.key, this.maxWidth = Responsive.content, required this.child});

  @override
  Widget build(BuildContext context) {
    // ## LayoutBuilder: descobre o espaço disponível para a tela
    return LayoutBuilder(
      builder: (context, constraints) {
        // #v largura final: a disponível, mas no máximo [maxWidth]
        final width = math.min(constraints.maxWidth, maxWidth);
        // ## a tela recebe largura e altura fixas (igual a antes no celular),
        // só que centralizada quando sobra espaço nas laterais
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: width, height: constraints.maxHeight, child: child),
        );
      },
    );
  }
}
