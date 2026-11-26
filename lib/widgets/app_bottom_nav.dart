import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

// #v abas do app (mesma lista para a barra de baixo e para a lateral)
const _items = [
  (icon: Icons.home_rounded, label: 'Home'),
  (icon: Icons.track_changes_rounded, label: 'Missões'),
  (icon: Icons.checklist_rounded, label: 'Tarefas'),
  (icon: Icons.storefront_rounded, label: 'Loja'),
  (icon: Icons.person_rounded, label: 'Perfil'),
];

// #$ AppBottomNav — barra de abas embaixo (celular e tablet em pé)
class AppBottomNav extends StatelessWidget {
  // #p currentIndex: aba selecionada
  final int currentIndex;
  // #p onTap: chamado com o índice da aba tocada
  final ValueChanged<int> onTap;

  const AppBottomNav({super.key, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(_items.length, (i) {
            // #v aba selecionada fica verde
            final selected = i == currentIndex;
            final color = selected ? AppColors.primaryGreen : AppColors.textSecondary;
            return GestureDetector(
              onTap: () => onTap(i),
              behavior: HitTestBehavior.opaque,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_items[i].icon, color: color, size: 24),
                  const SizedBox(height: 3),
                  Text(_items[i].label, style: TextStyle(color: color, fontSize: 11)),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}

// #$ AppNavRail — as mesmas abas numa barra lateral (tablet deitado / tela larga)
class AppNavRail extends StatelessWidget {
  // #p currentIndex: aba selecionada
  final int currentIndex;
  // #p onTap: chamado com o índice da aba tocada
  final ValueChanged<int> onTap;

  const AppNavRail({super.key, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return NavigationRail(
      selectedIndex: currentIndex,
      onDestinationSelected: onTap,
      backgroundColor: AppColors.background,
      // ## mostra o nome de todas as abas, não só da selecionada
      labelType: NavigationRailLabelType.all,
      // ## "pílula" atrás do ícone selecionado, num verde bem suave
      indicatorColor: AppColors.primaryGreen.withValues(alpha: 0.15),
      selectedIconTheme: const IconThemeData(color: AppColors.primaryGreen, size: 26),
      unselectedIconTheme: const IconThemeData(color: AppColors.textSecondary, size: 24),
      selectedLabelTextStyle: const TextStyle(
          color: AppColors.primaryGreen, fontSize: 12, fontWeight: FontWeight.w600),
      unselectedLabelTextStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
      // ## espaço em cima, para os ícones não colarem no topo
      leading: const SizedBox(height: 8),
      destinations: [
        for (final item in _items)
          NavigationRailDestination(icon: Icon(item.icon), label: Text(item.label)),
      ],
    );
  }
}
