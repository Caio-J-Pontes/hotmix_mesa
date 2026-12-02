import 'package:flutter_test/flutter_test.dart';

import 'package:hotmix_mesa/core/dinheiro.dart';

void main() {
  test('converte preço em reais para centavos', () {
    expect(converterParaCentavos('12,50'), 1250);
    expect(converterParaCentavos('12.5'), 1250);
    expect(converterParaCentavos('0'), 0);
  });

  test('rejeita preço negativo, inválido ou fora do limite SQLite', () {
    expect(converterParaCentavos('-1,00'), isNull);
    expect(converterParaCentavos('12,345'), isNull);
    expect(converterParaCentavos('999999999999999999999'), isNull);
    expect(converterParaCentavos('92233720368547758,08'), isNull);
  });
}
