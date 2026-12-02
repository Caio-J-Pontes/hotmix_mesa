import 'package:sqflite/sqflite.dart';

import '../core/eventos.dart';
import 'database.dart';

class ResumoCaixa {
  final int id;
  final int usuarioAberturaId;
  final String operador;
  final DateTime abertoEm;
  final int valorInicialCentavos;
  final int dinheiroCentavos;
  final int pixCentavos;
  final int debitoCentavos;
  final int creditoCentavos;
  final int entradasCentavos;
  final int saidasCentavos;
  final int sangriasCentavos;

  const ResumoCaixa({
    required this.id,
    required this.usuarioAberturaId,
    required this.operador,
    required this.abertoEm,
    required this.valorInicialCentavos,
    required this.dinheiroCentavos,
    required this.pixCentavos,
    required this.debitoCentavos,
    required this.creditoCentavos,
    required this.entradasCentavos,
    required this.saidasCentavos,
    required this.sangriasCentavos,
  });

  int get esperadoCentavos =>
      valorInicialCentavos +
      dinheiroCentavos +
      entradasCentavos -
      saidasCentavos -
      sangriasCentavos;
}

class MovimentoCaixa {
  final int id;
  final String tipo;
  final int valorCentavos;
  final String descricao;
  final String usuario;
  final DateTime criadoEm;

  const MovimentoCaixa({
    required this.id,
    required this.tipo,
    required this.valorCentavos,
    required this.descricao,
    required this.usuario,
    required this.criadoEm,
  });

  factory MovimentoCaixa.fromMap(Map<String, Object?> mapa) => MovimentoCaixa(
        id: mapa['id'] as int,
        tipo: mapa['tipo'] as String,
        valorCentavos: mapa['valor_centavos'] as int,
        descricao: mapa['descricao'] as String,
        usuario: mapa['usuario'] as String,
        criadoEm: DateTime.parse(mapa['criado_em'] as String),
      );
}

class CaixaFechado {
  final int id;
  final String operador;
  final DateTime abertoEm;
  final DateTime? fechadoEm;
  final int esperadoCentavos;
  final int contadoCentavos;
  final int diferencaCentavos;
  final String? justificativa;

  const CaixaFechado({
    required this.id,
    required this.operador,
    required this.abertoEm,
    required this.fechadoEm,
    required this.esperadoCentavos,
    required this.contadoCentavos,
    required this.diferencaCentavos,
    required this.justificativa,
  });

  factory CaixaFechado.fromMap(Map<String, Object?> mapa) => CaixaFechado(
        id: mapa['id'] as int,
        operador: mapa['operador'] as String,
        abertoEm: DateTime.parse(mapa['aberto_em'] as String),
        fechadoEm: mapa['fechado_em'] == null
            ? null
            : DateTime.parse(mapa['fechado_em'] as String),
        esperadoCentavos: (mapa['valor_esperado_centavos'] as int?) ?? 0,
        contadoCentavos: (mapa['valor_contado_centavos'] as int?) ?? 0,
        diferencaCentavos: (mapa['diferenca_centavos'] as int?) ?? 0,
        justificativa: mapa['justificativa'] as String?,
      );
}

class CaixaRepo {
  Future<ResumoCaixa?> buscarAberto() async {
    final database = await AppDatabase.instance.db;
    final caixas = await database.rawQuery('''
      SELECT c.*, u.nome AS operador
      FROM caixas c
      JOIN usuarios u ON u.id = c.usuario_abertura_id
      WHERE c.status = 'aberto'
      ORDER BY c.aberto_em DESC
      LIMIT 1
    ''');
    if (caixas.isEmpty) return null;
    return _resumo(database, caixas.first);
  }

  Future<int> abrir({
    required int usuarioId,
    required int valorInicialCentavos,
  }) async {
    if (valorInicialCentavos < 0) {
      throw StateError('O fundo inicial não pode ser negativo.');
    }
    final database = await AppDatabase.instance.db;
    late int id;
    await database.transaction((txn) async {
      final abertos = await txn.query(
        'caixas',
        columns: ['id'],
        where: "status = 'aberto'",
        limit: 1,
      );
      if (abertos.isNotEmpty) throw StateError('Já existe um caixa aberto.');
      id = await txn.insert('caixas', {
        'usuario_abertura_id': usuarioId,
        'valor_inicial_centavos': valorInicialCentavos,
        'valor_esperado_centavos': valorInicialCentavos,
        'status': 'aberto',
        'aberto_em': DateTime.now().toIso8601String(),
      });
    });
    notificarMudanca();
    return id;
  }

