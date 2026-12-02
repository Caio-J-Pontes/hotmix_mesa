import 'package:sqflite/sqflite.dart';

import '../core/eventos.dart';
import '../core/permissoes.dart';
import 'database.dart';
import 'estoque_repo.dart';

class Pedido {
  final int id;
  final int usuarioId;
  final String usuario;
  final String status;
  final int subtotalCentavos;
  final int totalCentavos;
  final DateTime criadoEm;
  final int quantidadeItens;

  const Pedido({
    required this.id,
    required this.usuarioId,
    required this.usuario,
    required this.status,
    required this.subtotalCentavos,
    required this.totalCentavos,
    required this.criadoEm,
    required this.quantidadeItens,
  });

  factory Pedido.fromMap(Map<String, Object?> mapa) => Pedido(
        id: mapa['id'] as int,
        usuarioId: mapa['usuario_id'] as int,
        usuario: mapa['usuario'] as String? ?? '',
        status: mapa['status'] as String,
        subtotalCentavos: mapa['subtotal_centavos'] as int,
        totalCentavos: mapa['total_centavos'] as int,
        criadoEm: DateTime.parse(mapa['criado_em'] as String),
        quantidadeItens: mapa['quantidade_itens'] as int? ?? 0,
      );
}

class ItemPedido {
  final int id;
  final int pedidoId;
  final int produtoId;
  final String produto;
  final String? emoji;
  final double quantidade;
  final int precoUnitCentavos;
  final int subtotalCentavos;
  final int? estoqueId;
  final double consumoPorUnidade;

  const ItemPedido({
    required this.id,
    required this.pedidoId,
    required this.produtoId,
    required this.produto,
    required this.emoji,
    required this.quantidade,
    required this.precoUnitCentavos,
    required this.subtotalCentavos,
    required this.estoqueId,
    required this.consumoPorUnidade,
  });

  factory ItemPedido.fromMap(Map<String, Object?> mapa) => ItemPedido(
        id: mapa['id'] as int,
        pedidoId: mapa['pedido_id'] as int,
        produtoId: mapa['produto_id'] as int,
        produto: mapa['produto'] as String,
        emoji: mapa['emoji'] as String?,
        quantidade: (mapa['quantidade'] as num).toDouble(),
        precoUnitCentavos: mapa['preco_unit_centavos'] as int,
        subtotalCentavos: mapa['subtotal_centavos'] as int,
        estoqueId: mapa['estoque_id'] as int?,
        consumoPorUnidade: (mapa['consumo_por_unidade'] as num).toDouble(),
      );
}

class PedidoRepo {
  Future<int> criar({required int usuarioId}) async {
    final database = await AppDatabase.instance.db;
    final id = await database.insert('pedidos', {
      'usuario_id': usuarioId,
      'status': 'pendente',
      'subtotal_centavos': 0,
      'total_centavos': 0,
      'criado_em': DateTime.now().toIso8601String(),
    });
    notificarMudanca();
    return id;
  }

  Future<bool> descartarSeVazio(int pedidoId) async {
    final database = await AppDatabase.instance.db;
    var descartado = false;
    await database.transaction((txn) async {
      final pedidos = await txn.rawQuery('''
        SELECT 1
        FROM pedidos p
        WHERE p.id = ? AND p.status = 'pendente'
          AND NOT EXISTS (
            SELECT 1 FROM itens_pedido i WHERE i.pedido_id = p.id
          )
          AND NOT EXISTS (
            SELECT 1 FROM pagamentos pg WHERE pg.pedido_id = p.id
          )
        LIMIT 1
      ''', [pedidoId]);
      if (pedidos.isEmpty) return;
      descartado = await txn.delete(
            'pedidos',
            where: "id = ? AND status = 'pendente'",
            whereArgs: [pedidoId],
          ) >
          0;
    });
    if (descartado) notificarMudanca();
    return descartado;
  }

