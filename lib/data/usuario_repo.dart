import 'package:sqflite/sqflite.dart';

import '../core/eventos.dart';
import '../core/senha.dart';
import 'database.dart';

class Usuario {
  final int id;
  final String nome;
  final String login;
  final String perfil;
  final bool ativo;

  const Usuario({
    required this.id,
    required this.nome,
    required this.login,
    required this.perfil,
    required this.ativo,
  });

  factory Usuario.fromMap(Map<String, Object?> mapa) => Usuario(
        id: mapa['id'] as int,
        nome: mapa['nome'] as String,
        login: mapa['login'] as String,
        perfil: mapa['perfil'] as String,
        ativo: mapa['ativo'] == 1,
      );
}

class UsuarioRepo {
  Future<Usuario?> autenticar(String login, String senha) async {
    final database = await AppDatabase.instance.db;
    final usuarios = await database.query(
      'usuarios',
      where: 'login = ? AND ativo = 1',
      whereArgs: [login.trim()],
      limit: 1,
    );
    if (usuarios.isEmpty ||
        !verificarSenha(senha, usuarios.first['senha_hash'] as String)) {
      return null;
    }
    return Usuario.fromMap(usuarios.first);
  }

  Future<List<Usuario>> listar() async {
    final database = await AppDatabase.instance.db;
    final usuarios =
        await database.query('usuarios', orderBy: 'nome COLLATE NOCASE');
    return usuarios.map(Usuario.fromMap).toList();
  }

  Future<Usuario?> buscar(int id) async {
    return buscarPorId(id);
  }

  Future<Usuario?> buscarPorId(int id) async {
    final database = await AppDatabase.instance.db;
    final usuarios =
        await database.query('usuarios', where: 'id = ?', whereArgs: [id]);
    return usuarios.isEmpty ? null : Usuario.fromMap(usuarios.first);
  }

  Future<Usuario?> buscarPorLogin(String login) async {
    final loginLimpo = login.trim();
    if (loginLimpo.isEmpty) return null;
    final database = await AppDatabase.instance.db;
    final usuarios = await database.query(
      'usuarios',
      where: 'login = ?',
      whereArgs: [loginLimpo],
      limit: 1,
    );
    return usuarios.isEmpty ? null : Usuario.fromMap(usuarios.first);
  }

  Future<Usuario> criar({
    required String nome,
    required String login,
    required String senha,
    required String perfil,
  }) async {
    final nomeLimpo = nome.trim();
    final loginLimpo = login.trim();
    _validarCampos(nomeLimpo, loginLimpo, perfil);
    if (senha.trim().length < 6) {
      throw StateError('A senha deve ter pelo menos 6 caracteres.');
    }
    final database = await AppDatabase.instance.db;
    late int id;
    await database.transaction((txn) async {
      final existente = await txn.query('usuarios',
          where: 'login = ?', whereArgs: [loginLimpo], limit: 1);
      if (existente.isNotEmpty) throw StateError('Esse login já está em uso.');
      id = await txn.insert('usuarios', {
        'nome': nomeLimpo,
        'login': loginLimpo,
        'senha_hash': gerarHashSenha(senha),
        'perfil': perfil,
        'ativo': 1,
        'criado_em': DateTime.now().toIso8601String(),
      });
    });
    notificarMudanca();
    return (await buscarPorId(id))!;
  }

  Future<void> atualizar({
    required int id,
    required String nome,
    required String login,
    required String perfil,
  }) =>
      editar(id: id, nome: nome, login: login, perfil: perfil);

  Future<void> editar({
    required int id,
    required String nome,
    required String login,
    required String perfil,
  }) async {
    final nomeLimpo = nome.trim();
    final loginLimpo = login.trim();
    _validarCampos(nomeLimpo, loginLimpo, perfil);
    final database = await AppDatabase.instance.db;
    await database.transaction((txn) async {
      final atual = await txn.query('usuarios',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (atual.isEmpty) throw StateError('Usuário não encontrado.');
      if (atual.first['perfil'] == 'gerente' &&
          atual.first['ativo'] == 1 &&
          perfil != 'gerente' &&
          await _outrosGerentesAtivos(txn, id) == 0) {
        throw StateError('O sistema precisa de pelo menos um gerente ativo.');
      }
      final duplicado = await txn.query('usuarios',
          where: 'login = ? AND id != ?',
          whereArgs: [loginLimpo, id],
          limit: 1);
      if (duplicado.isNotEmpty) throw StateError('Esse login já está em uso.');
      await txn.update(
        'usuarios',
        {'nome': nomeLimpo, 'login': loginLimpo, 'perfil': perfil},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
    notificarMudanca();
  }

  Future<void> alterarSenha(int id, String senha) async {
    if (senha.trim().length < 6) {
      throw StateError('A senha deve ter pelo menos 6 caracteres.');
    }
    final database = await AppDatabase.instance.db;
    final alterados = await database.update(
      'usuarios',
      {'senha_hash': gerarHashSenha(senha)},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (alterados == 0) throw StateError('Usuário não encontrado.');
    notificarMudanca();
  }

  Future<void> desativar(int id) async {
    final database = await AppDatabase.instance.db;
    await database.transaction((txn) async {
      final usuarios = await txn.query(
        'usuarios',
        where: 'id = ? AND ativo = 1',
        whereArgs: [id],
        limit: 1,
      );
      if (usuarios.isEmpty) {
        throw StateError('Usuário ativo não encontrado.');
      }
      if (usuarios.first['perfil'] == 'gerente' &&
          await _outrosGerentesAtivos(txn, id) == 0) {
        throw StateError('Não é possível desativar o único gerente ativo.');
      }
      await txn.update(
        'usuarios',
        {'ativo': 0},
        where: 'id = ? AND ativo = 1',
        whereArgs: [id],
      );
    });
    notificarMudanca();
  }

  Future<void> reativar(int id) async {
    final database = await AppDatabase.instance.db;
    final alterados = await database.update(
      'usuarios',
      {'ativo': 1},
      where: 'id = ? AND ativo = 0',
      whereArgs: [id],
    );
    if (alterados == 0) throw StateError('Usuário inativo não encontrado.');
    notificarMudanca();
  }

  Future<int> _outrosGerentesAtivos(DatabaseExecutor e, int idIgnorado) async {
    final linhas = await e.rawQuery(
      "SELECT COUNT(*) AS total FROM usuarios WHERE perfil = 'gerente' AND ativo = 1 AND id != ?",
      [idIgnorado],
    );
    return (linhas.first['total'] as num).toInt();
  }

  void _validarCampos(String nome, String login, String perfil) {
    if (nome.isEmpty) throw StateError('Informe o nome do usuário.');
    if (login.isEmpty) throw StateError('Informe o login do usuário.');
    if (!const ['gerente', 'caixa', 'estoquista', 'garcom'].contains(perfil)) {
      throw StateError('Perfil de usuário inválido.');
    }
  }
}
