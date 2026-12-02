import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/data/database.dart';
import 'package:hotmix_mesa/data/usuario_repo.dart';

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

  test('autenticação rejeita senha incorreta e usuário inativo', () async {
    final repo = UsuarioRepo();
    expect(await repo.autenticar('gerente', 'incorreta'), isNull);
    final gerente = await repo.autenticar('gerente', 'hotmix123');
    expect(gerente?.perfil, 'gerente');

    final inativo = await repo.criar(
      nome: 'Usuário Inativo',
      login: 'usuario_inativo',
      senha: 'senha-forte',
      perfil: 'caixa',
    );
    await repo.desativar(inativo.id);
    expect(await repo.autenticar('usuario_inativo', 'senha-forte'), isNull);
  });

  test('cadastro armazena hash e impede login duplicado', () async {
    final repo = UsuarioRepo();
    final usuario = await repo.criar(
      nome: 'Pessoa de Teste',
      login: 'teste',
      senha: 'senha-forte',
      perfil: 'caixa',
    );
    final linha = (await database.query(
      'usuarios',
      where: 'id = ?',
      whereArgs: [usuario.id],
    ))
        .single;

    expect(linha['senha_hash'], isNot('senha-forte'));
    expect((linha['senha_hash'] as String).split(':'), hasLength(2));
    await expectLater(
      repo.criar(
        nome: 'Outra Pessoa',
        login: 'teste',
        senha: 'senha-forte',
        perfil: 'caixa',
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('busca por id e login, edita cadastro e troca senha', () async {
    final repo = UsuarioRepo();
    final usuario = await repo.criar(
      nome: 'Pessoa de Teste',
      login: 'pessoa_teste',
      senha: 'senha-antiga',
      perfil: 'garcom',
    );

    expect((await repo.buscarPorId(usuario.id))?.nome, 'Pessoa de Teste');
    expect((await repo.buscarPorLogin(' pessoa_teste '))?.id, usuario.id);
    expect(await repo.buscarPorLogin(''), isNull);

    await repo.editar(
      id: usuario.id,
      nome: 'Pessoa Editada',
      login: 'pessoa_editada',
      perfil: 'caixa',
    );
    expect(await repo.buscarPorLogin('pessoa_teste'), isNull);
    expect((await repo.buscarPorId(usuario.id))?.perfil, 'caixa');
    expect(
      await repo.autenticar('pessoa_editada', 'senha-antiga'),
      isNotNull,
    );

    await repo.alterarSenha(usuario.id, 'senha-nova');
    expect(await repo.autenticar('pessoa_editada', 'senha-antiga'), isNull);
    expect(
      await repo.autenticar('pessoa_editada', 'senha-nova'),
      isNotNull,
    );
  });

  test('não permite desativar o único gerente ativo', () async {
    final repo = UsuarioRepo();
    final gerente = (await repo.buscarPorLogin('gerente'))!;

    await expectLater(
      repo.desativar(gerente.id),
      throwsA(
        isA<StateError>().having(
          (erro) => erro.message,
          'message',
          'Não é possível desativar o único gerente ativo.',
        ),
      ),
    );

    final segundoGerente = await repo.criar(
      nome: 'Segundo Gerente',
      login: 'segundo_gerente',
      senha: 'senha-forte',
      perfil: 'gerente',
    );
    expect(segundoGerente.perfil, 'gerente');
    await repo.desativar(gerente.id);
    expect((await repo.buscarPorId(gerente.id))?.ativo, isFalse);
  });

  test('não permite rebaixar o único gerente ativo', () async {
    final repo = UsuarioRepo();
    final gerente = (await repo.buscarPorLogin('gerente'))!;

    await expectLater(
      repo.editar(
        id: gerente.id,
        nome: gerente.nome,
        login: gerente.login,
        perfil: 'caixa',
      ),
      throwsA(
        isA<StateError>().having(
          (erro) => erro.message,
          'message',
          'O sistema precisa de pelo menos um gerente ativo.',
        ),
      ),
    );
    expect((await repo.buscarPorId(gerente.id))?.perfil, 'gerente');
  });

  test('reativar usuário permite autenticar novamente', () async {
    final repo = UsuarioRepo();
    final usuario = await repo.criar(
      nome: 'Usuário Reativado',
      login: 'usuario_reativado',
      senha: 'senha-forte',
      perfil: 'caixa',
    );

    await repo.desativar(usuario.id);
    expect(await repo.autenticar('usuario_reativado', 'senha-forte'), isNull);

    await repo.reativar(usuario.id);
    expect(
      await repo.autenticar('usuario_reativado', 'senha-forte'),
      isNotNull,
    );
  });
}