  Future<List<Pedido>> listar({
    String? status,
    DateTime? inicio,
    DateTime? fim,
  }) async {
    final database = await AppDatabase.instance.db;
    final filtros = <String>[];
    final argumentos = <Object>[];
    if (status != null) {
      filtros.add('p.status = ?');
      argumentos.add(status);
    }
    if (inicio != null) {
      filtros.add('p.criado_em >= ?');
      argumentos.add(inicio.toIso8601String());
    }
    if (fim != null) {
      final limite = DateTime(fim.year, fim.month, fim.day + 1);
      filtros.add('p.criado_em < ?');
      argumentos.add(limite.toIso8601String());
    }
    final linhas = await database.rawQuery('''
      SELECT p.*, u.nome AS usuario, COUNT(i.id) AS quantidade_itens
      FROM pedidos p
      JOIN usuarios u ON u.id = p.usuario_id
      LEFT JOIN itens_pedido i ON i.pedido_id = p.id
      ${filtros.isEmpty ? '' : 'WHERE ${filtros.join(' AND ')}'}
      GROUP BY p.id
      ORDER BY p.criado_em DESC, p.id DESC
    ''', argumentos);
    return linhas.map(Pedido.fromMap).toList();
  }

  Future<Pedido?> buscar(int id) async {
    final database = await AppDatabase.instance.db;
    final linhas = await database.rawQuery('''
      SELECT p.*, u.nome AS usuario, COUNT(i.id) AS quantidade_itens
      FROM pedidos p
      JOIN usuarios u ON u.id = p.usuario_id
      LEFT JOIN itens_pedido i ON i.pedido_id = p.id
      WHERE p.id = ?
      GROUP BY p.id
      LIMIT 1
    ''', [id]);
    return linhas.isEmpty ? null : Pedido.fromMap(linhas.first);
  }

  Future<List<ItemPedido>> itens(int pedidoId) async {
    final database = await AppDatabase.instance.db;
    final linhas = await database.rawQuery('''
      SELECT i.*, p.nome AS produto, p.emoji, p.estoque_id,
             p.consumo_por_unidade
      FROM itens_pedido i
      JOIN produtos p ON p.id = i.produto_id
      WHERE i.pedido_id = ?
      ORDER BY i.id
    ''', [pedidoId]);
    return linhas.map(ItemPedido.fromMap).toList();
  }

  Future<int?> totalDosItens(int pedidoId) async {
    final database = await AppDatabase.instance.db;
    final linhas = await database.rawQuery('''
      SELECT COALESCE(SUM(i.subtotal_centavos), 0) AS total
      FROM pedidos p
      LEFT JOIN itens_pedido i ON i.pedido_id = p.id
      WHERE p.id = ?
      GROUP BY p.id
    ''', [pedidoId]);
    if (linhas.isEmpty) return null;
    return (linhas.single['total'] as num).toInt();
  }

  Future<bool> podeEstornarPedido(int pedidoId) async {
    final database = await AppDatabase.instance.db;
    final linhas = await database.rawQuery('''
      SELECT 1
      FROM pedidos p
      JOIN pagamentos pg ON pg.pedido_id = p.id
      JOIN caixas c ON c.id = pg.caixa_id
      WHERE p.id = ?
        AND p.status = 'concluido'
        AND pg.status = 'confirmado'
        AND c.status = 'aberto'
      LIMIT 1
    ''', [pedidoId]);
    return linhas.isNotEmpty;
  }

