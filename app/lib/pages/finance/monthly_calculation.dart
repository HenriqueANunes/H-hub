import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:my_platform/models/expense_model.dart';
import 'package:my_platform/services/api_client.dart';
import 'package:my_platform/services/currency_formatter.dart';
import 'package:my_platform/services/expense_service.dart';
import 'package:my_platform/themes/tokens.dart';
import 'package:my_platform/widgets/ui.dart';

/// Resultado do cálculo, todo em centavos.
class MonthlyResult {
  MonthlyResult({
    required this.incomeCents,
    required this.creditCents,
    required this.otherCents,
    required this.recurringCents,
    required this.percentage,
  });

  final int incomeCents;
  final int creditCents;
  final int otherCents;
  final int recurringCents;
  final double percentage;

  int get expensesCents => creditCents + otherCents + recurringCents;
  int get liquidCents => incomeCents - expensesCents;

  /// Sem sobra não tem o que investir.
  int get investCents => liquidCents <= 0 ? 0 : (liquidCents * percentage / 100).round();
  int get freeCents => liquidCents - investCents;
  bool get isNegative => liquidCents < 0;
}

/// Aba "Cálculo mensal": quanto sobra da renda e quanto disso investir.
class MonthlyCalculationView extends StatefulWidget {
  const MonthlyCalculationView({super.key, required this.header});

  final Widget header;

  @override
  State<MonthlyCalculationView> createState() => _MonthlyCalculationViewState();
}

class _MonthlyCalculationViewState extends State<MonthlyCalculationView> {
  static const _presets = [10, 20, 25, 30];

  final _income = TextEditingController(text: 'R\$ 0,00');
  final _credit = TextEditingController(text: 'R\$ 0,00');
  final _other = TextEditingController(text: 'R\$ 0,00');
  final _percentage = TextEditingController(text: '25');
  final _formKey = GlobalKey<FormState>();

  /// Despesas vigentes fora do cartão (as do cartão já estão na fatura).
  late Future<double> _recurring = ExpenseService().getTotal(isCredit: false);
  MonthlyResult? _result;
  bool _isCalculating = false;

  @override
  void dispose() {
    _income.dispose();
    _credit.dispose();
    _other.dispose();
    _percentage.dispose();
    super.dispose();
  }

  int _cents(TextEditingController c) =>
      ExpenseModel.centsFromReais(CurrencyInputFormatter.deformatString(c.text));

