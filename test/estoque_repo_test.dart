import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/data/database.dart';
import 'package:hotmix_mesa/data/estoque_repo.dart';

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

  test('movimentação registra operador e motivo, sem permitir saldo negativo',
      () async {
    final repo = EstoqueRepo();
    final itens = await repo.listar();
    final item = itens.first;
    final saldo = item.quantidade;

    await repo.registrarMovimento(
      estoqueId: item.id,
      tipo: 'saida',
      quantidade: 1,
      usuarioId: 1,
      motivo: 'Ajuste de teste',
    );
    expect(await repo.disponibilidade(item.id), saldo - 1);
    final movimento = (await repo.historico()).first;
    expect(movimento.usuario, 'Marina Lima');
    expect(movimento.motivo, 'Ajuste de teste');

    await expectLater(
      repo.registrarMovimento(
        estoqueId: item.id,
        tipo: 'saida',
        quantidade: saldo,
        usuarioId: 1,
        motivo: 'Saída inválida',
      ),
      throwsA(isA<StateError>()),
    );
    expect(await repo.disponibilidade(item.id), saldo - 1);
  });

  test('edita dados básicos sem alterar quantidade', () async {
    final repo = EstoqueRepo();
    final item = (await repo.listar()).first;
    await repo.atualizarItem(
      id: item.id,
      nome: 'Item renomeado',
      minimo: 3.5,
      unidade: 'kg',
    );

    final atualizado = await repo.listar(busca: 'Item renomeado');
    expect(atualizado.single.quantidade, item.quantidade);
    expect(atualizado.single.minimo, 3.5);
    expect(atualizado.single.unidade, 'kg');
  });

  test('movimento usa a transação externa e acompanha seu rollback', () async {
    final repo = EstoqueRepo();
    final item = (await repo.listar()).first;
    final saldo = item.quantidade;

    await expectLater(
      database.transaction((txn) async {
        await repo.registrarMovimento(
          estoqueId: item.id,
          tipo: 'saida',
          quantidade: 1,
          usuarioId: 1,
          motivo: 'Operação cancelada',
          transaction: txn,
        );
        throw StateError('Rollback de teste.');
      }),
      throwsA(isA<StateError>()),
    );

    expect(await repo.disponibilidade(item.id), saldo);
    expect(await repo.historico(), isEmpty);
  });
}
