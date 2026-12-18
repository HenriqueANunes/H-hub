import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:my_platform/models/expense_model.dart';
import 'package:my_platform/services/api_client.dart';
import 'package:my_platform/services/currency_formatter.dart';
import 'package:my_platform/services/expense_service.dart';
import 'package:my_platform/themes/tokens.dart';
import 'package:my_platform/widgets/ui.dart';

/// O que aconteceu com a despesa quando o formulário fechou.
enum ExpenseFormResult { created, updated, deleted }

/// Onde o formulário está desenhado. Muda o cabeçalho e o rodapé.
enum ExpenseFormLayout { dialog, panel, sheet }

/// Abre o formulário no formato do tamanho da tela:
/// celular → bottom sheet; desktop editando → painel à direita; senão → diálogo.
Future<ExpenseFormResult?> showExpenseForm(BuildContext context, {ExpenseModel? expense}) {
  final width = MediaQuery.sizeOf(context).width;

  if (width < Breakpoints.tablet) {
    return showModalBottomSheet<ExpenseFormResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ExpenseForm(expense: expense, layout: ExpenseFormLayout.sheet),
    );
  }

  if (expense != null && width >= Breakpoints.desktop) {
    return showGeneralDialog<ExpenseFormResult>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar',
      barrierColor: Theme.of(context).colorScheme.scrim,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (context, _, _) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: Container(
            width: Breakpoints.sidePanelWidth,
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: Theme.of(context).colorScheme.outline)),
            ),
            child: SafeArea(
              child: ExpenseForm(expense: expense, layout: ExpenseFormLayout.panel),
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(0.08, 0), end: Offset.zero)
            .chain(CurveTween(curve: Curves.easeOut))
            .animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  return showDialog<ExpenseFormResult>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Breakpoints.dialogWidth),
        child: ExpenseForm(expense: expense),
      ),
    ),
  );
}

class ExpenseForm extends StatefulWidget {
  final ExpenseModel? expense; // se vier, edita; se não, cria
  final ExpenseFormLayout layout;

  const ExpenseForm({super.key, this.expense, this.layout = ExpenseFormLayout.dialog});

  @override
  State<StatefulWidget> createState() => ExpenseFormState();
}

class ExpenseFormState extends State<ExpenseForm> {
  final _name = TextEditingController();
  final _value = TextEditingController();
  bool _isCredit = false;
  bool _isSaving = false;
  // Separadas, e não um DateTimeRange: uma despesa pode ter início sem fim (ou o
  // contrário), e editar o nome dela não pode inventar a data que falta.
  DateTime? _dateStart;
  DateTime? _dateEnd;
  // Recorrente = tem início e não tem fim: vale todo mês até ser apagada ou
  // ganhar uma data final.
  bool _isRecurring = false;
  String? _dateError;

  final _formKey = GlobalKey<FormState>();
  final _dateFormat = DateFormat('dd/MM/yyyy');

  bool get _isEditing => widget.expense != null;

