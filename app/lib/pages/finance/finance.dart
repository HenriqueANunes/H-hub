import 'package:flutter/material.dart';

import 'package:my_platform/pages/finance/list_expenses.dart';
import 'package:my_platform/pages/finance/monthly_calculation.dart';
import 'package:my_platform/themes/tokens.dart';
import 'package:my_platform/widgets/ui.dart';

/// Módulo de Finanças: duas abas lado a lado, despesas e cálculo mensal.
class FinancePage extends StatelessWidget {
  const FinancePage({super.key, required this.tab, required this.onTabChanged});

  final int tab;
  final ValueChanged<int> onTabChanged;

  static const _tabs = ['Despesas cadastradas', 'Cálculo mensal'];

  @override
  Widget build(BuildContext context) {
    final isMobile = Breakpoints.isMobile(context);

    final tabs = SegmentedTabs(
      labels: isMobile ? const ['Despesas', 'Cálculo mensal'] : _tabs,
      selected: tab,
      onChanged: onTabChanged,
      expand: isMobile,
    );

    // No celular o título já está na barra de cima; aqui ficam só as abas.
    final header = isMobile
        ? tabs
        : Wrap(
            spacing: Spacing.xl,
            runSpacing: Spacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text('Finanças', style: context.text.headlineMedium),
              tabs,
            ],
          );

    return switch (tab) {
      0 => ExpensesView(header: header),
      _ => MonthlyCalculationView(header: header),
    };
  }
}
