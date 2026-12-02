import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/data/database.dart';
import 'package:hotmix_mesa/data/pedido_repo.dart';
import 'package:hotmix_mesa/data/produto_repo.dart';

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

  test('busca por categoria e pode desativar e reativar sem excluir', () async {
    final repo = ProdutoRepo();
    final estoqueId = (await database.query(
      'estoque',
      where: 'nome = ?',
      whereArgs: ['Refrigerante'],
    ))
        .single['id'] as int;
    final produto = await repo.criar(
      nome: 'Suco fictício',
      categoria: 'Bebidas frias',
      precoCentavos: 1250,
      emoji: '',
      estoqueId: estoqueId,
      consumoPorUnidade: 0.25,
    );
    expect((await repo.listar(busca: 'frias')).single.nome, 'Suco fictício');
    expect((await repo.listar(busca: 'fictício')).single.id, produto.id);
    final vinculado = (await repo.listar(busca: 'Suco fictício')).single;
    expect(vinculado.estoqueId, estoqueId);
    expect(vinculado.consumoPorUnidade, 0.25);

    await repo.definirAtivo(produto.id, false);
    expect(
        (await repo.listar(ativo: true)).where((item) => item.id == produto.id),
        isEmpty);
    expect((await repo.listar(ativo: false)).single.id, produto.id);
    await repo.definirAtivo(produto.id, true);
    expect((await repo.listar(ativo: true)).length, 11);
  });

  test('rejeita preço negativo e nome vazio', () async {
    final repo = ProdutoRepo();
    await expectLater(
      repo.criar(
        nome: 'Inválido',
        categoria: 'Teste',
        precoCentavos: -1,
        emoji: '',
        estoqueId: null,
        consumoPorUnidade: 1,
      ),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      repo.criar(
        nome: ' ',
        categoria: 'Teste',
        precoCentavos: 0,
        emoji: '',
        estoqueId: null,
        consumoPorUnidade: 1,
      ),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      repo.criar(
        nome: 'Consumo inválido',
        categoria: 'Teste',
        precoCentavos: 0,
        emoji: '',
        estoqueId: null,
        consumoPorUnidade: 0,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('mantém produto ligado ao item do pedido sem permitir exclusão',
      () async {
    final repo = ProdutoRepo();
    final produto = await repo.criar(
      nome: 'Suco vinculado',
      categoria: 'Bebidas',
      precoCentavos: 1500,
      emoji: '',
      estoqueId: null,
      consumoPorUnidade: 1,
    );
    final pedidoId = await PedidoRepo().criar(usuarioId: 1);
    await PedidoRepo().adicionarItem(
      pedidoId: pedidoId,
      produtoId: produto.id,
    );

    await expectLater(
      database.delete(
        'produtos',
        where: 'id = ?',
        whereArgs: [produto.id],
      ),
      throwsA(isA<DatabaseException>()),
    );
    await repo.definirAtivo(produto.id, false);

    expect(await repo.listar(ativo: false), hasLength(1));
    expect(
      (await database.query(
        'itens_pedido',
        where: 'produto_id = ?',
        whereArgs: [produto.id],
      )),
      hasLength(1),
    );
  });
}
