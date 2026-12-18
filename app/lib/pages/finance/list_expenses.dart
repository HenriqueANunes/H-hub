import 'package:flutter/material.dart';

import 'package:my_platform/models/expense_model.dart';
import 'package:my_platform/models/expense_summary.dart';
import 'package:my_platform/services/api_client.dart';
import 'package:my_platform/services/expense_service.dart';
import 'package:my_platform/themes/tokens.dart';
import 'package:my_platform/widgets/expense_form.dart';
import 'package:my_platform/widgets/ui.dart';

enum _Filter { all, recurring, period, always, credit }

extension on _Filter {
  String get label => switch (this) {
        _Filter.all => 'Todas',
        _Filter.recurring => 'Recorrentes',
        _Filter.period => 'Por período',
        _Filter.always => 'Sem data',
        _Filter.credit => 'No crédito',
      };

  bool matches(ExpenseModel e) => switch (this) {
        _Filter.all => true,
        _Filter.recurring => e.kind == ExpenseKind.recurring,
        _Filter.period => e.kind == ExpenseKind.period,
        _Filter.always => e.kind == ExpenseKind.always,
        _Filter.credit => e.isCredit,
      };
}

/// Aba "Despesas cadastradas": totais, filtros e a lista (tabela no desktop,
/// cards no celular).
class ExpensesView extends StatefulWidget {
  const ExpensesView({super.key, required this.header});

  /// Título e abas do módulo, desenhados pela [FinancePage].
  final Widget header;

  @override
  State<ExpensesView> createState() => _ExpensesViewState();
}

class _ExpensesViewState extends State<ExpensesView> {
  final _service = ExpenseService();
  late Future<List<ExpenseModel>> _expenses = _service.getAllExpenses();
  _Filter _filter = _Filter.all;

  void _reload() {
    setState(() => _expenses = _service.getAllExpenses());
  }

  Future<void> _openForm([ExpenseModel? expense]) async {
    final result = await showExpenseForm(context, expense: expense);
    if (result == null || !mounted) return;
    _reload();
    showAppSnackBar(context, switch (result) {
      ExpenseFormResult.created => 'Despesa cadastrada',
      ExpenseFormResult.updated => 'Despesa atualizada',
      ExpenseFormResult.deleted => 'Despesa excluída',
    });
  }

  Future<void> _delete(ExpenseModel expense) async {
    if (!await confirmDeleteExpense(context, expense) || !mounted) return;
    try {
      await _service.deleteExpense(expense.id!);
      if (!mounted) return;
      _reload();
      showAppSnackBar(context, 'Despesa excluída');
    } on ApiException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Breakpoints.isMobile(context);

    final page = PageScroll(
      // Espaço pro FAB não cobrir o último card.
      bottomPadding: isMobile ? 96 : null,
      child: FutureBuilder<List<ExpenseModel>>(
        future: _expenses,
        builder: (context, snapshot) {
          final Widget body;
          if (snapshot.hasError) {
            body = SurfaceCard(
              child: MessageState(
                icon: Icons.cloud_off_rounded,
                isError: true,
                title: 'Não deu pra carregar as despesas',
                message: snapshot.error is ApiException
                    ? (snapshot.error as ApiException).message
                    : 'Verifique a conexão e tente de novo.',
                action: OutlinedButton.icon(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Tentar de novo'),
                ),
              ),
            );
          } else if (!snapshot.hasData) {
            body = const _LoadingSkeleton();
          } else {
            body = _content(context, snapshot.data!, isMobile);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              widget.header,
              SizedBox(height: isMobile ? Spacing.md : Spacing.xxl),
              body,
            ],
          );
        },
      ),
    );

    if (!isMobile) return page;

