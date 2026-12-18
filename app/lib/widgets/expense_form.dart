import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:my_platform/models/expense_model.dart';
import 'package:my_platform/services/api_client.dart';
import 'package:my_platform/services/currency_formatter.dart';
import 'package:my_platform/services/expense_service.dart';

class ExpenseForm extends StatefulWidget {
  final ExpenseModel? expense; // se vier, edita; se não, cria

  const ExpenseForm({super.key, this.expense});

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
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');

    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      padding: const EdgeInsets.all(20.0),
      child: Form(
        key: _formKey,
        // Rolável: com o teclado aberto o bottom sheet fica baixo demais pra tudo.
        child: SingleChildScrollView(
          child: Column(
            children: [
              // Title
              TextFormField(
                controller: _name,
                keyboardType: TextInputType.text,
                decoration: const InputDecoration(
                  labelText: 'Nome da despesa',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'É necessário preencher o nome';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20.0),
              // Amount
              TextFormField(
                controller: _value,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Valor da despesa',
                ),
                inputFormatters: [
                  CurrencyInputFormatter(),
                ],
                // Compara o número, não o texto: o formatter escreve `R$` + espaço
                // não separável, que nunca bateria com um 'R$ 0,00' digitado aqui.
                validator: (value) {
                  if (CurrencyInputFormatter.deformatString(value ?? '') <= 0) {
                    return 'É necessário preencher o valor';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20.0),
              CheckboxListTile(
                title: const Text('Despesa recorrente'),
                subtitle: const Text(
                  'Sem data final: vale todo mês a partir do início',
                ),
                value: _isRecurring,
                onChanged: (value) {
                  setState(() {
                    _isRecurring = value!;
                    _dateError = null;
                    // Recorrente não tem fim. Desmarcar deixa o fim vazio de
                    // propósito: o salvar pede pra escolher o período.
                    _dateEnd = null;
                  });
                },
              ),
              const SizedBox(height: 8.0),
              // Datas
              Row(
                children: [
                  Expanded(
                    child: Text(_datesLabel(dateFormat)),
                  ),
                  IconButton(
                    onPressed: _isRecurring ? pickStartDate : pickDateRange,
                    icon: const Icon(Icons.calendar_month),
                  ),
                ],
              ),
              if (_dateError != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _dateError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 20.0),
              CheckboxListTile(
                title: const Text('É Crédito?'),
                value: _isCredit,
                onChanged: (value) {
                  setState(() {
                    _isCredit = value!;
                  });
                },
              ),
              const SizedBox(height: 20.0),
              ElevatedButton.icon(
                onPressed: _isSaving
                    ? null
                    : () {
                        final dateError = _validateDates();
                        setState(() => _dateError = dateError);
                        if (_formKey.currentState!.validate() &&
                            dateError == null) {
                          _saveExpense();
                        }
                      },
                icon: const Icon(Icons.save),
                label: Text(widget.expense == null ? 'Salvar' : 'Atualizar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _datesLabel(DateFormat format) {
    String fmt(DateTime? d) => d == null ? 'sem data' : format.format(d);

    if (_isRecurring) {
      return _dateStart == null
          ? 'Selecione a data de início'
          : 'Começa em: ${fmt(_dateStart)}';
    }
    if (_dateStart == null && _dateEnd == null) {
      return 'Selecione o período';
    }
    return 'Data inicial: ${fmt(_dateStart)}\nData final: ${fmt(_dateEnd)}';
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
        // fecha o bottomsheet pedindo o refresh da lista
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (e) {
      // Erro do servidor: mantém o formulário aberto com o que foi digitado.
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
}
