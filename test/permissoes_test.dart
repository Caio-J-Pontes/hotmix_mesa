import 'package:flutter_test/flutter_test.dart';

import 'package:hotmix_mesa/core/permissoes.dart';

void main() {
  test('gerente pode acessar todos os recursos', () {
    _expectPerfil('gerente', Recurso.values.toSet());
  });

  test('caixa pode operar caixa, pagamentos, pedidos e relatórios', () {
    _expectPerfil('caixa', {
      Recurso.caixa,
      Recurso.pagamento,
      Recurso.pedidos,
      Recurso.relatorios,
    });
  });

  test('garcom pode operar somente pedidos', () {
    _expectPerfil('garcom', {Recurso.pedidos});
  });

  test('estoquista pode operar produtos e estoque', () {
    _expectPerfil('estoquista', {Recurso.produtos, Recurso.estoque});
  });

  test('perfil desconhecido não recebe permissões', () {
    _expectPerfil('desconhecido', {});
  });
}

void _expectPerfil(String perfil, Set<Recurso> permitidos) {
  for (final recurso in Recurso.values) {
    expect(
      podeAcessar(perfil, recurso),
      permitidos.contains(recurso),
      reason: '$perfil: $recurso',
    );
  }
}
