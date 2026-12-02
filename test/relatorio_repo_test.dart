import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/data/caixa_repo.dart';
import 'package:hotmix_mesa/data/database.dart';
import 'package:hotmix_mesa/data/pagamento_repo.dart';
import 'package:hotmix_mesa/data/pedido_repo.dart';
import 'package:hotmix_mesa/data/relatorio_repo.dart';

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

  test('relatório filtra por período e soma formas confirmadas', () async {
    final caixas = CaixaRepo();
    await caixas.abrir(usuarioId: 1, valorInicialCentavos: 10000);
    final pedidos = PedidoRepo();
    final formas = {
      'dinheiro': 1,
      'pix': 2,
      'debito': 4,
      'credito': 6,
    };
    final ids = <String, int>{};
    for (final entrada in formas.entries) {
      final id = await pedidos.criar(usuarioId: 1);
      await pedidos.adicionarItem(pedidoId: id, produtoId: entrada.value);
      await PagamentoRepo().finalizarPedido(
        pedidoId: id,
        usuarioId: 1,
        perfil: 'gerente',
        formaPagamento: entrada.key,
      );
      ids[entrada.key] = id;
    }

    final agora = DateTime.now();
    final vendas = await RelatorioRepo().vendas(
      inicio: DateTime(agora.year, agora.month, agora.day),
      fim: agora,
    );
    expect(vendas.totalCentavos, 11300);
    expect(vendas.pedidos, 4);
    expect(vendas.dinheiroCentavos, 2800);
    expect(vendas.pixCentavos, 4800);
    expect(vendas.debitoCentavos, 2500);
    expect(vendas.creditoCentavos, 1200);

    await PagamentoRepo().estornarPedido(
      pedidoId: ids['pix']!,
      usuarioId: 1,
      perfil: 'gerente',
    );
    final semEstorno = await RelatorioRepo().vendas(
      inicio: DateTime(agora.year, agora.month, agora.day),
      fim: agora,
    );
    expect(semEstorno.totalCentavos, 6500);
    expect(semEstorno.pedidos, 3);
    expect(semEstorno.pixCentavos, 0);

    final inicioOntem = DateTime(agora.year, agora.month, agora.day)
        .subtract(const Duration(days: 1))
        .add(const Duration(hours: 12));
    await database.update(
      'pagamentos',
      {'pago_em': inicioOntem.toIso8601String()},
      where: 'pedido_id = ?',
      whereArgs: [ids['dinheiro']],
    );
    final hojeRestante = await RelatorioRepo().vendas(
      inicio: DateTime(agora.year, agora.month, agora.day),
      fim: agora,
    );
    expect(hojeRestante.totalCentavos, 3700);
    expect(hojeRestante.pedidos, 2);
    final vendasOntem = await RelatorioRepo().vendas(
      inicio: inicioOntem,
      fim: inicioOntem,
    );
    expect(vendasOntem.totalCentavos, 2800);
    expect(vendasOntem.pedidos, 1);
  });

  test('detalhe de fechamento inclui valores e movimentos', () async {
    final caixas = CaixaRepo();
    await caixas.abrir(usuarioId: 1, valorInicialCentavos: 10000);
    final pedidos = PedidoRepo();
    for (final pagamento in [(1, 'dinheiro'), (2, 'pix')]) {
      final pedidoId = await pedidos.criar(usuarioId: 1);
      await pedidos.adicionarItem(pedidoId: pedidoId, produtoId: pagamento.$1);
      await PagamentoRepo().finalizarPedido(
        pedidoId: pedidoId,
        usuarioId: 1,
        perfil: 'gerente',
        formaPagamento: pagamento.$2,
      );
    }
    await caixas.registrarMovimento(
      caixaId: 1,
      usuarioId: 1,
      tipo: 'sangria',
      valorCentavos: 500,
      descricao: 'Retirada de teste',
    );
    await caixas.fechar(
      caixaId: 1,
      usuarioId: 1,
      valorContadoCentavos: 12300,
      justificativa: '',
    );

    final detalhe = (await RelatorioRepo().detalheFechamento(1))!;
    expect(detalhe.caixa.esperadoCentavos, 12300);
    expect(detalhe.caixa.contadoCentavos, 12300);
    expect(detalhe.movimentos.single.descricao, 'Retirada de teste');
    expect(detalhe.dinheiroCentavos, 2800);
    expect(detalhe.pixCentavos, 4800);
    expect(detalhe.debitoCentavos, 0);
    expect(detalhe.creditoCentavos, 0);
  });
}