  @override
  void initState() {
    super.initState();

    if (widget.expense != null) {
      // edição
      _name.text = widget.expense!.name;
      _value.text = NumberFormat.currency(
        locale: 'pt_BR',
        symbol: 'R\$',
      ).format(widget.expense!.value);
      _isCredit = widget.expense!.isCredit;
      _dateStart = widget.expense!.dateStart;
      _dateEnd = widget.expense!.dateEnd;
      _isRecurring = _dateStart != null && _dateEnd == null;
    } else {
      // novo
      _value.text = 'R\$ 0,00';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPanel = widget.layout == ExpenseFormLayout.panel;
    final isSheet = widget.layout == ExpenseFormLayout.sheet;
    final horizontal = isSheet ? Spacing.lg : Spacing.xl;

    final body = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(horizontal, Spacing.xs, horizontal, Spacing.lg),
      child: Form(key: _formKey, child: _fields(context)),
    );

    final column = Column(
      mainAxisSize: isPanel ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, horizontal, showClose: !isSheet),
        if (isPanel) Expanded(child: body) else Flexible(child: body),
        _footer(context, horizontal),
      ],
    );

    if (!isSheet) return column;

    // Com o teclado aberto o sheet sobe junto e o meio rola.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
        child: column,
      ),
    );
  }

  Widget _header(BuildContext context, double horizontal, {required bool showClose}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontal,
        showClose ? Spacing.lg : 0,
        showClose ? Spacing.sm : horizontal,
        Spacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _isEditing ? 'Editar despesa' : 'Nova despesa',
              style: context.text.titleLarge,
            ),
          ),
          if (showClose)
            IconButton(
              tooltip: 'Fechar',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }

  Widget _fields(BuildContext context) {
    final cs = context.colors;
    const gap = SizedBox(height: Spacing.lg);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Nome da despesa'),
        TextFormField(
          key: const Key('expense-name'),
          controller: _name,
          autofocus: !_isEditing && widget.layout != ExpenseFormLayout.sheet,
          keyboardType: TextInputType.text,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: 'Ex.: Aluguel'),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'É necessário preencher o nome';
            }
            return null;
          },
        ),
        gap,
        const _Label('Valor'),
        TextFormField(
          key: const Key('expense-value'),
          controller: _value,
          keyboardType: TextInputType.number,
          style: context.text.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          inputFormatters: [CurrencyInputFormatter()],
          // Compara o número, não o texto: o formatter escreve `R$` + espaço
          // não separável, que nunca bateria com um 'R$ 0,00' digitado aqui.
          validator: (value) {
            if (CurrencyInputFormatter.deformatString(value ?? '') <= 0) {
              return 'É necessário preencher o valor';
            }
            return null;
          },
        ),
        gap,
        _OptionTile(
          title: 'Despesa recorrente',
          subtitle: 'Sem data final: vale todo mês a partir do início',
          value: _isRecurring,
          onChanged: (value) {
            setState(() {
              _isRecurring = value;
              _dateError = null;
              // Recorrente não tem fim. Desmarcar deixa o fim vazio de
              // propósito: o salvar pede pra escolher o período.
              _dateEnd = null;
            });
          },
        ),
        const SizedBox(height: Spacing.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _DateField(
                label: _isRecurring ? 'Início' : 'Data inicial',
                value: _dateStart == null ? null : _dateFormat.format(_dateStart!),
                hasError: _dateError != null && _dateStart == null,
                onTap: _isRecurring ? pickStartDate : pickDateRange,
              ),
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: _DateField(
                label: 'Data final',
                value: _isRecurring
                    ? 'Sem data final'
                    : _dateEnd == null
                        ? null
                        : _dateFormat.format(_dateEnd!),
                hasError: _dateError != null && !_isRecurring && _dateEnd == null,
                onTap: _isRecurring ? null : pickDateRange,
              ),
            ),
          ],
        ),
        if (_dateError != null)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xs, left: Spacing.xxs),
            child: Text(
              _dateError!,
              style: context.text.bodySmall?.copyWith(color: cs.error),
            ),
          )
        else if (!_isRecurring && _dateStart == null && _dateEnd == null)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xs, left: Spacing.xxs),
            child: Text(
              'Sem datas, a despesa vale sempre.',
              style: context.text.bodySmall?.copyWith(color: context.hhub.textMuted),
            ),
          )
        else if (!_isRecurring)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() {
                _dateStart = null;
                _dateEnd = null;
                _dateError = null;
              }),
              child: const Text('Limpar datas'),
            ),
          ),
        gap,
        _OptionTile(
          title: 'É crédito?',
          subtitle: 'Entra na fatura do cartão',
          value: _isCredit,
          onChanged: (value) => setState(() => _isCredit = value),
        ),
      ],
    );
  }

  Widget _footer(BuildContext context, double horizontal) {
    final cs = context.colors;
    final saveLabel = _isEditing ? 'Atualizar' : 'Salvar';
    final save = FilledButton(
      onPressed: _isSaving ? null : _submit,
      child: _isSaving
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ButtonSpinner(color: cs.onSurfaceVariant),
                const SizedBox(width: 10),
                Text(saveLabel),
              ],
            )
          : Text(saveLabel),
    );

    return Container(
      padding: EdgeInsets.fromLTRB(horizontal, Spacing.md, horizontal, Spacing.md),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: cs.outlineVariant))),
      child: Row(
        children: [
          if (_isEditing)
            TextButton.icon(
              onPressed: _isSaving ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: cs.error),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('Excluir'),
            ),
          const Spacer(),
          if (widget.layout != ExpenseFormLayout.sheet) ...[
            TextButton(
              onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(foregroundColor: cs.onSurface),
              child: const Text('Cancelar'),
            ),
            const SizedBox(width: Spacing.xs),
          ],
          if (widget.layout == ExpenseFormLayout.sheet && !_isEditing)
            Expanded(flex: 100, child: save)
          else
            save,
        ],
      ),
    );
  }

  void _submit() {
    final dateError = _validateDates();
    setState(() => _dateError = dateError);
    if (_formKey.currentState!.validate() && dateError == null) {
      _saveExpense();
    }
  }

  /// Datas coerentes com o checkbox; devolve a mensagem de erro, ou null.
  /// Sem data nenhuma continua valendo (despesa vigente sempre), como antes.
  String? _validateDates() {
    if (_isRecurring && _dateStart == null) {
      return 'Selecione a data de início';
    }
    if (!_isRecurring && _dateStart != null && _dateEnd == null) {
      return 'Selecione o período, ou marque como recorrente';
    }
    return null;
  }

  Future<void> pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: _dateStart ?? DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _dateStart = picked;
        _dateError = null;
      });
    }
  }

  Future<void> pickDateRange() async {
    final newDateRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _dateStart != null && _dateEnd != null
          ? DateTimeRange(start: _dateStart!, end: _dateEnd!)
          : null,
    );
    if (newDateRange != null) {
      setState(() {
        _dateStart = newDateRange.start;
        _dateEnd = newDateRange.end;
        _dateError = null;
      });
    }
  }

  Future<void> _saveExpense() async {
    final expense = ExpenseModel(
      id: widget.expense?.id,
      name: _name.text.trim(),
      valueCents: ExpenseModel.centsFromReais(
        CurrencyInputFormatter.deformatString(_value.text),
      ),
      dateStart: _dateStart,
      dateEnd: _isRecurring ? null : _dateEnd,
      // Sem isso, editar uma entrada a transformaria em saída (o padrão do model).
      type: widget.expense?.type ?? ExpenseModel.typeExit,
      isCredit: _isCredit,
    );

    setState(() => _isSaving = true);

    try {
      await ExpenseService().saveExpense(expenseObj: expense);
      if (mounted) {
        // Fecha pedindo o refresh da lista.
        Navigator.of(context).pop(_isEditing ? ExpenseFormResult.updated : ExpenseFormResult.created);
      }
    } on ApiException catch (e) {
      // Erro do servidor: mantém o formulário aberto com o que foi digitado.
      if (mounted) {
        setState(() => _isSaving = false);
        showAppSnackBar(context, e.message, isError: true);
      }
    }
  }

  Future<void> _delete() async {
    final expense = widget.expense!;
    if (!await confirmDeleteExpense(context, expense) || !mounted) return;

    setState(() => _isSaving = true);
    try {
      await ExpenseService().deleteExpense(expense.id!);
      if (mounted) Navigator.of(context).pop(ExpenseFormResult.deleted);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        showAppSnackBar(context, e.message, isError: true);
      }
    }
  }
}

