import 'database.dart';

class FechamentoResumo {
  final int id;
  final DateTime abertoEm;
  final DateTime fechadoEm;
  final int esperadoCentavos;
  final int contadoCentavos;
  final int diferencaCentavos;

  const FechamentoResumo({
    required this.id,
    required this.abertoEm,
    required this.fechadoEm,
    required this.esperadoCentavos,
    required this.contadoCentavos,
    required this.diferencaCentavos,
  });
}

class ResumoInicio {
  final int vendasHojeCentavos;
  final int pedidosHoje;
  final int estoqueBaixo;
  final bool caixaAberto;
  final String? operadorCaixa;
  final DateTime? caixaAbertoEm;
  final String? alertaEstoque;
  final FechamentoResumo? ultimoFechamento;

  const ResumoInicio({
    required this.vendasHojeCentavos,
    required this.pedidosHoje,
    required this.estoqueBaixo,
    required this.caixaAberto,
    required this.operadorCaixa,
    required this.caixaAbertoEm,
    required this.alertaEstoque,
    required this.ultimoFechamento,
  });
}

class ResumoRepo {
  Future<ResumoInicio> carregar() async {
    final database = await AppDatabase.instance.db;
    final agora = DateTime.now();
    final inicioDia =
        DateTime(agora.year, agora.month, agora.day).toIso8601String();
    final inicioAmanha =
        DateTime(agora.year, agora.month, agora.day + 1).toIso8601String();

    final vendas = await database.rawQuery('''
      SELECT COALESCE(SUM(valor_centavos), 0) AS total
      FROM pagamentos
      WHERE status = 'confirmado' AND pago_em >= ? AND pago_em < ?
    ''', [inicioDia, inicioAmanha]);
    final pedidos = await database.rawQuery('''
      SELECT COUNT(DISTINCT p.id) AS total
      FROM pedidos p
      JOIN pagamentos pg ON pg.pedido_id = p.id
      WHERE p.status = 'concluido'
        AND pg.status = 'confirmado'
        AND p.concluido_em >= ?
        AND p.concluido_em < ?
    ''', [inicioDia, inicioAmanha]);
    final abertos = await database.rawQuery('''
      SELECT c.aberto_em, u.nome AS operador
      FROM caixas c
      JOIN usuarios u ON u.id = c.usuario_abertura_id
      WHERE c.status = 'aberto'
      ORDER BY c.aberto_em DESC
      LIMIT 1
    ''');
    final estoquesBaixos = await database.rawQuery('''
      SELECT nome, quantidade, minimo, unidade
      FROM estoque
      WHERE quantidade < minimo
      ORDER BY CASE WHEN minimo = 0 THEN 1 ELSE quantidade / minimo END,
               quantidade - minimo
    ''');
    final fechamentos = await database.query(
      'caixas',
      where: "status = 'fechado'",
      orderBy: 'fechado_em DESC, id DESC',
      limit: 1,
    );

    String? alerta;
    if (estoquesBaixos.isNotEmpty) {
      final item = estoquesBaixos.first;
      final quantidade = (item['quantidade'] as num).toDouble();
      alerta =
          '${item['nome']} • ${fmtQuantidade(quantidade)} ${item['unidade']} disponíveis (mínimo ${fmtQuantidade((item['minimo'] as num).toDouble())})';
    }

    FechamentoResumo? fechamento;
    if (fechamentos.isNotEmpty) {
      final caixa = fechamentos.first;
      final fechadoEm = caixa['fechado_em'];
      if (fechadoEm is String) {
        fechamento = FechamentoResumo(
          id: caixa['id'] as int,
          abertoEm: DateTime.parse(caixa['aberto_em'] as String),
          fechadoEm: DateTime.parse(fechadoEm),
          esperadoCentavos: (caixa['valor_esperado_centavos'] as int?) ?? 0,
          contadoCentavos: (caixa['valor_contado_centavos'] as int?) ?? 0,
          diferencaCentavos: (caixa['diferenca_centavos'] as int?) ?? 0,
        );
      }
    }

    return ResumoInicio(
      vendasHojeCentavos: (vendas.first['total'] as num).toInt(),
      pedidosHoje: (pedidos.first['total'] as num).toInt(),
      estoqueBaixo: estoquesBaixos.length,
      caixaAberto: abertos.isNotEmpty,
      operadorCaixa:
          abertos.isEmpty ? null : abertos.first['operador'] as String,
      caixaAbertoEm: abertos.isEmpty
          ? null
          : DateTime.parse(abertos.first['aberto_em'] as String),
      alertaEstoque: alerta,
      ultimoFechamento: fechamento,
    );
  }
}

String fmtQuantidade(double quantidade) => quantidade % 1 == 0
    ? quantidade.toInt().toString()
    : quantidade.toStringAsFixed(2).replaceAll('.', ',');
