import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class CurrencyInputFormatter extends TextInputFormatter {
  /// Até 13 dígitos (R$ 99 bilhões): acima disso o double perde os centavos.
  static const _maxDigits = 13;

  final NumberFormat _formatter = NumberFormat.currency(
    locale: 'pt_BR',
    symbol: 'R\$',
  );

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {

    if (newValue.text.isEmpty) {
      return newValue.copyWith(text: '');
    }

    // Remove tudo que não for número. Sem nenhum dígito (colou ou digitou só
    // letras) vale zero, em vez de quebrar no parse.
    String onlyNumbers = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (onlyNumbers.length > _maxDigits) {
      return oldValue;
    }

    // Converte para double considerando 2 casas decimais
    double value = onlyNumbers.isEmpty ? 0 : double.parse(onlyNumbers) / 100;

    // Formata em moeda brasileira
    final newText = _formatter.format(value);

    return TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
    );
  }

  /// Valor em reais do texto formatado. Campo vazio ou ilegível vale zero.
  /// O `trim` também tira o espaço não separável (U+00A0) que o pt_BR põe
  /// depois do `R$`.
  static double deformatString(String value) {
    String cleaned = value.replaceAll("R\$", "").trim().replaceAll(".", "").replaceAll(",", ".");
    return double.tryParse(cleaned) ?? 0;
  }
}