    return Stack(
      children: [
        Positioned.fill(child: page),
        Positioned(
          right: Spacing.md,
          bottom: Spacing.md,
          child: FloatingActionButton(
            onPressed: () => _openForm(),
            tooltip: 'Nova despesa',
            child: const Icon(Icons.add_rounded),
          ),
        ),
      ],
    );
  }

  Widget _content(BuildContext context, List<ExpenseModel> expenses, bool isMobile) {
    if (expenses.isEmpty) {
      return SurfaceCard(
        child: MessageState(
          icon: Icons.receipt_long_rounded,
          title: 'Nenhuma despesa cadastrada',
          message: 'Cadastre a primeira para ver o total do mês aqui.',
          action: FilledButton.icon(
            onPressed: () => _openForm(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Nova despesa'),
          ),
        ),
      );
    }

    final summary = ExpenseSummary(expenses);
    final visible = expenses.where(_filter.matches).toList();

    final filters = Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in _Filter.values) ...[
                  ChoiceChip(
                    label: Text(
                      f == _Filter.all ? '${f.label} · ${expenses.length}' : f.label,
                    ),
                    selected: _filter == f,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                  const SizedBox(width: Spacing.xs),
                ],
              ],
            ),
          ),
        ),
        if (!isMobile) ...[
          const SizedBox(width: Spacing.md),
          FilledButton.icon(
            onPressed: () => _openForm(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Nova despesa'),
          ),
        ],
      ],
    );

    final list = visible.isEmpty
        ? SurfaceCard(
            child: MessageState(
              icon: Icons.filter_alt_off_rounded,
              title: 'Nenhuma despesa nesse filtro',
              action: TextButton(
                onPressed: () => setState(() => _filter = _Filter.all),
                child: const Text('Ver todas'),
              ),
            ),
          )
        : LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 720
                ? _ExpenseTable(
                    expenses: visible,
                    onEdit: _openForm,
                    onDelete: _delete,
                  )
                : Column(
                    children: [
                      for (final e in visible) ...[
                        _ExpenseCard(expense: e, onTap: () => _openForm(e)),
                        const SizedBox(height: Spacing.xs),
                      ],
                    ],
                  ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Totals(summary: summary, compact: isMobile),
        SizedBox(height: isMobile ? Spacing.md : Spacing.xl),
        filters,
        const SizedBox(height: Spacing.md),
        list,
      ],
    );
  }
}

/// Total em destaque + recorrentes + crédito.
class _Totals extends StatelessWidget {
  const _Totals({required this.summary, required this.compact});
  final ExpenseSummary summary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final s = summary;
    final countLabel = s.count == 1 ? '1 despesa vigente' : '${s.count} despesas vigentes';

