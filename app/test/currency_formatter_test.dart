import 'package:flutter_test/flutter_test.dart';

import 'package:my_platform/services/currency_formatter.dart';

TextEditingValue _type(String old, String typed) => CurrencyInputFormatter()
    .formatEditUpdate(TextEditingValue(text: old), TextEditingValue(text: typed));

void main() {
  test('texto sem nenhum dígito vale zero em vez de quebrar', () {
    final result = _type('R\$ 12,34', 'abc');
    expect(CurrencyInputFormatter.deformatString(result.text), 0);
  });

  test('formata em reais e volta pro mesmo número', () {
    final result = _type('', '123456');
    expect(CurrencyInputFormatter.deformatString(result.text), 1234.56);
  });

  test('o espaço não separável do pt_BR não atrapalha a leitura do zero', () {
    final zero = _type('R\$ 0,01', 'R\$ 0,0');
    expect(zero.text, contains(' '));
    expect(CurrencyInputFormatter.deformatString(zero.text), 0);
  });

  test('vazio e lixo valem zero', () {
    expect(CurrencyInputFormatter.deformatString(''), 0);
    expect(CurrencyInputFormatter.deformatString('R\$ '), 0);
  });

  test('não passa de 13 dígitos (o double perderia os centavos)', () {
    final old = TextEditingValue(text: 'R\$ 1,00');
    final result = CurrencyInputFormatter()
        .formatEditUpdate(old, TextEditingValue(text: '1' * 14));
    expect(result, old);
  });
}
