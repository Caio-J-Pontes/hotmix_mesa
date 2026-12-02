import 'package:sqflite/sqflite.dart';

import '../core/eventos.dart';
import 'database.dart';

/// 4.0 -> "4", 2.5 -> "2,50"
String fmtQtd(double q) => q % 1 == 0
    ? q.toInt().toString()
    : q.toStringAsFixed(2).replaceAll('.', ',');

class ItemEstoque {
  final int id;
  final String nome;
  final double quantidade;
  final double minimo;
  final String unidade;

  ItemEstoque({
    required this.id,
    required this.nome,
    required this.quantidade,
    required this.minimo,
    required this.unidade,
  });

  bool get baixo => quantidade < minimo;

  factory ItemEstoque.fromMap(Map<String, Object?> m) => ItemEstoque(
        id: m['id'] as int,
        nome: m['nome'] as String,
        quantidade: (m['quantidade'] as num).toDouble(),
        minimo: (m['minimo'] as num).toDouble(),
        unidade: m['unidade'] as String,
      );
}

class MovimentoEstoque {
  final int id;
  final String nomeItem;
  final String tipo; // entrada | saida
  final double quantidade;
  final String unidade;
  final DateTime criadoEm;
  final String usuario;
  final String motivo;

  MovimentoEstoque({
    required this.id,
    required this.nomeItem,
    required this.tipo,
    required this.quantidade,
    required this.unidade,
    required this.criadoEm,
    required this.usuario,
    required this.motivo,
  });
}

class EstoqueRepo {
  Future<List<ItemEstoque>> listar({
    String busca = '',
    bool apenasBaixo = false,
  }) async {
    final d = await AppDatabase.instance.db;
    final where = <String>[];
    final args = <Object>[];
    if (busca.trim().isNotEmpty) {
      where.add('nome LIKE ?');
      args.add('%${busca.trim()}%');
    }
    if (apenasBaixo) where.add('quantidade < minimo');
    final rows = await d.query(
      'estoque',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'nome COLLATE NOCASE',
    );
    return rows.map(ItemEstoque.fromMap).toList();
  }

  /// Entrada soma, saída subtrai. A transação externa notifica após o commit.
  Future<void> registrarMovimento({
    required int estoqueId,
    required String tipo,
    required double quantidade,
    required int usuarioId,
    required String motivo,
    int? pedidoId,
    Transaction? transaction,
  }) async {
    if (!quantidade.isFinite || quantidade <= 0) {
      throw StateError('A quantidade deve ser maior que zero.');
    }
    if (tipo != 'entrada' && tipo != 'saida') {
      throw StateError('Tipo de movimentação inválido.');
    }
    if (transaction != null) {
      await _aplicarMovimento(
        transaction,
        estoqueId: estoqueId,
        tipo: tipo,
        quantidade: quantidade,
        usuarioId: usuarioId,
        motivo: motivo,
        pedidoId: pedidoId,
      );
      return;
    }

    final database = await AppDatabase.instance.db;
    await database.transaction((txn) => _aplicarMovimento(
          txn,
          estoqueId: estoqueId,
          tipo: tipo,
          quantidade: quantidade,
          usuarioId: usuarioId,
          motivo: motivo,
          pedidoId: pedidoId,
        ));
    notificarMudanca();
  }

  Future<void> _aplicarMovimento(
    DatabaseExecutor executor, {
    required int estoqueId,
    required String tipo,
    required double quantidade,
    required int usuarioId,
    required String motivo,
    int? pedidoId,
  }) async {
    final rows = await executor.query(
      'estoque',
      where: 'id = ?',
      whereArgs: [estoqueId],
    );
    if (rows.isEmpty) throw StateError('Item não encontrado.');
    final atual = (rows.first['quantidade'] as num).toDouble();
    final novo = tipo == 'entrada' ? atual + quantidade : atual - quantidade;
    if (!novo.isFinite) {
      throw StateError('A quantidade informada é muito grande.');
    }
    if (novo < 0) {
      throw StateError(
          'Saída maior que o disponível (${fmtQtd(atual)} em estoque).');
    }
    await executor.update(
      'estoque',
      {'quantidade': novo},
      where: 'id = ?',
      whereArgs: [estoqueId],
    );
    await executor.insert('movimentos_estoque', {
      'estoque_id': estoqueId,
      'usuario_id': usuarioId,
      'pedido_id': pedidoId,
      'tipo': tipo,
      'quantidade': quantidade,
      'motivo': motivo.trim().isEmpty ? 'Ajuste manual' : motivo.trim(),
      'criado_em': DateTime.now().toIso8601String(),
    });
  }

  Future<void> criarItem({
    required String nome,
    required double quantidade,
    required double minimo,
    required String unidade,
  }) async {
    if (nome.trim().isEmpty) throw StateError('Informe o nome do item.');
    if (!quantidade.isFinite || quantidade < 0) {
      throw StateError('A quantidade deve ser maior ou igual a zero.');
    }
    if (!minimo.isFinite || minimo < 0) {
      throw StateError('O mínimo deve ser maior ou igual a zero.');
    }
    if (unidade.trim().isEmpty) throw StateError('Informe a unidade.');
    final d = await AppDatabase.instance.db;
    await d.insert('estoque', {
      'nome': nome.trim(),
      'quantidade': quantidade,
      'minimo': minimo,
      'unidade': unidade,
    });
    notificarMudanca();
  }

  Future<void> atualizarItem({
    required int id,
    required String nome,
    required double minimo,
    required String unidade,
  }) async {
    if (nome.trim().isEmpty) throw StateError('Informe o nome do item.');
    if (!minimo.isFinite || minimo < 0) {
      throw StateError('O mínimo deve ser maior ou igual a zero.');
    }
    if (unidade.trim().isEmpty) throw StateError('Informe a unidade.');
    final d = await AppDatabase.instance.db;
    final alterados = await d.update(
      'estoque',
      {
        'nome': nome.trim(),
        'minimo': minimo,
        'unidade': unidade.trim(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (alterados == 0) throw StateError('Item não encontrado.');
    notificarMudanca();
  }

  Future<double> disponibilidade(int estoqueId) async {
    final d = await AppDatabase.instance.db;
    final linhas = await d.query(
      'estoque',
      columns: ['quantidade'],
      where: 'id = ?',
      whereArgs: [estoqueId],
      limit: 1,
    );
    if (linhas.isEmpty) throw StateError('Item de estoque não encontrado.');
    return (linhas.first['quantidade'] as num).toDouble();
  }

  Future<List<MovimentoEstoque>> historico({int limite = 100}) async {
    final d = await AppDatabase.instance.db;
    final rows = await d.rawQuery('''
      SELECT m.id, m.tipo, m.quantidade, m.criado_em, m.motivo,
             e.nome, e.unidade, u.nome AS usuario
      FROM movimentos_estoque m
      JOIN estoque e ON e.id = m.estoque_id
      JOIN usuarios u ON u.id = m.usuario_id
      ORDER BY m.criado_em DESC, m.id DESC
      LIMIT ?
    ''', [limite]);
    return rows
        .map((r) => MovimentoEstoque(
              id: r['id'] as int,
              nomeItem: r['nome'] as String,
              tipo: r['tipo'] as String,
              quantidade: (r['quantidade'] as num).toDouble(),
              unidade: r['unidade'] as String,
              criadoEm: DateTime.parse(r['criado_em'] as String),
              usuario: r['usuario'] as String,
              motivo: r['motivo'] as String,
            ))
        .toList();
  }
}