  Future<void> adicionarItem({
    required int pedidoId,
    required int produtoId,
    double quantidade = 1,
  }) async {
    if (!quantidade.isFinite || quantidade <= 0) {
      throw StateError('A quantidade deve ser maior que zero.');
    }
    final database = await AppDatabase.instance.db;
    await database.transaction((txn) async {
      await _validarEditavel(txn, pedidoId);
      final produtos = await txn.query('produtos',
          where: 'id = ? AND ativo = 1', whereArgs: [produtoId], limit: 1);
      if (produtos.isEmpty) throw StateError('Produto ativo não encontrado.');
      final produto = produtos.first;
      final unitario = produto['preco_centavos'] as int;
      final existentes = await txn.query(
        'itens_pedido',
        where: 'pedido_id = ? AND produto_id = ?',
        whereArgs: [pedidoId, produtoId],
        limit: 1,
      );
      if (existentes.isEmpty) {
        await txn.insert('itens_pedido', {
          'pedido_id': pedidoId,
          'produto_id': produtoId,
          'quantidade': quantidade,
          'preco_unit_centavos': unitario,
          'subtotal_centavos': (quantidade * unitario).round(),
        });
      } else {
        final item = existentes.first;
        final novaQuantidade =
            (item['quantidade'] as num).toDouble() + quantidade;
        final precoCongelado = item['preco_unit_centavos'] as int;
        await txn.update(
          'itens_pedido',
          {
            'quantidade': novaQuantidade,
            'subtotal_centavos': (novaQuantidade * precoCongelado).round(),
          },
          where: 'id = ?',
          whereArgs: [item['id']],
        );
      }
      await _recalcularTotal(txn, pedidoId);
    });
    notificarMudanca();
  }

  Future<void> definirQuantidade({
    required int pedidoId,
    required int itemId,
    required double quantidade,
  }) async {
    if (!quantidade.isFinite || quantidade <= 0) {
      throw StateError('A quantidade deve ser maior que zero.');
    }
    final database = await AppDatabase.instance.db;
    await database.transaction((txn) async {
      await _validarEditavel(txn, pedidoId);
      final itens = await txn.query(
        'itens_pedido',
        where: 'id = ? AND pedido_id = ?',
        whereArgs: [itemId, pedidoId],
        limit: 1,
      );
      if (itens.isEmpty) throw StateError('Item do pedido não encontrado.');
      final preco = itens.first['preco_unit_centavos'] as int;
      await txn.update(
        'itens_pedido',
        {
          'quantidade': quantidade,
          'subtotal_centavos': (quantidade * preco).round(),
        },
        where: 'id = ?',
        whereArgs: [itemId],
      );
      await _recalcularTotal(txn, pedidoId);
    });
    notificarMudanca();
  }

  Future<void> removerItem({
    required int pedidoId,
    required int itemId,
  }) async {
    final database = await AppDatabase.instance.db;
    await database.transaction((txn) async {
      await _validarEditavel(txn, pedidoId);
      final removidos = await txn.delete(
        'itens_pedido',
        where: 'id = ? AND pedido_id = ?',
        whereArgs: [itemId, pedidoId],
      );
      if (removidos == 0) throw StateError('Item do pedido não encontrado.');
      await _recalcularTotal(txn, pedidoId);
    });
    notificarMudanca();
  }

  Future<void> iniciarPreparo(int pedidoId) async {
    final database = await AppDatabase.instance.db;
    final alterados = await database.update(
      'pedidos',
      {'status': 'em_andamento'},
      where: "id = ? AND status = 'pendente'",
      whereArgs: [pedidoId],
    );
    if (alterados == 0) {
      throw StateError('Somente pedidos pendentes podem iniciar o preparo.');
    }
    notificarMudanca();
  }

