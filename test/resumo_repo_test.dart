import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/data/caixa_repo.dart';
import 'package:hotmix_mesa/data/database.dart';
import 'package:hotmix_mesa/data/pagamento_repo.dart';
import 'package:hotmix_mesa/data/pedido_repo.dart';
import 'package:hotmix_mesa/data/resumo_repo.dart';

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

  test('dashboard soma vendas confirmadas e exclui pedido estornado', () async {
    await CaixaRepo().abrir(usuarioId: 1, valorInicialCentavos: 5000);
    final pedidoRepo = PedidoRepo();
    final pedidoId = await pedidoRepo.criar(usuarioId: 1);
    await pedidoRepo.adicionarItem(pedidoId: pedidoId, produtoId: 1);
    final pagamentoRepo = PagamentoRepo();
    await pagamentoRepo.finalizarPedido(
      pedidoId: pedidoId,
      usuarioId: 1,
      perfil: 'gerente',
      formaPagamento: 'dinheiro',
    );

    final repo = ResumoRepo();
    final resumoPago = await repo.carregar();
    expect(resumoPago.vendasHojeCentavos, 2800);
    expect(resumoPago.pedidosHoje, 1);
    expect(resumoPago.caixaAberto, isTrue);
    expect(resumoPago.operadorCaixa, 'Marina Lima');
    expect(resumoPago.estoqueBaixo, greaterThan(0));
    expect(resumoPago.alertaEstoque, isNotNull);

    await pagamentoRepo.estornarPedido(
      pedidoId: pedidoId,
      usuarioId: 1,
      perfil: 'gerente',
    );
    final resumoEstornado = await repo.carregar();
    expect(resumoEstornado.vendasHojeCentavos, 0);
    expect(resumoEstornado.pedidosHoje, 0);
  });

  test('dashboard restringe vendas e pedidos concluídos ao dia atual',
      () async {
    await CaixaRepo().abrir(usuarioId: 1, valorInicialCentavos: 0);
    final pedidos = PedidoRepo();
    final pagamentos = PagamentoRepo();
    final ids = <int>[];
    for (var i = 0; i < 3; i++) {
      final id = await pedidos.criar(usuarioId: 1);
      await pedidos.adicionarItem(pedidoId: id, produtoId: 1);
      await pagamentos.finalizarPedido(
        pedidoId: id,
        usuarioId: 1,
        perfil: 'gerente',
        formaPagamento: 'dinheiro',
      );
      ids.add(id);
    }

    final agora = DateTime.now();
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final ontem = hoje.subtract(const Duration(days: 1)).add(
          const Duration(hours: 12),
        );
    final amanha = hoje.add(const Duration(days: 1, hours: 12));
    for (var i = 0; i < ids.length; i++) {
      final data = i == 0 ? ontem : (i == 1 ? hoje : amanha);
      await database.update(
        'pagamentos',
        {'pago_em': data.toIso8601String()},
        where: 'pedido_id = ?',
        whereArgs: [ids[i]],
      );
      await database.update(
        'pedidos',
        {'concluido_em': data.toIso8601String()},
        where: 'id = ?',
        whereArgs: [ids[i]],
      );
    }

    final resumo = await ResumoRepo().carregar();
    expect(resumo.vendasHojeCentavos, 2800);
    expect(resumo.pedidosHoje, 1);
  });

  test('dashboard conta estoque baixo e alerta o item mais crítico', () async {
    final estoques = await database.query('estoque');
    for (final item in estoques) {
      await database.update(
        'estoque',
        {'quantidade': item['minimo']},
        where: 'id = ?',
        whereArgs: [item['id']],
      );
    }
    final porNome = {
      for (final item in estoques) item['nome'] as String: item['id'] as int,
    };
    await database.update('estoque', {'quantidade': 0.0},
        where: 'id = ?', whereArgs: [porNome['Queijo']]);
    await database.update('estoque', {'quantidade': 1.0},
        where: 'id = ?', whereArgs: [porNome['Arroz']]);
    await database.update('estoque', {'quantidade': 4.0},
        where: 'id = ?', whereArgs: [porNome['Farinha']]);

    final resumo = await ResumoRepo().carregar();
    expect(resumo.estoqueBaixo, 3);
    expect(resumo.alertaEstoque, contains('Queijo'));
    expect(resumo.alertaEstoque, contains('0 kg disponíveis'));
  });

  test('dashboard apresenta o fechamento mais recente', () async {
    final caixaRepo = CaixaRepo();
    await caixaRepo.abrir(usuarioId: 1, valorInicialCentavos: 12500);
    await caixaRepo.fechar(
      caixaId: 1,
      usuarioId: 1,
      valorContadoCentavos: 12500,
      justificativa: '',
    );
    await database.update(
      'caixas',
      {
        'fechado_em':
            DateTime.now().subtract(const Duration(days: 1)).toIso8601String()
      },
      where: 'id = ?',
      whereArgs: [1],
    );
    await caixaRepo.abrir(usuarioId: 1, valorInicialCentavos: 20000);
    await caixaRepo.fechar(
      caixaId: 2,
      usuarioId: 1,
      valorContadoCentavos: 19500,
      justificativa: 'Diferença de teste',
    );

    final fechamento = (await ResumoRepo().carregar()).ultimoFechamento!;
    expect(fechamento.id, 2);
    expect(fechamento.esperadoCentavos, 20000);
    expect(fechamento.contadoCentavos, 19500);
    expect(fechamento.diferencaCentavos, -500);
  });
}