  Future<void> _calculate() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isCalculating = true);
    // O total recorrente vem da API: se ele falhou, o cálculo também falha, e o
    // erro precisa aparecer em vez de sumir.
    try {
      final recurring = await _recurring;
      if (!mounted) return;
      setState(() {
        _result = MonthlyResult(
          incomeCents: _cents(_income),
          creditCents: _cents(_credit),
          otherCents: _cents(_other),
          recurringCents: ExpenseModel.centsFromReais(recurring),
          percentage: double.parse(_percentage.text.replaceAll(',', '.')),
        );
      });
    } on ApiException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isCalculating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Breakpoints.isMobile(context);

    return PageScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          widget.header,
          SizedBox(height: isMobile ? Spacing.md : Spacing.xxl),
          LayoutBuilder(
            builder: (context, constraints) {
              final form = _form(context);
              final result = _ResultPanel(result: _result);
              if (constraints.maxWidth < 760) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [form, const SizedBox(height: Spacing.md), result],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: form),
                  const SizedBox(width: Spacing.xl),
                  Expanded(flex: 6, child: result),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _form(BuildContext context) {
    final cs = context.colors;
    const gap = SizedBox(height: Spacing.lg);

    Widget money(String label, TextEditingController controller, {String? helper}) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FieldLabel(label),
            TextFormField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [CurrencyInputFormatter()],
              style: _moneyStyle(context),
              decoration: InputDecoration(helperText: helper),
              onFieldSubmitted: (_) => _calculate(),
            ),
          ],
        );

    return SurfaceCard(
      padding: EdgeInsets.all(Breakpoints.isMobile(context) ? Spacing.lg : Spacing.xl),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Dados do mês', style: context.text.titleMedium),
            const SizedBox(height: Spacing.lg),
            money('Renda do mês', _income),
            gap,
            money('Fatura do cartão de crédito', _credit),
            gap,
            money('Outras despesas', _other, helper: 'O que não está cadastrado'),
            gap,
            const _FieldLabel('Total recorrente'),
            FutureBuilder<double>(
              future: _recurring,
              builder: (context, snapshot) {
                final String text;
                if (snapshot.hasError) {
                  text = 'Não carregou';
                } else if (!snapshot.hasData) {
                  text = 'Carregando…';
                } else {
                  text = formatBrl(snapshot.data!);
                }
                return _ReadOnlyField(
                  text: text,
                  hasError: snapshot.hasError,
                  onRetry: snapshot.hasError
                      ? () => setState(() => _recurring = ExpenseService().getTotal(isCredit: false))
                      : null,
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.only(top: Spacing.xxs, left: Spacing.md),
              child: Text(
                'Despesas cadastradas fora do cartão',
                style: context.text.bodySmall?.copyWith(color: context.hhub.textMuted),
              ),
            ),
            gap,
            const _FieldLabel('Porcentagem para investir'),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110,
                  child: TextFormField(
                    controller: _percentage,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))],
                    style: _moneyStyle(context),
                    decoration: const InputDecoration(suffixText: '%'),
                    onChanged: (_) => setState(() {}),
                    onFieldSubmitted: (_) => _calculate(),
                    validator: (value) {
                      final n = double.tryParse((value ?? '').replaceAll(',', '.'));
                      if (n == null) return 'Informe a porcentagem';
                      if (n < 0 || n > 100) return 'De 0 a 100';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Wrap(
                      spacing: Spacing.xs,
                      runSpacing: Spacing.xs,
                      children: [
                        for (final p in _presets)
                          ChoiceChip(
                            label: Text('$p%'),
                            showCheckmark: false,
                            selected: _percentage.text == '$p',
                            onSelected: (_) => setState(() => _percentage.text = '$p'),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.xl),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _isCalculating ? null : _calculate,
                icon: _isCalculating
                    ? ButtonSpinner(color: cs.onSurfaceVariant)
                    : const Icon(Icons.calculate_rounded, size: 18),
                label: const Text('Calcular renda líquida'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle? _moneyStyle(BuildContext context) => context.text.bodyLarge?.copyWith(
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.xs),
      child: Text(
        text,
        style: context.text.labelLarge?.copyWith(
          color: context.colors.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// Valor que vem do servidor e não se edita aqui (cadeado).
class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.text, this.hasError = false, this.onRetry});
  final String text;
  final bool hasError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Container(
      height: 52,
      padding: const EdgeInsets.only(left: Spacing.md, right: Spacing.xxs),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: Radii.all(Radii.control),
        border: Border.all(color: hasError ? cs.error : cs.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: _moneyStyle(context)?.copyWith(
                color: hasError ? cs.error : cs.onSurfaceVariant,
              ),
            ),
          ),
          if (onRetry != null)
            IconButton(
              tooltip: 'Tentar de novo',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: Spacing.sm),
              child: Icon(Icons.lock_outline_rounded, size: 18, color: context.hhub.textMuted),
            ),
        ],
      ),
    );
  }
}

