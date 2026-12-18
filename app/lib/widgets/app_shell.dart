import 'package:flutter/material.dart';

import 'package:my_platform/models/user_model.dart';
import 'package:my_platform/pages/finance/finance.dart';
import 'package:my_platform/pages/home.dart';
import 'package:my_platform/services/auth_service.dart';
import 'package:my_platform/themes/tokens.dart';
import 'package:my_platform/widgets/ui.dart';

enum HubSection { home, finance }

/// Moldura do app logado. A navegação muda com a largura:
/// desktop → menu lateral fixo; tablet → NavigationRail; celular → barra inferior.
class HubShell extends StatefulWidget {
  const HubShell({super.key});

  @override
  State<HubShell> createState() => _HubShellState();
}

class _HubShellState extends State<HubShell> {
  HubSection _section = HubSection.home;
  int _financeTab = 0;
  late final Future<UserModel> _me = AuthService.instance.me();

  void _go(HubSection section, {int? financeTab}) {
    setState(() {
      _section = section;
      if (financeTab != null) _financeTab = financeTab;
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    return FutureBuilder<UserModel>(
      future: _me,
      builder: (context, snapshot) {
        // Sem o nome (falhou ou ainda não chegou) a tela funciona igual.
        final userName = snapshot.data?.name;
        final content = switch (_section) {
          HubSection.home => HomePage(
              userName: userName,
              onOpenFinance: (tab) => _go(HubSection.finance, financeTab: tab),
            ),
          HubSection.finance => FinancePage(
              tab: _financeTab,
              onTabChanged: (tab) => setState(() => _financeTab = tab),
            ),
        };

        if (width >= Breakpoints.desktop) {
          return Scaffold(
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Sidebar(section: _section, userName: userName, onSelect: _go),
                Expanded(child: content),
              ],
            ),
          );
        }

        if (width >= Breakpoints.tablet) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _section.index,
                  onDestinationSelected: (i) => _go(HubSection.values[i]),
                  labelType: NavigationRailLabelType.all,
                  leading: const Padding(
                    padding: EdgeInsets.only(top: Spacing.xs, bottom: Spacing.md),
                    child: BrandMark(size: 36),
                  ),
                  trailing: Padding(
                    padding: const EdgeInsets.only(top: Spacing.xl),
                    child: IconButton(
                      tooltip: 'Sair',
                      onPressed: AuthService.instance.logout,
                      icon: const Icon(Icons.logout_rounded),
                    ),
                  ),
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.space_dashboard_outlined),
                      selectedIcon: Icon(Icons.space_dashboard_rounded),
                      label: Text('Início'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.account_balance_wallet_outlined),
                      selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                      label: Text('Finanças'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: content),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            titleSpacing: Spacing.lg,
            title: _section == HubSection.home
                ? const Row(
                    children: [
                      BrandMark(size: 28),
                      SizedBox(width: 10),
                      Text('H-hub'),
                    ],
                  )
                : const Text('Finanças'),
            actions: [
              IconButton(
                tooltip: 'Sair',
                onPressed: AuthService.instance.logout,
                icon: const Icon(Icons.logout_rounded),
              ),
              const SizedBox(width: Spacing.xxs),
            ],
          ),
          body: content,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _section.index,
            onDestinationSelected: (i) => _go(HubSection.values[i]),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.space_dashboard_outlined),
                selectedIcon: Icon(Icons.space_dashboard_rounded),
                label: 'Início',
              ),
              NavigationDestination(
                icon: Icon(Icons.account_balance_wallet_outlined),
                selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                label: 'Finanças',
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Menu lateral do desktop: módulos, "Em breve" e a conta no rodapé.
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.section, required this.userName, required this.onSelect});

  final HubSection section;
  final String? userName;
  final void Function(HubSection section, {int? financeTab}) onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final muted = context.hhub.textMuted;

    return Container(
      width: Breakpoints.sidebarWidth,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border(right: BorderSide(color: cs.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(Spacing.md, Spacing.xl, Spacing.md, Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Spacing.xs, 0, Spacing.xs, Spacing.xl),
            child: Row(
              children: [
                const BrandMark(),
                const SizedBox(width: 10),
                Text('H-hub', style: context.text.titleMedium?.copyWith(fontSize: 17)),
              ],
            ),
          ),
          _NavItem(
            icon: Icons.space_dashboard_rounded,
            label: 'Início',
            selected: section == HubSection.home,
            onTap: () => onSelect(HubSection.home),
          ),
          const SizedBox(height: Spacing.xxs),
          _NavItem(
            icon: Icons.account_balance_wallet_rounded,
            label: 'Finanças',
            selected: section == HubSection.finance,
            onTap: () => onSelect(HubSection.finance),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Spacing.sm, Spacing.lg, Spacing.sm, Spacing.xs),
            child: Text(
              'EM BREVE',
              style: context.text.labelSmall?.copyWith(color: muted),
            ),
          ),
          for (final module in soonModules)
            _NavItem(icon: module.icon, label: module.name, selected: false),
          const Spacer(),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(Spacing.xs, Spacing.sm, 0, 0),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: cs.surfaceContainerHigh,
                  child: Text(
                    (userName ?? '?').characters.first.toUpperCase(),
                    style: context.text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    userName ?? '',
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
                IconButton(
                  tooltip: 'Sair',
                  onPressed: AuthService.instance.logout,
                  icon: const Icon(Icons.logout_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.selected, this.onTap});

  final IconData icon;
  final String label;
  final bool selected;

  /// Sem `onTap` o item fica apagado (módulo "Em breve").
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final enabled = onTap != null;
    final color = selected
        ? cs.primary
        : enabled
            ? cs.onSurfaceVariant
            : context.hhub.textMuted;

    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? cs.primaryContainer : Colors.transparent,
        borderRadius: Radii.all(Radii.control),
        child: InkWell(
          borderRadius: Radii.all(Radii.control),
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: Spacing.sm),
                Text(
                  label,
                  style: context.text.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
