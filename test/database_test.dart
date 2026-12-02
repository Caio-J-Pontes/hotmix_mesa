import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/core/senha.dart';
import 'package:hotmix_mesa/data/caixa_repo.dart';
import 'package:hotmix_mesa/data/database.dart';

Future<Database> abrirBancoV3() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 3,
        onConfigure: (database) => database.execute('PRAGMA foreign_keys = ON'),
        onCreate: (database, version) =>
            AppDatabase.criarSchema(database, version),
      ),
    );

void main() {
  setUpAll(sqfliteFfiInit);

  test('schema novo não cria tabelas legadas', () async {
    final database = await abrirBancoV3();
    final tabelas = await database
        .rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    final usuarios = await database.query('usuarios');
    final estoque = await database.query('estoque');
    final produtos = await database.query('produtos');
    final colunasMovimento =
        await database.rawQuery('PRAGMA table_info(movimentos_estoque)');
    final indicePedido = await database.query(
      'sqlite_master',
      columns: ['name'],
      where: "type = 'index' AND name = ?",
      whereArgs: ['ix_movimentos_estoque_pedido_id'],
    );

    expect(tabelas.map((tabela) => tabela['name']), isNot(contains('mesas')));
    expect(
        tabelas.map((tabela) => tabela['name']), isNot(contains('comandas')));
    expect(tabelas.map((tabela) => tabela['name']), isNot(contains('vendas')));
    expect(tabelas.map((tabela) => tabela['name']),
        isNot(contains('itens_comanda')));
    expect(usuarios.map((usuario) => usuario['login']),
        containsAll(['gerente', 'caixa', 'estoquista', 'garcom']));
    expect(colunasMovimento.map((coluna) => coluna['name']),
        contains('pedido_id'));
    expect(indicePedido, hasLength(1));
    for (final usuario in usuarios) {
      expect(
        verificarSenha('hotmix123', usuario['senha_hash'] as String),
        isTrue,
      );
    }
    final estoquePorNome = {
      for (final item in estoque) item['nome']: item,
    };
    expect(estoquePorNome['Água mineral']?['unidade'], 'un');
    final produtosPorNome = {
      for (final produto in produtos) produto['nome']: produto,
    };
    expect(produtosPorNome['Refrigerante']?['preco_centavos'], 600);
    expect(produtosPorNome['Refrigerante']?['estoque_id'],
        estoquePorNome['Refrigerante']?['id']);
    expect(produtosPorNome['Água mineral']?['estoque_id'],
        estoquePorNome['Água mineral']?['id']);
    expect(await database.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    await database.close();
  });

  test('migra dados v1 para centavos e remove tabelas legadas', () async {
    final database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (database) => database.execute('PRAGMA foreign_keys = ON'),
        onCreate: (database, version) async {
          const tabelas = [
            '''CREATE TABLE usuarios(id INTEGER PRIMARY KEY, nome TEXT NOT NULL,
              cargo TEXT NOT NULL, em_expediente INTEGER, entrada_hoje TEXT)''',
            '''CREATE TABLE estoque(id INTEGER PRIMARY KEY, nome TEXT NOT NULL,
              quantidade REAL NOT NULL, minimo REAL NOT NULL, unidade TEXT NOT NULL)''',
            '''CREATE TABLE produtos(id INTEGER PRIMARY KEY, nome TEXT NOT NULL,
              categoria TEXT NOT NULL, preco REAL NOT NULL, emoji TEXT, ativo INTEGER)''',
            '''CREATE TABLE mesas(id INTEGER PRIMARY KEY, numero INTEGER,
              status TEXT)''',
            '''CREATE TABLE caixas(id INTEGER PRIMARY KEY, operador_id INTEGER,
              fundo REAL, aberto_em TEXT, fechado_em TEXT, esperado REAL,
              contado REAL, justificativa TEXT)''',
            '''CREATE TABLE comandas(id INTEGER PRIMARY KEY, mesa_id INTEGER,
              garcom_id INTEGER, pessoas INTEGER, status TEXT, aberta_em TEXT)''',
            '''CREATE TABLE itens_comanda(id INTEGER PRIMARY KEY,
              comanda_id INTEGER, produto_id INTEGER, quantidade INTEGER,
              preco_unit REAL)''',
            '''CREATE TABLE vendas(id INTEGER PRIMARY KEY, comanda_id INTEGER,
              caixa_id INTEGER, total REAL, forma_pagamento TEXT, criado_em TEXT)''',
            '''CREATE TABLE movimentos_estoque(id INTEGER PRIMARY KEY,
              estoque_id INTEGER, tipo TEXT, quantidade REAL, criado_em TEXT)''',
            '''CREATE TABLE movimentos_caixa(id INTEGER PRIMARY KEY,
              caixa_id INTEGER, tipo TEXT, valor REAL, descricao TEXT, criado_em TEXT)''',
          ];
          for (final sql in tabelas) {
            await database.execute(sql);
          }
          await database.insert('usuarios', {
            'id': 1,
            'nome': 'Marina Lima',
            'cargo': 'Gerente',
            'em_expediente': 1,
          });
          for (final usuario in [
            (2, 'Ana Souza', 'Caixa'),
            (3, 'João Santos', 'Estoquista'),
            (4, 'Pedro Alves', 'Garçom'),
            (5, 'Maria Oliveira', 'Garçonete'),
          ]) {
            await database.insert('usuarios', {
              'id': usuario.$1,
              'nome': usuario.$2,
              'cargo': usuario.$3,
              'em_expediente': 1,
            });
          }
          await database.insert('estoque', {
            'id': 1,
            'nome': 'Refrigerante',
            'quantidade': 10.0,
            'minimo': 2.0,
            'unidade': 'un',
          });
          await database.insert('produtos', {
            'id': 1,
            'nome': 'Refrigerante',
            'categoria': 'Bebidas',
            'preco': 6.257,
            'emoji': '🥤',
            'ativo': 1,
          });
          await database.insert('caixas', {
            'id': 1,
            'operador_id': 1,
            'fundo': 20.0,
            'aberto_em': '2026-01-01T10:00:00.000',
          });
          await database.insert('comandas', {
            'id': 1,
            'garcom_id': 1,
            'pessoas': 1,
            'status': 'aberta',
            'aberta_em': '2026-01-01T10:00:00.000',
          });
          await database.insert('itens_comanda', {
            'id': 1,
            'comanda_id': 1,
            'produto_id': 1,
            'quantidade': 2,
            'preco_unit': 6.257,
          });
          await database.insert('vendas', {
            'id': 1,
            'comanda_id': 1,
            'caixa_id': 1,
            'total': 12.514,
            'forma_pagamento': 'dinheiro',
            'criado_em': '2026-01-01T10:30:00.000',
          });
          await database.insert('movimentos_estoque', {
            'id': 1,
            'estoque_id': 1,
            'tipo': 'entrada',
            'quantidade': 3.0,
            'criado_em': '2026-01-01T10:15:00.000',
          });
        },
      ),
    );

    await AppDatabase.migrarBanco(database, 1, 2);

    final pedido = (await database.query('pedidos')).single;
    final pagamento = (await database.query('pagamentos')).single;
    final produto = (await database.query('produtos')).single;
    expect(pedido['total_centavos'], 1252);
    expect(pagamento['valor_centavos'], 1252);
    expect(produto['preco_centavos'], 626);
    expect(produto['estoque_id'], 1);
    final perfis = {
      for (final usuario in await database.query('usuarios'))
        usuario['id']: usuario['perfil'],
    };
    expect(perfis, {
      1: 'gerente',
      2: 'caixa',
      3: 'estoquista',
      4: 'garcom',
      5: 'garcom',
    });
    final logins = {
      for (final usuario in await database.query('usuarios'))
        usuario['id']: usuario['login'],
    };
    expect(logins, {
      1: 'gerente',
      2: 'caixa',
      3: 'estoquista',
      4: 'garcom',
      5: 'garcom_5',
    });
    final movimento = (await database.query('movimentos_estoque')).single;
    expect(movimento['usuario_id'], 1);
    expect(
      verificarSenha(
        'hotmix123',
        (await database.query('usuarios', where: 'id = ?', whereArgs: [1]))
            .single['senha_hash'] as String,
      ),
      isTrue,
    );
    expect(await database.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    final tabelas = await database
        .rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    expect(tabelas.map((tabela) => tabela['name']), isNot(contains('mesas')));
    expect(tabelas.map((tabela) => tabela['name']),
        isNot(contains('legado_comandas')));
    expect(tabelas.map((tabela) => tabela['name']),
        isNot(contains('legado_itens_comanda')));
    expect(tabelas.map((tabela) => tabela['name']),
        isNot(contains('legado_vendas')));
    await database.close();
  });

  test('migra movimentos de estoque v2 e vincula pedido pelo motivo', () async {
    final database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (database) => database.execute('PRAGMA foreign_keys = ON'),
        onCreate: (database, version) async {
          await database
              .execute('CREATE TABLE usuarios(id INTEGER PRIMARY KEY)');
          await database
              .execute('CREATE TABLE estoque(id INTEGER PRIMARY KEY)');
          await database
              .execute('CREATE TABLE pedidos(id INTEGER PRIMARY KEY)');
          await database.execute('''
            CREATE TABLE movimentos_estoque(
              id INTEGER PRIMARY KEY,
              estoque_id INTEGER NOT NULL REFERENCES estoque(id),
              usuario_id INTEGER NOT NULL REFERENCES usuarios(id),
              tipo TEXT NOT NULL,
              quantidade REAL NOT NULL,
              motivo TEXT NOT NULL,
              criado_em TEXT NOT NULL)
          ''');
          await database.insert('usuarios', {'id': 1});
          await database.insert('estoque', {'id': 1});
          await database.insert('pedidos', {'id': 7});
          await database.insert('movimentos_estoque', {
            'id': 1,
            'estoque_id': 1,
            'usuario_id': 1,
            'tipo': 'saida',
            'quantidade': 2.5,
            'motivo': 'Pedido #7',
            'criado_em': '2026-01-01T10:00:00.000',
          });
        },
      ),
    );
    try {
      await AppDatabase.migrarV2ParaV3(database);

      final movimento = (await database.query('movimentos_estoque')).single;
      expect(movimento['pedido_id'], 7);
      expect(await database.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    } finally {
      await database.close();
    }
  });

  test('migra caixa fechado sem valores de esperado e contado', () async {
    final database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (database) => database.execute('PRAGMA foreign_keys = ON'),
        onCreate: (database, version) async {
          const tabelas = [
            '''CREATE TABLE usuarios(id INTEGER PRIMARY KEY, nome TEXT,
              cargo TEXT)''',
            '''CREATE TABLE estoque(id INTEGER PRIMARY KEY, nome TEXT,
              quantidade REAL, minimo REAL, unidade TEXT)''',
            '''CREATE TABLE produtos(id INTEGER PRIMARY KEY, nome TEXT,
              categoria TEXT, preco REAL, emoji TEXT, ativo INTEGER)''',
            'CREATE TABLE mesas(id INTEGER PRIMARY KEY, numero INTEGER)',
            '''CREATE TABLE caixas(id INTEGER PRIMARY KEY, operador_id INTEGER,
              fundo REAL, aberto_em TEXT, fechado_em TEXT, esperado REAL,
              contado REAL, justificativa TEXT)''',
            '''CREATE TABLE comandas(id INTEGER PRIMARY KEY, mesa_id INTEGER,
              garcom_id INTEGER, pessoas INTEGER, status TEXT, aberta_em TEXT)''',
            '''CREATE TABLE itens_comanda(id INTEGER PRIMARY KEY,
              comanda_id INTEGER, produto_id INTEGER, quantidade INTEGER,
              preco_unit REAL)''',
            '''CREATE TABLE vendas(id INTEGER PRIMARY KEY, comanda_id INTEGER,
              caixa_id INTEGER, total REAL, forma_pagamento TEXT, criado_em TEXT)''',
            '''CREATE TABLE movimentos_estoque(id INTEGER PRIMARY KEY,
              estoque_id INTEGER, tipo TEXT, quantidade REAL, criado_em TEXT)''',
            '''CREATE TABLE movimentos_caixa(id INTEGER PRIMARY KEY,
              caixa_id INTEGER, tipo TEXT, valor REAL, descricao TEXT,
              criado_em TEXT)''',
          ];
          for (final sql in tabelas) {
            await database.execute(sql);
          }
          await database.insert('usuarios', {
            'id': 1,
            'nome': 'Gerente Migrado',
            'cargo': 'Gerente',
          });
          await database.insert('caixas', {
            'id': 1,
            'operador_id': 1,
            'fundo': 25.0,
            'aberto_em': '2026-01-01T10:00:00.000',
            'fechado_em': '2026-01-01T18:00:00.000',
            'esperado': null,
            'contado': null,
          });
          await database.insert('comandas', {
            'id': 1,
            'garcom_id': 1,
            'pessoas': 1,
            'status': 'aberta',
            'aberta_em': '2026-01-01T11:00:00.000',
          });
        },
      ),
    );
    var conectadoAoSingleton = false;
    try {
      await AppDatabase.migrarBanco(database, 1, 2);
      AppDatabase.instance.definirBancoTeste(database);
      conectadoAoSingleton = true;

      final fechados = await CaixaRepo().listarFechados();
      expect(fechados, hasLength(1));
      expect(fechados.single.esperadoCentavos, 2500);
      expect(fechados.single.contadoCentavos, 2500);
      expect(fechados.single.diferencaCentavos, 0);
      expect(await database.query('pedidos'), hasLength(1));
    } finally {
      if (conectadoAoSingleton) {
        await AppDatabase.instance.fechar();
      } else {
        await database.close();
      }
    }
  });

  test('índice, FKs e CHECKs rejeitam dados inválidos', () async {
    final database = await abrirBancoV3();
    Future<void> abrirCaixa() => database.insert('caixas', {
          'usuario_abertura_id': 1,
          'valor_inicial_centavos': 0,
          'status': 'aberto',
          'aberto_em': DateTime.now().toIso8601String(),
        });

    await abrirCaixa();
    await expectLater(abrirCaixa(), throwsA(isA<DatabaseException>()));
    await expectLater(
      database.insert('produtos', {
        'nome': 'Inválido',
        'categoria': 'Teste',
        'preco_centavos': -1,
      }),
      throwsA(isA<DatabaseException>()),
    );
    await expectLater(
      database.insert('produtos', {
        'nome': 'Estoque inexistente',
        'categoria': 'Teste',
        'preco_centavos': 100,
        'estoque_id': 9999,
      }),
      throwsA(isA<DatabaseException>()),
    );
    await expectLater(
      database.insert('pedidos', {
        'usuario_id': 9999,
        'status': 'pendente',
        'subtotal_centavos': 0,
        'total_centavos': 0,
        'criado_em': DateTime.now().toIso8601String(),
      }),
      throwsA(isA<DatabaseException>()),
    );
    await expectLater(
      database.insert('usuarios', {
        'nome': 'Perfil inválido',
        'login': 'perfil_invalido',
        'senha_hash': 'hash',
        'perfil': 'admin',
        'ativo': 1,
        'criado_em': DateTime.now().toIso8601String(),
      }),
      throwsA(isA<DatabaseException>()),
    );
    await expectLater(
      database.insert('movimentos_caixa', {
        'caixa_id': 1,
        'usuario_id': 1,
        'tipo': 'entrada',
        'valor_centavos': 0,
        'descricao': 'Valor inválido',
        'criado_em': DateTime.now().toIso8601String(),
      }),
      throwsA(isA<DatabaseException>()),
    );
    await database.close();
  });
}