/// Rótulo em cima do campo, como no design.
class _Label extends StatelessWidget {
  const _Label(this.text);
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

/// Checkbox num card com borda (recorrente, crédito).
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return CheckboxListTile(
      value: value,
      onChanged: (v) => onChanged(v ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
      tileColor: value ? cs.primaryContainer : cs.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.all(Radii.tab),
        side: BorderSide(color: value ? context.hhub.primaryBorder : cs.outline),
      ),
      title: Text(title, style: context.text.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
      subtitle: Text(subtitle, style: context.text.bodySmall),
    );
  }
}

/// Campo de data só de leitura que abre o calendário.
class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
    this.hasError = false,
  });

  final String label;
  final String? value;

  /// Sem `onTap` o campo fica desabilitado (fim de uma recorrente).
  final VoidCallback? onTap;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final enabled = onTap != null;
    final borderColor = hasError ? cs.error : cs.outline;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        Material(
          color: enabled ? cs.surfaceContainer : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: Radii.all(Radii.control),
            side: BorderSide(color: enabled ? borderColor : cs.outlineVariant),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: Radii.all(Radii.control),
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(
                    enabled ? Icons.calendar_today_rounded : Icons.all_inclusive_rounded,
                    size: 18,
                    color: enabled ? cs.onSurfaceVariant : context.hhub.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      value ?? 'Selecionar',
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyLarge?.copyWith(
                        color: value == null || !enabled ? context.hhub.textMuted : cs.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
