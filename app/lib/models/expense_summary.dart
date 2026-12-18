import 'package:my_platform/models/expense_model.dart';

/// Totais das despesas vigentes, somados em centavos (nunca em double).
///
/// Só entram as saídas, igual ao `sumExits` do servidor (`GET /expenses/total`):
/// entrada (salário etc.) não é despesa, e somá-la inflaria todos os totais.
class ExpenseSummary {
  factory ExpenseSummary(List<ExpenseModel> expenses) =>
      ExpenseSummary._(expenses.where(isExit).toList());

  ExpenseSummary._(List<ExpenseModel> exits)
      : count = exits.length,
        totalCents = sumCents(exits),
        recurringCents = sumCents(exits.where(_isRecurring)),
        recurringCount = exits.where(_isRecurring).length,
        creditCents = sumCents(exits.where((e) => e.isCredit)),
        creditCount = exits.where((e) => e.isCredit).length;

  final int count;
  final int totalCents;
  final int recurringCents;
  final int recurringCount;
  final int creditCents;
  final int creditCount;

  double get total => totalCents / 100;
  double get recurring => recurringCents / 100;
  double get credit => creditCents / 100;

  /// Fração do total (0 a 1), para as barrinhas.
  double share(int cents) => totalCents == 0 ? 0 : cents / totalCents;

  static bool isExit(ExpenseModel e) => e.type == ExpenseModel.typeExit;

  static bool _isRecurring(ExpenseModel e) => e.dateStart != null && e.dateEnd == null;

  /// Soma só as saídas de [expenses], em centavos.
  static int sumCents(Iterable<ExpenseModel> expenses) =>
      expenses.where(isExit).fold(0, (sum, e) => sum + e.valueCents);
}