  Future<void> cancelar(int pedidoId) async {
    final database = await AppDatabase.instance.db;
    await database.transaction((txn) async {
      final pedidos = await txn.query(
        'pedidos',
        columns: ['status'],
        where: 'id = ?',
        whereArgs: [pedidoId],
        limit: 1,
      );
      if (pedidos.isEmpty) throw StateError('Pedido não encontrado.');
      final status = pedidos.first['status'];
      if (status != 'pendente' && status != 'em_andamento') {
        throw StateError('Somente pedidos em preparo podem ser cancelados.');
      }
      await txn.update(
        'pedidos',
        {
          'status': 'cancelado',
          'cancelado_em': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [pedidoId],
      );
    });
    notificarMudanca();
  }

  Future<void> finalizarPedido({
    required int pedidoId,
    required int usuarioId,
    required String perfil,
    required String formaPagamento,
  }) async {
    if (!podeAcessar(perfil, Recurso.pagamento)) {
      throw StateError('Seu perfil não pode confirmar pagamentos.');
    }
    if (!const ['dinheiro', 'pix', 'debito', 'credito']
        .contains(formaPagamento)) {
      throw StateError('Forma de pagamento inválida.');
    }

    final database = await AppDatabase.instance.db;
    final estoqueRepo = EstoqueRepo();
    await database.transaction((txn) async {
      final pedidos = await txn.query(
        'pedidos',
        where: 'id = ?',
        whereArgs: [pedidoId],
        limit: 1,
      );
      if (pedidos.isEmpty) throw StateError('Pedido não encontrado.');
      final status = pedidos.first['status'];
      if (status != 'pendente' && status != 'em_andamento') {
        throw StateError('Somente pedidos em aberto podem ser finalizados.');
      }

      final itens = await txn.rawQuery('''
        SELECT i.id, i.quantidade, p.nome, p.estoque_id,
               p.consumo_por_unidade
        FROM itens_pedido i
        JOIN produtos p ON p.id = i.produto_id
        WHERE i.pedido_id = ?
        ORDER BY i.id
      ''', [pedidoId]);
      if (itens.isEmpty) {
        throw StateError('Pedido sem itens não pode ser pago.');
      }

      final caixas = await txn.query(
        'caixas',
        where: "status = 'aberto'",
        orderBy: 'aberto_em DESC',
        limit: 1,
      );
      if (caixas.isEmpty) throw StateError('Não existe caixa aberto.');
      final caixa = caixas.first;

      await _recalcularTotal(txn, pedidoId);
      final totais = await txn.query(
        'pedidos',
        columns: ['total_centavos'],
        where: 'id = ?',
        whereArgs: [pedidoId],
        limit: 1,
      );
      final total = totais.single['total_centavos'] as int;
      if (total <= 0) {
        throw StateError('O total do pedido deve ser maior que zero.');
      }

      for (final item in itens) {
        final estoqueId = item['estoque_id'] as int?;
        if (estoqueId == null) continue;
        final consumo = (item['consumo_por_unidade'] as num).toDouble();
        final quantidade = (item['quantidade'] as num).toDouble() * consumo;
        if (!quantidade.isFinite || quantidade <= 0) {
          throw StateError('Quantidade inválida para ${item['nome']}.');
        }
        final estoques = await txn.query(
          'estoque',
          where: 'id = ?',
          whereArgs: [estoqueId],
          limit: 1,
        );
        if (estoques.isEmpty) {
          throw StateError('Estoque vinculado a ${item['nome']} não existe.');
        }
        final disponivel = (estoques.first['quantidade'] as num).toDouble();
        if (disponivel < quantidade) {
          throw StateError(
              'Estoque insuficiente para ${item['nome']}: disponível ${disponivel.toStringAsFixed(2)}.');
        }
        await estoqueRepo.registrarMovimento(
          estoqueId: estoqueId,
          tipo: 'saida',
          quantidade: quantidade,
          usuarioId: usuarioId,
          motivo: 'Pedido #$pedidoId',
          pedidoId: pedidoId,
          transaction: txn,
        );
      }

      final agora = DateTime.now().toIso8601String();
      await txn.insert('pagamentos', {
        'pedido_id': pedidoId,
        'usuario_id': usuarioId,
        'caixa_id': caixa['id'],
        'forma_pagamento': formaPagamento,
        'valor_centavos': total,
        'status': 'confirmado',
        'pago_em': agora,
      });
      await txn.update(
        'pedidos',
        {
          'status': 'concluido',
          'subtotal_centavos': total,
          'total_centavos': total,
          'concluido_em': agora,
        },
        where: 'id = ?',
        whereArgs: [pedidoId],
      );
    });
    notificarMudanca();
  }

  Future<void> estornarPedido({
    required int pedidoId,
    required int usuarioId,
    required String perfil,
  }) async {
    if (!podeAcessar(perfil, Recurso.estorno)) {
      throw StateError('Somente gerente pode estornar um pedido.');
    }

    final database = await AppDatabase.instance.db;
    final estoqueRepo = EstoqueRepo();
    await database.transaction((txn) async {
      final pedidos = await txn.query(
        'pedidos',
        where: "id = ? AND status = 'concluido'",
        whereArgs: [pedidoId],
        limit: 1,
      );
      if (pedidos.isEmpty) {
        throw StateError('Somente pedidos concluídos podem ser estornados.');
      }
      final pagamentos = await txn.query(
        'pagamentos',
        where: "pedido_id = ? AND status = 'confirmado'",
        whereArgs: [pedidoId],
        limit: 1,
      );
      if (pagamentos.isEmpty) {
        throw StateError('Pagamento confirmado não encontrado.');
      }
      final pagamento = pagamentos.first;
      final caixas = await txn.query(
        'caixas',
        where: "id = ? AND status = 'aberto'",
        whereArgs: [pagamento['caixa_id']],
        limit: 1,
      );
      if (caixas.isEmpty) {
        throw StateError('O caixa do pagamento já está fechado.');
      }

      final baixasEstoque = await txn.rawQuery('''
        SELECT estoque_id, SUM(quantidade) AS qtd
        FROM movimentos_estoque
        WHERE pedido_id = ? AND tipo = 'saida'
        GROUP BY estoque_id
      ''', [pedidoId]);
      for (final baixa in baixasEstoque) {
        await estoqueRepo.registrarMovimento(
          estoqueId: baixa['estoque_id'] as int,
          tipo: 'entrada',
          quantidade: (baixa['qtd'] as num).toDouble(),
          usuarioId: usuarioId,
          motivo: 'Estorno pedido #$pedidoId',
          pedidoId: pedidoId,
          transaction: txn,
        );
      }

      await txn.update(
        'pagamentos',
        {'status': 'estornado'},
        where: 'id = ?',
        whereArgs: [pagamento['id']],
      );
      await txn.update(
        'pedidos',
        {
          'status': 'cancelado',
          'cancelado_em': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [pedidoId],
      );
    });
    notificarMudanca();
  }

  Future<void> recalcularTotal(DatabaseExecutor executor, int pedidoId) =>
      _recalcularTotal(executor, pedidoId);

  Future<void> validarEditavel(DatabaseExecutor executor, int pedidoId) =>
      _validarEditavel(executor, pedidoId);

  Future<void> _recalcularTotal(DatabaseExecutor executor, int pedidoId) async {
    final itens = await executor.query(
      'itens_pedido',
      columns: ['subtotal_centavos'],
      where: 'pedido_id = ?',
      whereArgs: [pedidoId],
    );
    final total = itens.fold<int>(
        0, (soma, item) => soma + (item['subtotal_centavos'] as int));
    await executor.update(
      'pedidos',
      {'subtotal_centavos': total, 'total_centavos': total},
      where: 'id = ?',
      whereArgs: [pedidoId],
    );
  }

  Future<void> _validarEditavel(DatabaseExecutor executor, int pedidoId) async {
    final pedidos = await executor.query(
      'pedidos',
      columns: ['status'],
      where: 'id = ?',
      whereArgs: [pedidoId],
      limit: 1,
    );
    if (pedidos.isEmpty) throw StateError('Pedido não encontrado.');
    final status = pedidos.first['status'];
    if (status != 'pendente' && status != 'em_andamento') {
      throw StateError('Os itens não podem ser alterados neste pedido.');
    }
  }
}
