import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/data/database.dart';
import 'package:hotmix_mesa/data/pedido_repo.dart';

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

  test('total é a soma dos itens e preço unitário fica congelado', () async {
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 1, quantidade: 2);
    expect((await repo.buscar(pedidoId))?.totalCentavos, 5600);

    await database.update('produtos', {'preco_centavos': 3100},
        where: 'id = ?', whereArgs: [1]);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 1);

    final pedido = await repo.buscar(pedidoId);
    final item = (await repo.itens(pedidoId)).single;
    expect(item.quantidade, 3);
    expect(item.precoUnitCentavos, 2800);
    expect(item.subtotalCentavos, 8400);
    expect(pedido?.subtotalCentavos, 8400);
    expect(pedido?.totalCentavos, 8400);
  });

  test('produto inativo e itens de pedido fechado não podem ser alterados',
      () async {
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);
    await database.update('produtos', {'ativo': 0},
        where: 'id = ?', whereArgs: [1]);
    await expectLater(
      repo.adicionarItem(pedidoId: pedidoId, produtoId: 1),
      throwsA(isA<StateError>()),
    );

    await database.update('produtos', {'ativo': 1},
        where: 'id = ?', whereArgs: [1]);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 1);
    await database.update('pedidos', {'status': 'concluido'},
        where: 'id = ?', whereArgs: [pedidoId]);
    await expectLater(
      repo.adicionarItem(pedidoId: pedidoId, produtoId: 1),
      throwsA(isA<StateError>()),
    );
  });

  test('transições de status e cancelamento respeitam o fluxo do pedido',
      () async {
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);
    expect((await repo.buscar(pedidoId))?.status, 'pendente');

    await repo.iniciarPreparo(pedidoId);
    expect((await repo.buscar(pedidoId))?.status, 'em_andamento');
    await expectLater(
      repo.iniciarPreparo(pedidoId),
      throwsA(isA<StateError>()),
    );

    await repo.cancelar(pedidoId);
    expect((await repo.buscar(pedidoId))?.status, 'cancelado');
    await expectLater(
      repo.cancelar(pedidoId),
      throwsA(isA<StateError>()),
    );

    final canceladoPendente = await repo.criar(usuarioId: 1);
    await repo.cancelar(canceladoPendente);
    expect((await repo.buscar(canceladoPendente))?.status, 'cancelado');
  });

  test('filtros de status e data selecionam os pedidos correspondentes',
      () async {
    final repo = PedidoRepo();
    final agora = DateTime.now();
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final ontem = hoje.subtract(const Duration(days: 1));

    final antigo = await repo.criar(usuarioId: 1);
    await database.update(
      'pedidos',
      {'criado_em': ontem.add(const Duration(hours: 12)).toIso8601String()},
      where: 'id = ?',
      whereArgs: [antigo],
    );
    await repo.cancelar(antigo);

    final pendenteHoje = await repo.criar(usuarioId: 1);
    final emAndamentoHoje = await repo.criar(usuarioId: 1);
    await repo.iniciarPreparo(emAndamentoHoje);

    final pedidosHoje = await repo.listar(inicio: hoje, fim: hoje);
    expect(pedidosHoje.map((pedido) => pedido.id),
        containsAll([pendenteHoje, emAndamentoHoje]));
    expect(pedidosHoje.map((pedido) => pedido.id), isNot(contains(antigo)));
    expect(
      (await repo.listar(status: 'em_andamento')).map((pedido) => pedido.id),
      [emAndamentoHoje],
    );
  });

  test('remover item recalcula subtotal e total', () async {
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 1);
    await repo.adicionarItem(pedidoId: pedidoId, produtoId: 2);
    expect((await repo.buscar(pedidoId))?.totalCentavos, 7600);

    final itemRemover =
        (await repo.itens(pedidoId)).firstWhere((item) => item.produtoId == 1);
    await repo.removerItem(pedidoId: pedidoId, itemId: itemRemover.id);

    final pedido = (await repo.buscar(pedidoId))!;
    expect(pedido.subtotalCentavos, 4800);
    expect(pedido.totalCentavos, 4800);
    expect((await repo.itens(pedidoId)).map((item) => item.produtoId), [2]);
  });

  test('descarta pedido pendente sem itens ou pagamentos', () async {
    final repo = PedidoRepo();
    final pedidoId = await repo.criar(usuarioId: 1);

    expect(await repo.descartarSeVazio(pedidoId), isTrue);
    expect(await repo.buscar(pedidoId), isNull);
  });

  test('não descarta pedido vazio com item, concluído ou cancelado', () async {
    final repo = PedidoRepo();
    final comItem = await repo.criar(usuarioId: 1);
    await repo.adicionarItem(pedidoId: comItem, produtoId: 1);
    expect(await repo.descartarSeVazio(comItem), isFalse);
    expect(await repo.buscar(comItem), isNotNull);

    final concluido = await repo.criar(usuarioId: 1);
    await database.update(
      'pedidos',
      {'status': 'concluido'},
      where: 'id = ?',
      whereArgs: [concluido],
    );
    expect(await repo.descartarSeVazio(concluido), isFalse);
    expect(await repo.buscar(concluido), isNotNull);

    final cancelado = await repo.criar(usuarioId: 1);
    await repo.cancelar(cancelado);
    expect(await repo.descartarSeVazio(cancelado), isFalse);
    expect(await repo.buscar(cancelado), isNotNull);
  });
}
