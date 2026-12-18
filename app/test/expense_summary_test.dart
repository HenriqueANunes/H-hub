import 'package:flutter_test/flutter_test.dart';
import 'package:my_platform/models/expense_model.dart';
import 'package:my_platform/models/expense_summary.dart';

void main() {
  final start = DateTime(2026, 1, 1);

  test('entrada não entra em nenhum total (igual ao servidor)', () {
    final summary = ExpenseSummary([
      ExpenseModel(name: 'Aluguel', valueCents: 180000, dateStart: start),
      const ExpenseModel(name: 'Academia', valueCents: 9900, isCredit: true),
      ExpenseModel(
        name: 'Salário',
        valueCents: 500000,
        dateStart: start,
        type: ExpenseModel.typeEntry,
        isCredit: true,
      ),
    ]);

    expect(summary.count, 2);
    expect(summary.totalCents, 189900);
    expect(summary.recurringCents, 180000);
    expect(summary.recurringCount, 1);
    expect(summary.creditCents, 9900);
    expect(summary.creditCount, 1);
  });

  test('sumCents ignora entradas', () {
    expect(
      ExpenseSummary.sumCents([
        const ExpenseModel(name: 'Luz', valueCents: 15000),
        const ExpenseModel(name: 'Pix recebido', valueCents: 7000, type: ExpenseModel.typeEntry),
      ]),
      15000,
    );
  });
}
