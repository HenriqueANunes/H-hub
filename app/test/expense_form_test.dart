import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_platform/models/expense_model.dart';
import 'package:my_platform/widgets/expense_form.dart';

Future<void> _pumpForm(WidgetTester tester, ExpenseModel? expense) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: ExpenseForm(expense: expense)),
  ));
}

bool _recurringChecked(WidgetTester tester) => tester
    .widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, 'Despesa recorrente'))
    .value!;

void main() {
  testWidgets('despesa com início e sem fim abre como recorrente', (tester) async {
    await _pumpForm(
      tester,
      ExpenseModel(
        id: 1,
        name: 'Aluguel',
        valueCents: 150000,
        dateStart: DateTime(2026, 1, 1),
      ),
    );

    expect(_recurringChecked(tester), isTrue);
    expect(find.text('Começa em: 01/01/2026'), findsOneWidget);
  });

  testWidgets('despesa com período não abre como recorrente', (tester) async {
    await _pumpForm(
      tester,
      ExpenseModel(
        id: 1,
        name: 'Curso',
        valueCents: 30000,
        dateStart: DateTime(2026, 1, 1),
        dateEnd: DateTime(2026, 6, 30),
      ),
    );

    expect(_recurringChecked(tester), isFalse);
    expect(find.textContaining('Data final: 30/06/2026'), findsOneWidget);
  });

  testWidgets('desmarcar recorrente sem escolher o período não salva', (tester) async {
    await _pumpForm(
      tester,
      ExpenseModel(
        id: 1,
        name: 'Aluguel',
        valueCents: 150000,
        dateStart: DateTime(2026, 1, 1),
      ),
    );

    await tester.tap(find.text('Despesa recorrente'));
    await tester.pump();
    await tester.tap(find.text('Atualizar'));
    await tester.pump();

    expect(find.text('Selecione o período, ou marque como recorrente'), findsOneWidget);
  });

  testWidgets('recorrente sem data de início não salva', (tester) async {
    await _pumpForm(tester, null);

    await tester.enterText(find.widgetWithText(TextFormField, 'Nome da despesa'), 'Luz');
    await tester.tap(find.text('Despesa recorrente'));
    await tester.pump();
    await tester.tap(find.text('Salvar'));
    await tester.pump();

    // Aparece no rótulo e na mensagem de erro.
    expect(find.text('Selecione a data de início'), findsNWidgets(2));
  });
}
