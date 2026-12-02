import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../core/senha.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _db;

  Future<Database> get db async => _db ??= await _abrir();

  Future<Database> _abrir() async {
    final caminho = join(await getDatabasesPath(), 'hotmix.db');
    return openDatabase(
      caminho,
      version: 3,
      onConfigure: (database) => database.execute('PRAGMA foreign_keys = ON'),
      onCreate: (database, version) => criarSchema(database, version),
      onUpgrade: atualizarBanco,
    );
  }

  void definirBancoTeste(Database database) {
    _db = database;
  }

  Future<void> fechar() async {
    await _db?.close();
    _db = null;
  }

  static Future<void> criarSchema(DatabaseExecutor database, int versao,
      {bool semear = true}) async {
    const tabelas = [
      '''CREATE TABLE usuarios(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        login TEXT NOT NULL UNIQUE,
        senha_hash TEXT NOT NULL,
        perfil TEXT NOT NULL CHECK(perfil IN ('gerente','caixa','estoquista','garcom')),
        ativo INTEGER NOT NULL DEFAULT 1 CHECK(ativo IN (0,1)),
        criado_em TEXT NOT NULL)''',
      '''CREATE TABLE estoque(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        quantidade REAL NOT NULL CHECK(quantidade >= 0),
        minimo REAL NOT NULL CHECK(minimo >= 0),
        unidade TEXT NOT NULL)''',
      '''CREATE TABLE produtos(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        categoria TEXT NOT NULL,
        preco_centavos INTEGER NOT NULL CHECK(preco_centavos >= 0),
        emoji TEXT,
        ativo INTEGER NOT NULL DEFAULT 1 CHECK(ativo IN (0,1)),
        estoque_id INTEGER REFERENCES estoque(id),
        consumo_por_unidade REAL NOT NULL DEFAULT 1 CHECK(consumo_por_unidade > 0))''',
      '''CREATE TABLE caixas(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        usuario_abertura_id INTEGER NOT NULL REFERENCES usuarios(id),
        usuario_fechamento_id INTEGER REFERENCES usuarios(id),
        valor_inicial_centavos INTEGER NOT NULL CHECK(valor_inicial_centavos >= 0),
        valor_esperado_centavos INTEGER,
        valor_contado_centavos INTEGER,
        diferenca_centavos INTEGER,
        status TEXT NOT NULL CHECK(status IN ('aberto','fechado')),
        aberto_em TEXT NOT NULL,
        fechado_em TEXT,
        justificativa TEXT)''',
      '''CREATE TABLE pedidos(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        usuario_id INTEGER NOT NULL REFERENCES usuarios(id),
        status TEXT NOT NULL CHECK(status IN ('pendente','em_andamento','concluido','cancelado')),
        subtotal_centavos INTEGER NOT NULL DEFAULT 0 CHECK(subtotal_centavos >= 0),
        total_centavos INTEGER NOT NULL DEFAULT 0 CHECK(total_centavos >= 0),
        criado_em TEXT NOT NULL,
        concluido_em TEXT,
        cancelado_em TEXT)''',
      '''CREATE TABLE itens_pedido(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pedido_id INTEGER NOT NULL REFERENCES pedidos(id) ON DELETE CASCADE,
        produto_id INTEGER NOT NULL REFERENCES produtos(id),
        quantidade REAL NOT NULL CHECK(quantidade > 0),
        preco_unit_centavos INTEGER NOT NULL CHECK(preco_unit_centavos >= 0),
        subtotal_centavos INTEGER NOT NULL CHECK(subtotal_centavos >= 0))''',
      '''CREATE TABLE pagamentos(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pedido_id INTEGER NOT NULL UNIQUE REFERENCES pedidos(id),
        usuario_id INTEGER NOT NULL REFERENCES usuarios(id),
        caixa_id INTEGER NOT NULL REFERENCES caixas(id),
        forma_pagamento TEXT NOT NULL CHECK(forma_pagamento IN ('dinheiro','pix','debito','credito')),
        valor_centavos INTEGER NOT NULL CHECK(valor_centavos > 0),
        status TEXT NOT NULL CHECK(status IN ('confirmado','estornado')),
        pago_em TEXT NOT NULL)''',
      '''CREATE TABLE movimentos_estoque(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        estoque_id INTEGER NOT NULL REFERENCES estoque(id),
        usuario_id INTEGER NOT NULL REFERENCES usuarios(id),
        pedido_id INTEGER REFERENCES pedidos(id),
        tipo TEXT NOT NULL CHECK(tipo IN ('entrada','saida')),
        quantidade REAL NOT NULL CHECK(quantidade > 0),
        motivo TEXT NOT NULL,
        criado_em TEXT NOT NULL)''',
      '''CREATE TABLE movimentos_caixa(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        caixa_id INTEGER NOT NULL REFERENCES caixas(id),
        usuario_id INTEGER NOT NULL REFERENCES usuarios(id),
        tipo TEXT NOT NULL CHECK(tipo IN ('entrada','saida','sangria')),
        valor_centavos INTEGER NOT NULL CHECK(valor_centavos > 0),
        descricao TEXT NOT NULL,
        criado_em TEXT NOT NULL)''',
    ];
    for (final sql in tabelas) {
      await database.execute(sql);
    }

    const indices = [
      'CREATE INDEX ix_produtos_estoque_id ON produtos(estoque_id)',
      'CREATE INDEX ix_caixas_usuario_abertura_id ON caixas(usuario_abertura_id)',
      'CREATE INDEX ix_caixas_usuario_fechamento_id ON caixas(usuario_fechamento_id)',
      'CREATE INDEX ix_pedidos_usuario_id ON pedidos(usuario_id)',
      'CREATE INDEX ix_itens_pedido_pedido_id ON itens_pedido(pedido_id)',
      'CREATE INDEX ix_itens_pedido_produto_id ON itens_pedido(produto_id)',
      'CREATE INDEX ix_pagamentos_usuario_id ON pagamentos(usuario_id)',
      'CREATE INDEX ix_pagamentos_caixa_id ON pagamentos(caixa_id)',
      'CREATE INDEX ix_movimentos_estoque_estoque_id ON movimentos_estoque(estoque_id)',
      'CREATE INDEX ix_movimentos_estoque_usuario_id ON movimentos_estoque(usuario_id)',
      'CREATE INDEX ix_movimentos_estoque_pedido_id ON movimentos_estoque(pedido_id)',
      'CREATE INDEX ix_movimentos_caixa_caixa_id ON movimentos_caixa(caixa_id)',
      'CREATE INDEX ix_movimentos_caixa_usuario_id ON movimentos_caixa(usuario_id)',
      "CREATE UNIQUE INDEX ux_caixa_aberto ON caixas(status) WHERE status = 'aberto'",
    ];
    for (final sql in indices) {
      await database.execute(sql);
    }
    if (semear) await _semear(database);
  }

  static Future<void> atualizarBanco(Database db, int antiga, int nova) async {
    if (nova != 3) throw StateError('Migração de banco não suportada.');
    if (antiga == 1) {
      await migrarBanco(db, 1, 2);
      return;
    }
    if (antiga == 2) {
      await migrarV2ParaV3(db);
      return;
    }
    throw StateError('Migração de banco não suportada.');
  }

  static Future<void> migrarV2ParaV3(DatabaseExecutor db) async {
    await db.execute(
        'ALTER TABLE movimentos_estoque ADD COLUMN pedido_id INTEGER REFERENCES pedidos(id)');
    await db.execute(
        'CREATE INDEX ix_movimentos_estoque_pedido_id ON movimentos_estoque(pedido_id)');
    await db.execute('''
      UPDATE movimentos_estoque
      SET pedido_id = CAST(substr(motivo, 9) AS INTEGER)
      WHERE tipo = 'saida'
        AND motivo LIKE 'Pedido #%'
        AND CAST(substr(motivo, 9) AS INTEGER) IN (SELECT id FROM pedidos)
    ''');
  }

  static Future<void> migrarBanco(
      Database database, int versaoAntiga, int novaVersao) async {
    if (versaoAntiga != 1 || novaVersao < 2) {
      throw StateError('Migração de banco não suportada.');
    }

    final tabelasLegadas = [
      'movimentos_estoque',
      'itens_comanda',
      'vendas',
      'movimentos_caixa',
      'comandas',
      'mesas',
      'produtos',
      'caixas',
      'usuarios',
      'estoque',
    ];
    for (final tabela in tabelasLegadas) {
      await database.execute('ALTER TABLE $tabela RENAME TO legado_$tabela');
    }

    await criarSchema(database, 3, semear: false);

    final usuarios = await database.query('legado_usuarios');
    final perfilPorId = <int, String>{};
    final loginsUsados = <String>{};
    for (final usuario in usuarios) {
      final id = usuario['id'] as int;
      final perfil = _perfilLegado(usuario['cargo'] as String?);
      perfilPorId[id] = perfil;
      var login = perfil;
      if (loginsUsados.contains(login)) login = '${perfil}_$id';
      if (!loginsUsados.add(login)) {
        throw StateError('Não foi possível gerar login para o usuário #$id.');
      }
      await database.insert('usuarios', {
        'id': id,
        'nome': usuario['nome'],
        'login': login,
        'senha_hash': gerarHashSenha('hotmix123'),
        'perfil': perfil,
        'ativo': 1,
        'criado_em': DateTime.now().toIso8601String(),
      });
    }
    if (usuarios.isEmpty) {
      await _semearUsuarios(database);
      loginsUsados.addAll(['gerente', 'caixa', 'estoquista', 'garcom']);
      perfilPorId[1] = 'gerente';
    }
    final gerenteExistenteId = perfilPorId.entries
        .where((entrada) => entrada.value == 'gerente')
        .map((entrada) => entrada.key)
        .firstOrNull;
    late final int gerenteId;
    if (gerenteExistenteId != null) {
      gerenteId = gerenteExistenteId;
    } else {
      final loginGerente =
          loginsUsados.contains('gerente') ? 'gerente_migrado' : 'gerente';
      if (!loginsUsados.add(loginGerente)) {
        throw StateError('Não foi possível gerar login para o gerente.');
      }
      gerenteId = await database.insert('usuarios', {
        'nome': 'Gerente migrado',
        'login': loginGerente,
        'senha_hash': gerarHashSenha('hotmix123'),
        'perfil': 'gerente',
        'ativo': 1,
        'criado_em': DateTime.now().toIso8601String(),
      });
    }

    final estoqueLegado = await database.query('legado_estoque');
    final estoquePorNome = <String, int>{};
    for (final item in estoqueLegado) {
      final id = item['id'] as int;
      await database.insert('estoque', {
        'id': id,
        'nome': item['nome'],
        'quantidade': (item['quantidade'] as num).toDouble(),
        'minimo': (item['minimo'] as num).toDouble(),
        'unidade': item['unidade'],
      });
      estoquePorNome[(item['nome'] as String).toLowerCase()] = id;
    }
    for (final nome in ['Água mineral']) {
      if (!estoquePorNome.containsKey(nome.toLowerCase())) {
        estoquePorNome[nome.toLowerCase()] = await database.insert('estoque', {
          'nome': nome,
          'quantidade': 0.0,
          'minimo': 0.0,
          'unidade': 'un',
        });
      }
    }

    final produtos = await database.query('legado_produtos');
    for (final produto in produtos) {
      final nome = (produto['nome'] as String).toLowerCase();
      final estoqueId = estoquePorNome[nome];
      await database.insert('produtos', {
        'id': produto['id'],
        'nome': produto['nome'],
        'categoria': produto['categoria'],
        'preco_centavos': _reaisParaCentavos(produto['preco']),
        'emoji': produto['emoji'],
        'ativo': produto['ativo'] ?? 1,
        'estoque_id': estoqueId,
        'consumo_por_unidade': 1.0,
      });
    }

    final caixasLegados = await database.query('legado_caixas');
    final caixaPorId = <int, Map<String, Object?>>{};
    final caixasAbertos = caixasLegados
        .where((caixa) => caixa['fechado_em'] == null)
        .toList()
      ..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
    for (final caixa in caixasLegados) {
      final id = caixa['id'] as int;
      final abertoEm = caixa['aberto_em'] as String;
      final aberto =
          caixa['fechado_em'] == null && caixasAbertos.last['id'] == id;
      final esperadoLegado = caixa['esperado'] == null
          ? null
          : _reaisParaCentavos(caixa['esperado']);
      final contadoLegado = caixa['contado'] == null
          ? null
          : _reaisParaCentavos(caixa['contado']);
      final valorInicialCentavos = _reaisParaCentavos(caixa['fundo'] ?? 0);
      final esperado =
          aberto ? esperadoLegado : esperadoLegado ?? valorInicialCentavos;
      final contado = aberto ? contadoLegado : contadoLegado ?? esperado;
      final convertido = <String, Object?>{
        'id': id,
        'usuario_abertura_id': caixa['operador_id'] ?? gerenteId,
        'usuario_fechamento_id': caixa['fechado_em'] == null
            ? null
            : caixa['operador_id'] ?? gerenteId,
        'valor_inicial_centavos': valorInicialCentavos,
        'valor_esperado_centavos': esperado,
        'valor_contado_centavos': contado,
        'diferenca_centavos': aberto && (esperado == null || contado == null)
            ? null
            : contado! - esperado!,
        'status': aberto ? 'aberto' : 'fechado',
        'aberto_em': abertoEm,
        'fechado_em': aberto ? null : caixa['fechado_em'] ?? abertoEm,
        'justificativa': caixa['justificativa'],
      };
      await database.insert('caixas', convertido);
      caixaPorId[id] = convertido;
    }

    final comandas = await database.query('legado_comandas');
    final itensLegados = await database.query('legado_itens_comanda');
    final itensPorComanda = <int, List<Map<String, Object?>>>{};
    for (final item in itensLegados) {
      final id = item['comanda_id'] as int;
      itensPorComanda.putIfAbsent(id, () => []).add(item);
    }
    final vendas = await database.query('legado_vendas', orderBy: 'id');
    final vendaPorComanda = <int, Map<String, Object?>>{};
    for (final venda in vendas) {
      final id = venda['comanda_id'];
      if (id is int) vendaPorComanda.putIfAbsent(id, () => venda);
    }

    for (final comanda in comandas) {
      final id = comanda['id'] as int;
      final itens = itensPorComanda[id] ?? const <Map<String, Object?>>[];
      var total = 0;
      for (final item in itens) {
        final quantidade = (item['quantidade'] as num).toDouble();
        final unitario = _reaisParaCentavos(item['preco_unit']);
        total += (quantidade * unitario).round();
      }
      final venda = vendaPorComanda[id];
      if (venda != null && (itens.isEmpty || total <= 0)) {
        throw StateError(
            'A venda legada #$id não possui itens válidos; migração cancelada.');
      }
      final criadoEm = comanda['aberta_em'] as String;
      await database.insert('pedidos', {
        'id': id,
        'usuario_id': comanda['garcom_id'] ?? gerenteId,
        'status': venda != null
            ? 'concluido'
            : (comanda['status'] == 'cancelada' ? 'cancelado' : 'pendente'),
        'subtotal_centavos': total,
        'total_centavos': total,
        'criado_em': criadoEm,
        'concluido_em': venda?['criado_em'],
        'cancelado_em': comanda['status'] == 'cancelada' ? criadoEm : null,
      });
      for (final item in itens) {
        final quantidade = (item['quantidade'] as num).toDouble();
        final unitario = _reaisParaCentavos(item['preco_unit']);
        await database.insert('itens_pedido', {
          'id': item['id'],
          'pedido_id': id,
          'produto_id': item['produto_id'],
          'quantidade': quantidade,
          'preco_unit_centavos': unitario,
          'subtotal_centavos': (quantidade * unitario).round(),
        });
      }
      if (venda != null) {
        final caixaAntigoId = venda['caixa_id'] as int?;
        final caixaId = caixaAntigoId != null &&
                caixaPorId.containsKey(caixaAntigoId)
            ? caixaAntigoId
            : await _criarCaixaLegado(database, gerenteId, venda['criado_em']);
        final usuarioId =
            caixaPorId[caixaId]?['usuario_abertura_id'] as int? ?? gerenteId;
        final forma = _formaLegada(venda['forma_pagamento'] as String?);
        await database.insert('pagamentos', {
          'pedido_id': id,
          'usuario_id': usuarioId,
          'caixa_id': caixaId,
          'forma_pagamento': forma,
          'valor_centavos': total,
          'status': 'confirmado',
          'pago_em': venda['criado_em'],
        });
      }
    }

    final movimentosEstoque = await database.query('legado_movimentos_estoque');
    for (final movimento in movimentosEstoque) {
      await database.insert('movimentos_estoque', {
        'id': movimento['id'],
        'estoque_id': movimento['estoque_id'],
        'usuario_id': gerenteId,
        'tipo': movimento['tipo'],
        'quantidade': movimento['quantidade'],
        'motivo': 'Movimentação migrada da versão 1',
        'criado_em': movimento['criado_em'],
      });
    }
    final movimentosCaixa = await database.query('legado_movimentos_caixa');
    for (final movimento in movimentosCaixa) {
      final caixaId = movimento['caixa_id'] as int;
      if (!caixaPorId.containsKey(caixaId)) continue;
      await database.insert('movimentos_caixa', {
        'id': movimento['id'],
        'caixa_id': caixaId,
        'usuario_id': gerenteId,
        'tipo': movimento['tipo'],
        'valor_centavos': _reaisParaCentavos(movimento['valor']),
        'descricao':
            movimento['descricao'] ?? 'Movimentação migrada da versão 1',
        'criado_em': movimento['criado_em'],
      });
    }

    for (final tabela in [
      'legado_itens_comanda',
      'legado_vendas',
      'legado_comandas',
      'legado_mesas',
      'legado_movimentos_estoque',
      'legado_movimentos_caixa',
      'legado_produtos',
      'legado_caixas',
      'legado_usuarios',
      'legado_estoque',
    ]) {
      await database.execute('DROP TABLE $tabela');
    }
  }

  static Future<int> _criarCaixaLegado(
      DatabaseExecutor database, int usuarioId, Object? data) async {
    final dataTexto = data is String ? data : DateTime.now().toIso8601String();
    return database.insert('caixas', {
      'usuario_abertura_id': usuarioId,
      'valor_inicial_centavos': 0,
      'valor_esperado_centavos': 0,
      'valor_contado_centavos': 0,
      'diferenca_centavos': 0,
      'status': 'fechado',
      'aberto_em': dataTexto,
      'fechado_em': dataTexto,
      'justificativa': 'Caixa criado durante a migração da versão 1',
    });
  }

  static int _reaisParaCentavos(Object? valor) =>
      (((valor as num?) ?? 0).toDouble() * 100).round();

  static String _perfilLegado(String? cargo) {
    switch ((cargo ?? '').trim().toLowerCase()) {
      case 'gerente':
        return 'gerente';
      case 'caixa':
        return 'caixa';
      case 'estoquista':
        return 'estoquista';
      case 'garçom':
      case 'garcom':
      case 'garçon':
      case 'garçonete':
      case 'garconete':
        return 'garcom';
      default:
        throw StateError('Cargo legado inválido: ${cargo ?? '(vazio)'}.');
    }
  }

  static String _formaLegada(String? forma) {
    final valor = (forma ?? '').toLowerCase();
    if (['dinheiro', 'pix', 'debito', 'credito'].contains(valor)) {
      return valor;
    }
    throw StateError('Forma de pagamento legada inválida: $forma.');
  }

  static Future<void> _semear(DatabaseExecutor database) async {
    await _semearUsuarios(database);
    final estoque = <String, int>{};
    for (final item in [
      ['Arroz', 4.0, 5.0, 'kg'],
      ['Queijo', 2.0, 3.0, 'kg'],
      ['Farinha', 18.0, 5.0, 'kg'],
      ['Refrigerante', 48.0, 12.0, 'un'],
      ['Carne bovina', 8.0, 10.0, 'kg'],
      ['Tomate', 3.0, 5.0, 'kg'],
      ['Água mineral', 20.0, 5.0, 'un'],
    ]) {
      final id = await database.insert('estoque', {
        'nome': item[0],
        'quantidade': item[1],
        'minimo': item[2],
        'unidade': item[3],
      });
      estoque[item[0] as String] = id;
    }
    for (final produto in [
      ['Hambúrguer', 'Lanches', 2800, '🍔', null],
      ['Pizza', 'Pratos', 4800, '🍕', null],
      ['Refrigerante', 'Bebidas', 600, '🥤', 'Refrigerante'],
      ['Prato executivo', 'Pratos', 2500, '🍽️', null],
      ['Filé à Parmegiana', 'Pratos', 5900, '🥩', null],
      ['Suco Natural 500ml', 'Bebidas', 1200, '🧃', null],
      ['Cerveja Artesanal', 'Bebidas', 1900, '🍺', null],
      ['X-Burguer', 'Lanches', 2200, '🍔', null],
      ['Batata Frita', 'Lanches', 1500, '🍟', null],
      ['Água mineral', 'Bebidas', 500, '💧', 'Água mineral'],
    ]) {
      await database.insert('produtos', {
        'nome': produto[0],
        'categoria': produto[1],
        'preco_centavos': produto[2],
        'emoji': produto[3],
        'ativo': 1,
        'estoque_id': produto[4] == null ? null : estoque[produto[4]],
        'consumo_por_unidade': 1.0,
      });
    }
  }

  static Future<void> _semearUsuarios(DatabaseExecutor database) async {
    final agora = DateTime.now().toIso8601String();
    for (final usuario in [
      ['Marina Lima', 'gerente', 'gerente'],
      ['Ana Souza', 'caixa', 'caixa'],
      ['João Santos', 'estoquista', 'estoquista'],
      ['Pedro Alves', 'garcom', 'garcom'],
    ]) {
      await database.insert('usuarios', {
        'nome': usuario[0],
        'login': usuario[1],
        'senha_hash': gerarHashSenha('hotmix123'),
        'perfil': usuario[1],
        'ativo': 1,
        'criado_em': agora,
      });
    }
  }
}
