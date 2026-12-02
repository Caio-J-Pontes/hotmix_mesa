import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/data/caixa_repo.dart';
import 'package:hotmix_mesa/data/database.dart';
import 'package:hotmix_mesa/data/pagamento_repo.dart';
import 'package:hotmix_mesa/data/pedido_repo.dart';
import 'package:hotmix_mesa/data/resumo_repo.dart';
import 'package:hotmix_mesa/data/usuario_repo.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  late Database database;

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) => AppDatabase.criarSchema(db, version),
      ),
    );
    AppDatabase.instance.definirBancoTeste(database);
  });

  tearDown(() async {
    await AppDatabase.instance.fechar();
  });

  test('ponta a ponta: login, pedido, pagamento, dashboard e fechamento',
      () async {
    final usuario = await UsuarioRepo().autenticar('gerente', 'hotmix123');
    expect(usuario, isNotNull);

    final caixa = CaixaRepo();
    await caixa.abrir(usuarioId: usuario!.id, valorInicialCentavos: 10000);
    final estoques = <int, double>{};
    final consumoPorEstoque = <int, double>{};
    for (final produto in [(3, 2.0), (10, 1.0)]) {
      final estoqueId = (await database.query(
        'produtos',
        columns: ['estoque_id'],
        where: 'id = ?',
        whereArgs: [produto.$1],
      ))
          .single['estoque_id'] as int;
      estoques[estoqueId] = (await database.query(
        'estoque',
        columns: ['quantidade'],
        where: 'id = ?',
        whereArgs: [estoqueId],
      ))
          .single['quantidade'] as double;
      consumoPorEstoque[estoqueId] = produto.$2;
    }

    final pedidos = PedidoRepo();
    final pedidoId = await pedidos.criar(usuarioId: usuario.id);
    await pedidos.adicionarItem(
        pedidoId: pedidoId, produtoId: 3, quantidade: 2);
    await pedidos.adicionarItem(pedidoId: pedidoId, produtoId: 10);
    final pedidoAntesPagamento = await pedidos.buscar(pedidoId);
    expect(pedidoAntesPagamento?.quantidadeItens, 2);
    expect(pedidoAntesPagamento?.totalCentavos, 1700);

    await PagamentoRepo().finalizarPedido(
      pedidoId: pedidoId,
      usuarioId: usuario.id,
      perfil: usuario.perfil,
      formaPagamento: 'dinheiro',
    );
    for (final entrada in estoques.entries) {
      final saldo = (await database.query(
        'estoque',
        columns: ['quantidade'],
        where: 'id = ?',
        whereArgs: [entrada.key],
      ))
          .single['quantidade'];
      expect(saldo, entrada.value - consumoPorEstoque[entrada.key]!);
    }
    expect(await database.query('movimentos_estoque'), hasLength(2));
    expect((await database.query('pagamentos')).single['valor_centavos'], 1700);

    await expectLater(
      PagamentoRepo().finalizarPedido(
        pedidoId: pedidoId,
        usuarioId: usuario.id,
        perfil: usuario.perfil,
        formaPagamento: 'dinheiro',
      ),
      throwsA(isA<StateError>()),
    );
    expect(await database.query('movimentos_estoque'), hasLength(2));
    expect(await database.query('pagamentos'), hasLength(1));
    for (final entrada in estoques.entries) {
      expect(
        (await database.query(
          'estoque',
          columns: ['quantidade'],
          where: 'id = ?',
          whereArgs: [entrada.key],
        ))
            .single['quantidade'],
        entrada.value - consumoPorEstoque[entrada.key]!,
      );
    }

    final dashboard = await ResumoRepo().carregar();
    expect(dashboard.vendasHojeCentavos, 1700);
    expect(dashboard.pedidosHoje, 1);
    expect(dashboard.caixaAberto, isTrue);
    expect(dashboard.operadorCaixa, 'Marina Lima');
    expect(dashboard.estoqueBaixo, greaterThan(0));
    expect(dashboard.alertaEstoque, isNotNull);

    await caixa.registrarMovimento(
      caixaId: 1,
      usuarioId: usuario.id,
      tipo: 'sangria',
      valorCentavos: 500,
      descricao: 'Retirada para teste integrado',
    );
    expect((await caixa.buscarAberto())?.esperadoCentavos, 11200);
    await caixa.fechar(
      caixaId: 1,
      usuarioId: usuario.id,
      valorContadoCentavos: 11100,
      justificativa: 'Diferença de teste ponta a ponta',
    );
    expect(await caixa.buscarAberto(), isNull);
    final fechamento = (await caixa.listarFechados()).single;
    expect(fechamento.esperadoCentavos, 11200);
    expect(fechamento.contadoCentavos, 11100);
    expect(fechamento.diferencaCentavos, -100);
  });

  test('esperado separa dinheiro de Pix e soma movimentos manuais', () async {
    final repo = CaixaRepo();
    await repo.abrir(usuarioId: 1, valorInicialCentavos: 10000);
    await expectLater(
      repo.abrir(usuarioId: 2, valorInicialCentavos: 0),
      throwsA(isA<StateError>()),
    );

    final pedidoRepo = PedidoRepo();
    final dinheiro = await pedidoRepo.criar(usuarioId: 1);
    await pedidoRepo.adicionarItem(pedidoId: dinheiro, produtoId: 1);
    await PagamentoRepo().finalizarPedido(
      pedidoId: dinheiro,
      usuarioId: 1,
      perfil: 'gerente',
      formaPagamento: 'dinheiro',
    );
    final pix = await pedidoRepo.criar(usuarioId: 1);
    await pedidoRepo.adicionarItem(pedidoId: pix, produtoId: 2);
    await PagamentoRepo().finalizarPedido(
      pedidoId: pix,
      usuarioId: 1,
      perfil: 'gerente',
      formaPagamento: 'pix',
    );
    for (final pagamento in [(4, 'debito'), (6, 'credito')]) {
      final pedido = await pedidoRepo.criar(usuarioId: 1);
      await pedidoRepo.adicionarItem(pedidoId: pedido, produtoId: pagamento.$1);
      await PagamentoRepo().finalizarPedido(
        pedidoId: pedido,
        usuarioId: 1,
        perfil: 'gerente',
        formaPagamento: pagamento.$2,
      );
    }

    for (final movimento in [
      ('entrada', 500, 'Troco'),
      ('saida', 200, 'Compra'),
      ('sangria', 300, 'Retirada'),
    ]) {
      await repo.registrarMovimento(
        caixaId: 1,
        usuarioId: 1,
        tipo: movimento.$1,
        valorCentavos: movimento.$2,
        descricao: movimento.$3,
      );
    }

    final resumo = (await repo.buscarAberto())!;
    expect(resumo.dinheiroCentavos, 2800);
    expect(resumo.pixCentavos, 4800);
    expect(resumo.debitoCentavos, 2500);
    expect(resumo.creditoCentavos, 1200);
    expect(resumo.esperadoCentavos, 12800);
  });

  test('fechamento exige justificativa para diferença', () async {
    final repo = CaixaRepo();
    await repo.abrir(usuarioId: 1, valorInicialCentavos: 10000);
    await expectLater(
      repo.fechar(
        caixaId: 1,
        usuarioId: 1,
        valorContadoCentavos: 9000,
        justificativa: '',
      ),
      throwsA(isA<StateError>()),
    );
    expect((await repo.buscarAberto())?.esperadoCentavos, 10000);

    await repo.fechar(
      caixaId: 1,
      usuarioId: 1,
      valorContadoCentavos: 9000,
      justificativa: 'Diferença conferida',
    );
    expect(await repo.buscarAberto(), isNull);
    final fechamento = (await repo.listarFechados()).single;
    expect(fechamento.esperadoCentavos, 10000);
    expect(fechamento.contadoCentavos, 9000);
    expect(fechamento.diferencaCentavos, -1000);
  });

  test('valida lançamentos e recusa movimentação após fechar o caixa',
      () async {
    final repo = CaixaRepo();
    await expectLater(
      repo.abrir(usuarioId: 1, valorInicialCentavos: -1),
      throwsA(isA<StateError>()),
    );
    final caixaId = await repo.abrir(usuarioId: 1, valorInicialCentavos: 0);

    for (final movimento in [
      ('entrada', 0, 'Valor inválido'),
      ('transferencia', 100, 'Tipo inválido'),
      ('entrada', 100, '   '),
    ]) {
      await expectLater(
        repo.registrarMovimento(
          caixaId: caixaId,
          usuarioId: 1,
          tipo: movimento.$1,
          valorCentavos: movimento.$2,
          descricao: movimento.$3,
        ),
        throwsA(isA<StateError>()),
      );
    }

    await repo.fechar(
      caixaId: caixaId,
      usuarioId: 1,
      valorContadoCentavos: 0,
      justificativa: '',
    );
    await expectLater(
      repo.registrarMovimento(
        caixaId: caixaId,
        usuarioId: 1,
        tipo: 'entrada',
        valorCentavos: 100,
        descricao: 'Lançamento tardio',
      ),
      throwsA(isA<StateError>()),
    );
    expect(await repo.listarMovimentos(caixaId), isEmpty);
  });
}
