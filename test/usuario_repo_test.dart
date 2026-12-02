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

  test('autenticação rejeita senha incorreta e usuário inativo', () async {
    final repo = UsuarioRepo();
    expect(await repo.autenticar('gerente', 'incorreta'), isNull);
    final gerente = await repo.autenticar('gerente', 'hotmix123');
    expect(gerente?.perfil, 'gerente');

    await repo.desativar(gerente!.id);
    expect(await repo.autenticar('gerente', 'hotmix123'), isNull);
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
}