/// Lado direito: renda líquida, divisão e passo a passo.
class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.result});
  final MonthlyResult? result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    if (r == null) {
      return const SurfaceCard(
        child: MessageState(
          icon: Icons.calculate_rounded,
          title: 'Quanto sobra este mês?',
          message: 'Preencha a renda e a fatura, e calcule para ver a renda líquida e quanto investir.',
        ),
      );
    }

    final cs = context.colors;
    final isMobile = Breakpoints.isMobile(context);
    final liquidColor = r.isNegative ? cs.error : cs.primary;
    final pct = r.percentage % 1 == 0 ? r.percentage.toStringAsFixed(0) : r.percentage.toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfaceCard(
          highlighted: !r.isNegative,
          padding: EdgeInsets.all(isMobile ? Spacing.lg : Spacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Renda líquida', style: context.text.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(height: Spacing.xxs),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatBrl(r.liquidCents / 100),
                  style: (isMobile ? context.text.headlineSmall : context.text.displaySmall)
                      ?.copyWith(color: liquidColor),
                ),
              ),
              if (r.isNegative) ...[
                const SizedBox(height: Spacing.xs),
                Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 18, color: cs.error),
                    const SizedBox(width: Spacing.xs),
                    Expanded(
                      child: Text(
                        'As despesas passam da renda do mês.',
                        style: context.text.bodySmall?.copyWith(color: cs.error),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: Spacing.lg),
              _SplitBar(result: r),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        Row(
          children: [
            Expanded(
              child: _ValueCard(
                label: 'Quanto investir · $pct%',
                value: r.investCents / 100,
                color: context.hhub.success,
                note: r.investCents == 0 && r.liquidCents <= 0 ? 'Sem sobra este mês' : null,
              ),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: _ValueCard(
                label: 'Livre para gastar',
                value: r.freeCents / 100,
                color: r.freeCents < 0 ? cs.error : cs.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        SurfaceCard(
          padding: EdgeInsets.all(isMobile ? Spacing.lg : Spacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Passo a passo', style: context.text.titleMedium),
              const SizedBox(height: Spacing.sm),
              _Step(label: 'Renda do mês', cents: r.incomeCents),
              _Step(label: 'Fatura do cartão', cents: r.creditCents, minus: true),
              _Step(label: 'Outras despesas', cents: r.otherCents, minus: true),
              _Step(label: 'Total recorrente', cents: r.recurringCents, minus: true),
              const Divider(height: Spacing.lg),
              _Step(label: 'Renda líquida', cents: r.liquidCents, isTotal: true),
            ],
          ),
        ),
      ],
    );
  }
}


/// Barra dividida: despesas · investir · livre, proporcional à renda.
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.result});
  final MonthlyResult result;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final r = result;
    final free = r.freeCents < 0 ? 0 : r.freeCents;
    final parts = [
      (r.expensesCents, cs.error.withValues(alpha: 0.75), 'Despesas'),
      (r.investCents, context.hhub.success, 'Investir'),
      (free, cs.primary, 'Livre'),
    ];
    final sum = parts.fold<int>(0, (s, p) => s + p.$1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: Radii.all(Radii.pill),
          child: SizedBox(
            height: 10,
            width: double.infinity,
            child: sum == 0
                ? ColoredBox(color: cs.surfaceContainerHighest)
                : Row(
                    // Sem o stretch os ColoredBox (que não têm filho) ficam com altura 0.
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final p in parts)
                        if (p.$1 > 0)
                          Expanded(
                            flex: (p.$1 * 1000 ~/ sum).clamp(1, 1000),
                            child: ColoredBox(color: p.$2),
                          ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.lg,
          runSpacing: Spacing.xxs,
          children: [
            for (final p in parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: p.$2, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${p.$3} ${formatBrl(p.$1 / 100)}',
                    style: context.text.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _ValueCard extends StatelessWidget {
  const _ValueCard({required this.label, required this.value, required this.color, this.note});
  final String label;
  final double value;
  final Color color;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(Spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
          const SizedBox(height: Spacing.xxs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatBrl(value),
              style: context.text.headlineSmall?.copyWith(fontSize: 22, color: color),
            ),
          ),
          if (note != null)
            Text(note!, style: context.text.bodySmall?.copyWith(color: context.hhub.textMuted)),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.label, required this.cents, this.isTotal = false, this.minus = false});
  final String label;
  final int cents;
  final bool isTotal;

  /// Linha que se subtrai da renda (o valor vem positivo).
  final bool minus;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final sign = isTotal ? '=' : (minus ? '−' : '+');
    final style = (isTotal ? context.text.titleMedium : context.text.bodyMedium)?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: Text(sign, style: style?.copyWith(color: context.hhub.textMuted)),
          ),
          Expanded(
            child: Text(
              label,
              style: style?.copyWith(color: isTotal ? cs.onSurface : cs.onSurfaceVariant),
            ),
          ),
          Text(
            formatBrl(cents / 100),
            style: style?.copyWith(
              color: isTotal && cents < 0 ? cs.error : null,
              fontWeight: isTotal ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
