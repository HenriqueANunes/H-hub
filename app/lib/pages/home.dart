import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:my_platform/models/expense_model.dart';
import 'package:my_platform/models/expense_summary.dart';
import 'package:my_platform/services/expense_service.dart';
import 'package:my_platform/themes/tokens.dart';
import 'package:my_platform/widgets/ui.dart';

/// Início do hub: saudação, o módulo de Finanças em destaque e os que vêm aí.
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.userName, required this.onOpenFinance});

  final String? userName;

  /// Abre Finanças na aba pedida (0 = despesas, 1 = cálculo mensal).
  final ValueChanged<int> onOpenFinance;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<List<ExpenseModel>> _expenses = ExpenseService().getAllExpenses();

  String get _greeting {
    final hour = DateTime.now().hour;
    final hello = hour < 12
        ? 'Bom dia'
        : hour < 18
            ? 'Boa tarde'
            : 'Boa noite';
    final name = widget.userName?.split(' ').first;
    return name == null || name.isEmpty ? hello : '$hello, $name';
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Breakpoints.isMobile(context);
    final today = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(DateTime.now());

    return PageScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            today[0].toUpperCase() + today.substring(1),
            style: context.text.bodyMedium?.copyWith(color: context.hhub.textMuted),
          ),
          const SizedBox(height: Spacing.xxs),
          Text(_greeting, style: context.text.headlineMedium),
          SizedBox(height: isMobile ? Spacing.lg : Spacing.xxl),
          _FinanceCard(
            expenses: _expenses,
            onOpen: widget.onOpenFinance,
            onRetry: () => setState(() => _expenses = ExpenseService().getAllExpenses()),
          ),
          SizedBox(height: isMobile ? Spacing.xl : Spacing.xxl),
          Text('EM BREVE', style: context.text.labelSmall?.copyWith(color: context.hhub.textMuted)),
          const SizedBox(height: Spacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 3
                  : constraints.maxWidth >= 520
                      ? 2
                      : 1;
              final width = (constraints.maxWidth - Spacing.md * (columns - 1)) / columns;
              return Wrap(
                spacing: Spacing.md,
                runSpacing: isMobile ? Spacing.sm : Spacing.md,
                children: [
                  for (final module in soonModules)
                    SizedBox(width: width, child: _SoonCard(module: module, compact: isMobile)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Card do módulo de Finanças, com o resumo das despesas vigentes.
class _FinanceCard extends StatelessWidget {
  const _FinanceCard({required this.expenses, required this.onOpen, required this.onRetry});

  final Future<List<ExpenseModel>> expenses;
  final ValueChanged<int> onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isMobile = Breakpoints.isMobile(context);
    final cs = context.colors;

    final header = Row(
      children: [
        const IconTile(icon: Icons.account_balance_wallet_rounded, size: 44),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Finanças', style: context.text.titleLarge),
              Text(
                'Despesas e cálculo mensal',
                style: context.text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
        if (!isMobile)
          Icon(Icons.arrow_forward_rounded, color: cs.onSurfaceVariant),
      ],
    );

    final summary = FutureBuilder<List<ExpenseModel>>(
      future: expenses,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Row(
            children: [
              Icon(Icons.cloud_off_rounded, size: 20, color: cs.error),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Text(
                  'Não deu pra carregar as despesas.',
                  style: context.text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              TextButton(onPressed: onRetry, child: const Text('Tentar de novo')),
            ],
          );
        }
        if (!snapshot.hasData) {
          return const SizedBox(height: 72, child: Center(child: LinearProgressIndicator()));
        }
        final s = ExpenseSummary(snapshot.data!);
        final total = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Total das despesas',
              style: context.text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: Spacing.xxs),
            Text(formatBrl(s.total), style: context.text.headlineSmall),
          ],
        );
        final stats = Wrap(
          spacing: Spacing.xl,
          runSpacing: Spacing.xs,
          children: [
            _Stat(label: 'Despesas', value: '${s.count}'),
            _Stat(label: 'Recorrentes', value: formatBrl(s.recurring)),
            _Stat(label: 'No crédito', value: formatBrl(s.credit), color: cs.secondary),
          ],
        );
        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [total, const SizedBox(height: Spacing.md), stats],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: total),
            stats,
          ],
        );
      },
    );

    final actions = Wrap(
      spacing: Spacing.sm,
      runSpacing: Spacing.sm,
      children: [
        FilledButton.icon(
          onPressed: () => onOpen(0),
          icon: const Icon(Icons.receipt_long_rounded, size: 18),
          label: const Text('Ver despesas'),
        ),
        OutlinedButton.icon(
          onPressed: () => onOpen(1),
          icon: const Icon(Icons.calculate_rounded, size: 18),
          label: const Text('Cálculo mensal'),
        ),
      ],
    );

    return SurfaceCard(
      highlighted: true,
      onTap: () => onOpen(0),
      padding: EdgeInsets.all(isMobile ? Spacing.lg : Spacing.xxl - 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: Spacing.xl),
          summary,
          const SizedBox(height: Spacing.xl),
          actions,
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.text.bodySmall?.copyWith(color: context.hhub.textMuted)),
        const SizedBox(height: 2),
        Text(
          value,
          style: context.text.titleMedium?.copyWith(
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _SoonCard extends StatelessWidget {
  const _SoonCard({required this.module, required this.compact});
  final SoonModule module;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final muted = context.hhub.textMuted;
    return SurfaceCard(
      padding: EdgeInsets.all(compact ? Spacing.md : Spacing.lg),
      child: Row(
        children: [
          IconTile(
            icon: module.icon,
            size: 40,
            background: context.colors.surfaceContainerHighest,
            foreground: muted,
          ),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  module.name,
                  style: context.text.titleMedium?.copyWith(color: context.colors.onSurfaceVariant),
                ),
                Text(module.description, style: context.text.bodySmall?.copyWith(color: muted)),
              ],
            ),
          ),
          Pill(
            label: 'Em breve',
            foreground: context.hhub.onNeutralBadge,
            background: context.hhub.neutralBadge,
          ),
        ],
      ),
    );
  }
}