  Future<void> registrarMovimento({
    required int caixaId,
    required int usuarioId,
    required String tipo,
    required int valorCentavos,
    required String descricao,
  }) async {
    if (!const ['entrada', 'saida', 'sangria'].contains(tipo)) {
      throw StateError('Tipo de movimentação inválido.');
    }
    if (valorCentavos <= 0) {
      throw StateError('O valor deve ser maior que zero.');
    }
    if (descricao.trim().isEmpty) {
      throw StateError('Informe a descrição da movimentação.');
    }
    final database = await AppDatabase.instance.db;
    await database.transaction((txn) async {
      await _validarAberto(txn, caixaId);
      await txn.insert('movimentos_caixa', {
        'caixa_id': caixaId,
        'usuario_id': usuarioId,
        'tipo': tipo,
        'valor_centavos': valorCentavos,
        'descricao': descricao.trim(),
        'criado_em': DateTime.now().toIso8601String(),
      });
    });
    notificarMudanca();
  }

  Future<void> fechar({
    required int caixaId,
    required int usuarioId,
    required int valorContadoCentavos,
    required String justificativa,
  }) async {
    if (valorContadoCentavos < 0) {
      throw StateError('O valor contado não pode ser negativo.');
    }
    final database = await AppDatabase.instance.db;
    await database.transaction((txn) async {
      final caixa = await _validarAberto(txn, caixaId);
      final resumo = await _resumo(txn, caixa);
      final esperado = resumo.esperadoCentavos;
      final diferenca = valorContadoCentavos - esperado;
      if (diferenca != 0 && justificativa.trim().isEmpty) {
        throw StateError('Informe a justificativa para a diferença do caixa.');
      }
      await txn.update(
        'caixas',
        {
          'usuario_fechamento_id': usuarioId,
          'valor_esperado_centavos': esperado,
          'valor_contado_centavos': valorContadoCentavos,
          'diferenca_centavos': diferenca,
          'status': 'fechado',
          'fechado_em': DateTime.now().toIso8601String(),
          'justificativa': diferenca == 0 ? null : justificativa.trim(),
        },
        where: 'id = ?',
        whereArgs: [caixaId],
      );
    });
    notificarMudanca();
  }

  Future<List<MovimentoCaixa>> listarMovimentos(int caixaId) async {
    final database = await AppDatabase.instance.db;
    final linhas = await database.rawQuery('''
      SELECT m.*, u.nome AS usuario
      FROM movimentos_caixa m
      JOIN usuarios u ON u.id = m.usuario_id
      WHERE m.caixa_id = ?
      ORDER BY m.criado_em DESC, m.id DESC
    ''', [caixaId]);
    return linhas.map(MovimentoCaixa.fromMap).toList();
  }

  Future<List<CaixaFechado>> listarFechados({int limite = 100}) async {
    final database = await AppDatabase.instance.db;
    final linhas = await database.rawQuery('''
      SELECT c.*, u.nome AS operador
      FROM caixas c
      JOIN usuarios u ON u.id = c.usuario_abertura_id
      WHERE c.status = 'fechado'
      ORDER BY c.fechado_em DESC, c.id DESC
      LIMIT ?
    ''', [limite]);
    return linhas.map(CaixaFechado.fromMap).toList();
  }

  Future<ResumoCaixa> _resumo(
      DatabaseExecutor executor, Map<String, Object?> caixa) async {
    final id = caixa['id'] as int;
    final pagamentos = await executor.rawQuery('''
      SELECT forma_pagamento, COALESCE(SUM(valor_centavos), 0) AS total
      FROM pagamentos
      WHERE caixa_id = ? AND status = 'confirmado'
      GROUP BY forma_pagamento
    ''', [id]);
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

    final movimentos = await executor.rawQuery('''
      SELECT tipo, COALESCE(SUM(valor_centavos), 0) AS total
      FROM movimentos_caixa
      WHERE caixa_id = ?
      GROUP BY tipo
    ''', [id]);
    final lancamentos = <String, int>{
      'entrada': 0,
      'saida': 0,
      'sangria': 0,
    };
    for (final movimento in movimentos) {
      lancamentos[movimento['tipo'] as String] =
          (movimento['total'] as num).toInt();
    }

    return ResumoCaixa(
      id: id,
      usuarioAberturaId: caixa['usuario_abertura_id'] as int,
      operador: caixa['operador'] as String? ?? '',
      abertoEm: DateTime.parse(caixa['aberto_em'] as String),
      valorInicialCentavos: caixa['valor_inicial_centavos'] as int,
      dinheiroCentavos: totais['dinheiro']!,
      pixCentavos: totais['pix']!,
      debitoCentavos: totais['debito']!,
      creditoCentavos: totais['credito']!,
      entradasCentavos: lancamentos['entrada']!,
      saidasCentavos: lancamentos['saida']!,
      sangriasCentavos: lancamentos['sangria']!,
    );
  }

  Future<Map<String, Object?>> _validarAberto(
      DatabaseExecutor executor, int caixaId) async {
    final linhas = await executor.rawQuery('''
      SELECT c.*, u.nome AS operador
      FROM caixas c
      JOIN usuarios u ON u.id = c.usuario_abertura_id
      WHERE c.id = ? AND c.status = 'aberto'
      LIMIT 1
    ''', [caixaId]);
    if (linhas.isEmpty) throw StateError('Caixa aberto não encontrado.');
    return linhas.first;
  }
}
