import 'caixa_repo.dart';
import 'database.dart';

class VendasPeriodo {
  final int totalCentavos;
  final int pedidos;
  final int dinheiroCentavos;
  final int pixCentavos;
  final int debitoCentavos;
  final int creditoCentavos;

  const VendasPeriodo({
    required this.totalCentavos,
    required this.pedidos,
    required this.dinheiroCentavos,
    required this.pixCentavos,
    required this.debitoCentavos,
    required this.creditoCentavos,
  });
}

class DetalheFechamento {
  final CaixaFechado caixa;
  final int dinheiroCentavos;
  final int pixCentavos;
  final int debitoCentavos;
  final int creditoCentavos;
  final List<MovimentoCaixa> movimentos;

  const DetalheFechamento({
    required this.caixa,
    required this.dinheiroCentavos,
    required this.pixCentavos,
    required this.debitoCentavos,
    required this.creditoCentavos,
    required this.movimentos,
  });
}

class RelatorioRepo {
  Future<VendasPeriodo> vendas({
    required DateTime inicio,
    required DateTime fim,
  }) async {
    final database = await AppDatabase.instance.db;
    final limite = DateTime(fim.year, fim.month, fim.day + 1);
    final linhas = await database.rawQuery('''
      SELECT COUNT(DISTINCT pedido_id) AS pedidos,
             COALESCE(SUM(valor_centavos), 0) AS total,
             COALESCE(SUM(CASE WHEN forma_pagamento = 'dinheiro'
               THEN valor_centavos ELSE 0 END), 0) AS dinheiro,
             COALESCE(SUM(CASE WHEN forma_pagamento = 'pix'
               THEN valor_centavos ELSE 0 END), 0) AS pix,
             COALESCE(SUM(CASE WHEN forma_pagamento = 'debito'
               THEN valor_centavos ELSE 0 END), 0) AS debito,
             COALESCE(SUM(CASE WHEN forma_pagamento = 'credito'
               THEN valor_centavos ELSE 0 END), 0) AS credito
      FROM pagamentos
      WHERE status = 'confirmado' AND pago_em >= ? AND pago_em < ?
    ''', [
      DateTime(inicio.year, inicio.month, inicio.day).toIso8601String(),
      limite.toIso8601String(),
    ]);
    final linha = linhas.single;
    return VendasPeriodo(
      totalCentavos: (linha['total'] as num).toInt(),
      pedidos: (linha['pedidos'] as num).toInt(),
      dinheiroCentavos: (linha['dinheiro'] as num).toInt(),
      pixCentavos: (linha['pix'] as num).toInt(),
      debitoCentavos: (linha['debito'] as num).toInt(),
      creditoCentavos: (linha['credito'] as num).toInt(),
    );
  }

  Future<List<CaixaFechado>> fechamentos({int limite = 100}) =>
      CaixaRepo().listarFechados(limite: limite);

  Future<DetalheFechamento?> detalheFechamento(int caixaId) async {
    final database = await AppDatabase.instance.db;
    final linhas = await database.rawQuery('''
      SELECT c.*, u.nome AS operador
      FROM caixas c
      JOIN usuarios u ON u.id = c.usuario_abertura_id
      WHERE c.id = ? AND c.status = 'fechado'
      LIMIT 1
    ''', [caixaId]);
    if (linhas.isEmpty) return null;
    final pagamentos = await database.rawQuery('''
      SELECT forma_pagamento, COALESCE(SUM(valor_centavos), 0) AS total
      FROM pagamentos
      WHERE caixa_id = ? AND status = 'confirmado'
      GROUP BY forma_pagamento
    ''', [caixaId]);
    final totais = <String, int>{
      'dinheiro': 0,
      'pix': 0,
      'debito': 0,
      'credito': 0,
    };
    for (final pagamento in pagamentos) {
      totais[pagamento['forma_pagamento'] as String] =
          (pagamento['total'] as num).toInt();
    }

    return DetalheFechamento(
      caixa: CaixaFechado.fromMap(linhas.first),
      dinheiroCentavos: totais['dinheiro']!,
      pixCentavos: totais['pix']!,
      debitoCentavos: totais['debito']!,
      creditoCentavos: totais['credito']!,
      movimentos: await CaixaRepo().listarMovimentos(caixaId),
    );
  }
}
