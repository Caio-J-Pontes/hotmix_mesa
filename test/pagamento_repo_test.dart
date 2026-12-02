import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/data/database.dart';
import 'package:hotmix_mesa/data/pedido_repo.dart';

Future<int> _abrirCaixa(Database database) => database.insert('caixas', {
      'usuario_abertura_id': 1,
      'valor_inicial_centavos': 10000,
      'status': 'aberto',
      'aberto_em': DateTime.now().toIso8601String(),
    });

void main() {
  setUpAll(sqfliteFfiInit);
  late Database database;

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 3,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) => AppDatabase.criarSchema(db, version),
      ),
    );
    AppDatabase.instance.definirBancoTeste(database);
  });

  tearDown(() async {
    await AppDatabase.instance.fechar();
  });

  test('finaliza uma vez, recebe total recalculado e baixa estoque uma vez',
      () async {
    await _abrirCaixa(database);
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 3, quantidade: 2);
    final produto = (await database.query(
      'produtos',
      columns: ['estoque_id'],
      where: 'id = ?',
      whereArgs: [3],
    ))
        .single;
    final estoqueId = produto['estoque_id'] as int;
    final saldo = (await database.query('estoque',
            columns: ['quantidade'], where: 'id = ?', whereArgs: [estoqueId]))
        .single['quantidade'] as double;
    await database.update(
      'pedidos',
      {'total_centavos': 1, 'subtotal_centavos': 1},
      where: 'id = ?',
      whereArgs: [pedidoId],
    );
    expect(await repo.totalDosItens(pedidoId), 1200);

    await repo.finalizarPedido(
      pedidoId: pedidoId,
      usuarioId: 1,
      perfil: 'gerente',
      formaPagamento: 'dinheiro',
    );
    expect((await repo.buscar(pedidoId))?.status, 'concluido');
    expect((await database.query('pagamentos')).single['valor_centavos'], 1200);
    expect((await database.query('pagamentos')).single['caixa_id'], 1);
    expect(
        (await database.query('estoque',
                columns: ['quantidade'],
                where: 'id = ?',
                whereArgs: [estoqueId]))
            .single['quantidade'],
        saldo - 2);

    await expectLater(
      repo.finalizarPedido(
        pedidoId: pedidoId,
        usuarioId: 1,
        perfil: 'gerente',
        formaPagamento: 'dinheiro',
      ),
      throwsA(isA<StateError>()),
    );
    expect(await database.query('movimentos_estoque'), hasLength(1));
    expect(await database.query('pagamentos'), hasLength(1));
  });

  test('falta de estoque aborta pagamento, pedido e movimentos', () async {
    await _abrirCaixa(database);
    final estoqueId = (await database.query(
      'produtos',
      columns: ['estoque_id'],
      where: 'id = ?',
      whereArgs: [3],
    ))
        .single['estoque_id'] as int;
    final aguaEstoqueId = (await database.query(
      'produtos',
      columns: ['estoque_id'],
      where: 'id = ?',
      whereArgs: [10],
    ))
        .single['estoque_id'] as int;
    final saldoSoda = (await database.query(
      'estoque',
      columns: ['quantidade'],
      where: 'id = ?',
      whereArgs: [estoqueId],
    ))
        .single['quantidade'];
    await database.update('estoque', {'quantidade': 0.0},
        where: 'id = ?', whereArgs: [aguaEstoqueId]);
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 3);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 10);
    await database.update(
      'pedidos',
      {'total_centavos': 1, 'subtotal_centavos': 1},
      where: 'id = ?',
      whereArgs: [pedidoId],
    );

    await expectLater(
      repo.finalizarPedido(
        pedidoId: pedidoId,
        usuarioId: 1,
        perfil: 'gerente',
        formaPagamento: 'pix',
      ),
      throwsA(isA<StateError>()),
    );
    final pedido = await repo.buscar(pedidoId);
    expect(pedido?.status, 'pendente');
    expect(pedido?.totalCentavos, 1);
    expect(await database.query('pagamentos'), isEmpty);
    expect(await database.query('movimentos_estoque'), isEmpty);
    expect(
        (await database.query('estoque',
                columns: ['quantidade'],
                where: 'id = ?',
                whereArgs: [estoqueId]))
            .single['quantidade'],
        saldoSoda);
    expect(
        (await database.query('estoque',
                columns: ['quantidade'],
                where: 'id = ?',
                whereArgs: [aguaEstoqueId]))
            .single['quantidade'],
        0);
  });

  test('sem caixa aberto não finaliza nem baixa estoque', () async {
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 3);

    await expectLater(
      repo.finalizarPedido(
        pedidoId: pedidoId,
        usuarioId: 1,
        perfil: 'gerente',
        formaPagamento: 'dinheiro',
      ),
      throwsA(isA<StateError>()),
    );
    expect((await repo.buscar(pedidoId))?.status, 'pendente');
    expect(await database.query('pagamentos'), isEmpty);
    expect(await database.query('movimentos_estoque'), isEmpty);
  });

  test('estorno repõe a baixa original após alterar o produto', () async {
    await _abrirCaixa(database);
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 3, quantidade: 2);
    final estoqueId = (await database.query(
      'produtos',
      columns: ['estoque_id'],
      where: 'id = ?',
      whereArgs: [3],
    ))
        .single['estoque_id'] as int;
    final saldoInicial = (await database.query(
      'estoque',
      columns: ['quantidade'],
      where: 'id = ?',
      whereArgs: [estoqueId],
    ))
        .single['quantidade'] as double;

    await repo.finalizarPedido(
      pedidoId: pedidoId,
      usuarioId: 1,
      perfil: 'gerente',
      formaPagamento: 'pix',
    );
    await database.update(
      'produtos',
      {'consumo_por_unidade': 5.0, 'estoque_id': null},
      where: 'id = ?',
      whereArgs: [3],
    );

    await repo.estornarPedido(
      pedidoId: pedidoId,
      usuarioId: 1,
      perfil: 'gerente',
    );

    final saldoFinal = (await database.query(
      'estoque',
      columns: ['quantidade'],
      where: 'id = ?',
      whereArgs: [estoqueId],
    ))
        .single['quantidade'];
    expect(saldoFinal, saldoInicial);
    final movimentos = await database.query(
      'movimentos_estoque',
      where: 'pedido_id = ?',
      whereArgs: [pedidoId],
      orderBy: 'id',
    );
    expect(movimentos, hasLength(2));
    expect(
        movimentos.map((movimento) => movimento['tipo']), ['saida', 'entrada']);
    expect(movimentos.map((movimento) => movimento['quantidade']), [2.0, 2.0]);
  });

  test('estorno não movimenta estoque vinculado depois da venda', () async {
    await _abrirCaixa(database);
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 1);
    final estoqueId = (await database.query(
      'estoque',
      columns: ['id'],
      where: 'nome = ?',
      whereArgs: ['Refrigerante'],
    ))
        .single['id'] as int;
    final saldoInicial = (await database.query(
      'estoque',
      columns: ['quantidade'],
      where: 'id = ?',
      whereArgs: [estoqueId],
    ))
        .single['quantidade'];

    await repo.finalizarPedido(
      pedidoId: pedidoId,
      usuarioId: 1,
      perfil: 'gerente',
      formaPagamento: 'dinheiro',
    );
    await database.update(
      'produtos',
      {'estoque_id': estoqueId},
      where: 'id = ?',
      whereArgs: [1],
    );

    await repo.estornarPedido(
      pedidoId: pedidoId,
      usuarioId: 1,
      perfil: 'gerente',
    );

    final saldoFinal = (await database.query(
      'estoque',
      columns: ['quantidade'],
      where: 'id = ?',
      whereArgs: [estoqueId],
    ))
        .single['quantidade'];
    expect(saldoFinal, saldoInicial);
    expect(
      await database.query(
        'movimentos_estoque',
        where: 'pedido_id = ?',
        whereArgs: [pedidoId],
      ),
      isEmpty,
    );
  });

  test('garcom nao pode confirmar pagamento', () async {
    await _abrirCaixa(database);
    final pedidoId = await PedidoRepo().criar(usuarioId: 1);
    await PedidoRepo().adicionarItem(pedidoId: pedidoId, produtoId: 1);

    await expectLater(
      PedidoRepo().finalizarPedido(
        pedidoId: pedidoId,
        usuarioId: 1,
        perfil: 'garcom',
        formaPagamento: 'dinheiro',
      ),
      throwsA(isA<StateError>()),
    );
    expect((await PedidoRepo().buscar(pedidoId))?.status, 'pendente');
    expect(await database.query('pagamentos'), isEmpty);
  });

  test('cancelamento não paga nem baixa e estorno devolve estoque', () async {
    final repo = PedidoRepo();
    final cancelado = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: cancelado, produtoId: 3);
    await repo.cancelar(cancelado);
    expect(await database.query('pagamentos'), isEmpty);
    expect(await database.query('movimentos_estoque'), isEmpty);

    await _abrirCaixa(database);
    final pedidoId = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 3, quantidade: 2);
    final estoqueId = (await database.query(
      'produtos',
      columns: ['estoque_id'],
      where: 'id = ?',
      whereArgs: [3],
    ))
        .single['estoque_id'] as int;
    final saldoInicial = (await database.query('estoque',
            columns: ['quantidade'], where: 'id = ?', whereArgs: [estoqueId]))
        .single['quantidade'] as double;
    await repo.finalizarPedido(
      pedidoId: pedidoId,
      usuarioId: 1,
      perfil: 'gerente',
      formaPagamento: 'pix',
    );
    await expectLater(
      repo.estornarPedido(pedidoId: pedidoId, usuarioId: 2, perfil: 'caixa'),
      throwsA(isA<StateError>()),
    );
    await database.update(
      'caixas',
      {'status': 'fechado'},
      where: 'id = ?',
      whereArgs: [1],
    );
    expect(await repo.podeEstornarPedido(pedidoId), isFalse);
    await expectLater(
      repo.estornarPedido(
        pedidoId: pedidoId,
        usuarioId: 1,
        perfil: 'gerente',
      ),
      throwsA(isA<StateError>()),
    );
    expect((await repo.buscar(pedidoId))?.status, 'concluido');
    expect((await database.query('pagamentos')).single['status'], 'confirmado');
    expect(await database.query('movimentos_estoque'), hasLength(1));

    await database.update(
      'caixas',
      {'status': 'aberto'},
      where: 'id = ?',
      whereArgs: [1],
    );
    expect(await repo.podeEstornarPedido(pedidoId), isTrue);
    await repo.estornarPedido(
        pedidoId: pedidoId, usuarioId: 1, perfil: 'gerente');

    expect((await repo.buscar(pedidoId))?.status, 'cancelado');
    expect((await database.query('pagamentos')).single['status'], 'estornado');
    expect(await database.query('pagamentos', where: "status = 'confirmado'"),
        isEmpty);
    expect(
        (await database.query('estoque',
                columns: ['quantidade'],
                where: 'id = ?',
                whereArgs: [estoqueId]))
            .single['quantidade'],
        saldoInicial);
    expect(await database.query('movimentos_estoque'), hasLength(2));
  });
}