    final total = SurfaceCard(
      highlighted: true,
      padding: EdgeInsets.all(compact ? Spacing.lg : Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total das despesas', style: context.text.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: Spacing.xxs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatBrl(s.total),
              style: compact ? context.text.headlineSmall : context.text.displaySmall,
            ),
          ),
          const SizedBox(height: Spacing.xxs),
          Text(countLabel, style: context.text.bodySmall?.copyWith(color: context.hhub.textMuted)),
          if (compact) ...[
            const SizedBox(height: Spacing.md),
            const Divider(height: 1),
            const SizedBox(height: Spacing.sm),
            Row(
              children: [
                Expanded(child: _MiniStat(label: 'Recorrentes', value: s.recurring)),
                Expanded(child: _MiniStat(label: 'No crédito', value: s.credit, color: cs.secondary)),
              ],
            ),
          ],
        ],
      ),
    );

    if (compact) return total;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 2, child: total),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: _SideTotal(
              icon: Icons.autorenew_rounded,
              label: 'Recorrentes',
              value: s.recurring,
              detail: '${s.recurringCount} de ${s.count} · todo mês',
              share: s.share(s.recurringCents),
              color: cs.primary,
            ),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: _SideTotal(
              icon: Icons.credit_card_rounded,
              label: 'No crédito',
              value: s.credit,
              detail: '${s.creditCount} de ${s.count} · vão pra fatura',
              share: s.share(s.creditCents),
              color: cs.secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SideTotal extends StatelessWidget {
  const _SideTotal({
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
    required this.share,
    required this.color,
  });

  final IconData icon;
  final String label;
  final double value;
  final String detail;
  final double share;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: Spacing.xs),
              Text(label, style: context.text.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(formatBrl(value), style: context.text.headlineSmall?.copyWith(fontSize: 24)),
          ),
          const Spacer(),
          const SizedBox(height: Spacing.sm),
          ClipRRect(
            borderRadius: Radii.all(Radii.pill),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 6,
              color: color,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: Spacing.xs),
          Text(detail, style: context.text.bodySmall?.copyWith(color: context.hhub.textMuted)),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.color});
  final String label;
  final double value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.text.bodySmall?.copyWith(color: context.hhub.textMuted)),
        Text(
          formatBrl(value),
          style: context.text.titleMedium?.copyWith(
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// Tabela do desktop: Nome · Datas · Crédito · Valor · Ações, com total no pé.
class _ExpenseTable extends StatelessWidget {
  const _ExpenseTable({required this.expenses, required this.onEdit, required this.onDelete});

  final List<ExpenseModel> expenses;
  final ValueChanged<ExpenseModel> onEdit;
  final ValueChanged<ExpenseModel> onDelete;

  static const _flex = [5, 5, 2, 3];
  static const _actionsWidth = 96.0;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final headStyle = context.text.labelSmall?.copyWith(color: context.hhub.textMuted);
    final money = context.text.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    // Só as saídas, como os cards de cima: uma entrada listada não é despesa.
    final total = ExpenseSummary.sumCents(expenses) / 100;

    Widget row(List<Widget> cells, {double height = 60}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
          child: SizedBox(
            height: height,
            child: Row(
              children: [
                for (var i = 0; i < 4; i++) Expanded(flex: _flex[i], child: cells[i]),
                SizedBox(width: _actionsWidth, child: cells[4]),
              ],
            ),
          ),
        );

    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          row(height: 44, [
            Text('NOME', style: headStyle),
            Text('DATAS', style: headStyle),
            Text('CRÉDITO', style: headStyle),
            Text('VALOR', style: headStyle, textAlign: TextAlign.right),
            Text('AÇÕES', style: headStyle, textAlign: TextAlign.right),
          ]),
          for (final e in expenses) ...[
            const Divider(height: 1),
            InkWell(
              onTap: () => onEdit(e),
              child: row([
                Text(
                  e.name,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                ),
                Row(
                  children: [
                    ExpenseKindBadge(kind: e.kind),
                    const SizedBox(width: Spacing.xs),
                    Flexible(
                      child: Text(
                        e.datesLabel,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(color: context.hhub.textMuted),
                      ),
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: e.isCredit
                      ? const CreditTag(label: 'Sim')
                      : Text('—', style: TextStyle(color: context.hhub.textMuted)),
                ),
                Text(formatBrl(e.value), style: money, textAlign: TextAlign.right),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Editar',
                      onPressed: () => onEdit(e),
                      icon: Icon(Icons.edit_outlined, size: 20, color: cs.onSurfaceVariant),
                    ),
                    IconButton(
                      tooltip: 'Excluir',
                      onPressed: () => onDelete(e),
                      icon: Icon(Icons.delete_outline_rounded, size: 20, color: cs.error),
                    ),
                  ],
                ),
              ]),
            ),
          ],
          Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              border: Border(top: BorderSide(color: cs.outlineVariant)),
            ),
            child: row(height: 56, [
              Text('Total', style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(),
              const SizedBox(),
              Text(formatBrl(total), style: money?.copyWith(fontSize: 15), textAlign: TextAlign.right),
              const SizedBox(),
            ]),
          ),
        ],
      ),
    );
  }
}

/// Card da lista no celular: nome e valor; embaixo tipo, datas e crédito.
class _ExpenseCard extends StatelessWidget {
  const _ExpenseCard({required this.expense, required this.onTap});
  final ExpenseModel expense;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = expense;
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  e.name,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleMedium?.copyWith(fontSize: 15),
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Text(
                formatBrl(e.value),
                style: context.text.titleMedium?.copyWith(
                  fontSize: 15,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.xs),
          Wrap(
            spacing: Spacing.xs,
            runSpacing: Spacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ExpenseKindBadge(kind: e.kind),
              Text(e.datesLabel, style: context.text.bodySmall?.copyWith(color: context.hhub.textMuted)),
              if (e.isCredit) const CreditTag(),
            ],
          ),
        ],
      ),
    );
  }
}

/// Esqueleto enquanto a lista carrega (sem animação, de propósito).
class _LoadingSkeleton extends StatelessWidget {
  const _LoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final color = context.colors.surfaceContainerHighest;
    Widget bar(double width, double height) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(color: color, borderRadius: Radii.all(Radii.skeleton)),
        );

    return Semantics(
      label: 'Carregando despesas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [bar(140, 14), const SizedBox(height: Spacing.sm), bar(220, 36)],
            ),
          ),
          const SizedBox(height: Spacing.md),
          SurfaceCard(
            padding: const EdgeInsets.all(Spacing.lg),
            child: Column(
              children: [
                for (var i = 0; i < 5; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      children: [
                        Expanded(flex: 4, child: Align(alignment: Alignment.centerLeft, child: bar(160, 14))),
                        Expanded(flex: 3, child: Align(alignment: Alignment.centerLeft, child: bar(110, 14))),
                        bar(80, 14),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
