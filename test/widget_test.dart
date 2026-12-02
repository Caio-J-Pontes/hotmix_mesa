import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hotmix_mesa/core/sessao.dart';
import 'package:hotmix_mesa/data/database.dart';
import 'package:hotmix_mesa/data/usuario_repo.dart';
import 'package:hotmix_mesa/main.dart';
import 'package:hotmix_mesa/screens/historico_estoque_screen.dart';
import 'package:hotmix_mesa/screens/produtos_screen.dart';

void main() {
  testWidgets('HotMixApp abre na tela de login', (WidgetTester tester) async {
    await tester.pumpWidget(const HotMixApp());

    expect(find.text('Hot Mix'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  testWidgets('garcom ve somente as abas autorizadas',
      (WidgetTester tester) async {
    Sessao.instancia.iniciar(const Usuario(
      id: 1,
      nome: 'Garcom Teste',
      login: 'garcom_teste',
      perfil: 'garcom',
      ativo: true,
    ));
    addTearDown(Sessao.instancia.encerrar);

    await tester.pumpWidget(const HotMixApp());
    await tester.pump();

    expect(find.text('Vendas'), findsOneWidget);
    expect(find.text('Caixa'), findsNothing);
    expect(find.text('Estoque'), findsNothing);

    await tester.tap(find.text('Mais').first);
    await tester.pumpAndSettle();
    expect(find.text('Usuários'), findsNothing);
    expect(find.text('Relatórios'), findsNothing);
    expect(find.text('Sair'), findsOneWidget);
  });

  testWidgets('gerente acessa o menu de usuários', (WidgetTester tester) async {
    Sessao.instancia.iniciar(const Usuario(
      id: 1,
      nome: 'Gerente Teste',
      login: 'gerente_teste',
      perfil: 'gerente',
      ativo: true,
    ));
    addTearDown(Sessao.instancia.encerrar);

    await tester.pumpWidget(const HotMixApp());
    expect(find.text('Caixa'), findsOneWidget);
    expect(find.text('Vendas'), findsOneWidget);
    expect(find.text('Estoque'), findsOneWidget);
    await tester.tap(find.text('Mais').first);
    await tester.pumpAndSettle();

    expect(find.text('Usuários'), findsOneWidget);
    expect(find.text('Produtos'), findsOneWidget);
    expect(find.text('Relatórios'), findsOneWidget);
    expect(find.text('Sair'), findsOneWidget);
  });

  testWidgets('caixa acessa relatórios pelo menu Mais',
      (WidgetTester tester) async {
    Sessao.instancia.iniciar(const Usuario(
      id: 2,
      nome: 'Caixa Teste',
      login: 'caixa_teste',
      perfil: 'caixa',
      ativo: true,
    ));
    addTearDown(Sessao.instancia.encerrar);

    await tester.pumpWidget(const HotMixApp());
    expect(find.text('Caixa'), findsOneWidget);
    expect(find.text('Vendas'), findsOneWidget);
    expect(find.text('Estoque'), findsNothing);
    await tester.tap(find.text('Mais').first);
    await tester.pumpAndSettle();

    expect(find.text('Relatórios'), findsOneWidget);
    expect(find.text('Usuários'), findsNothing);
  });

  testWidgets('estoquista acessa estoque e produtos; garcom não abre histórico',
      (WidgetTester tester) async {
    Sessao.instancia.iniciar(const Usuario(
      id: 3,
      nome: 'Estoquista Teste',
      login: 'estoquista_teste',
      perfil: 'estoquista',
      ativo: true,
    ));
    addTearDown(Sessao.instancia.encerrar);

    await tester.pumpWidget(const HotMixApp());
    expect(find.text('Estoque'), findsOneWidget);
    expect(find.text('Caixa'), findsNothing);
    expect(find.text('Vendas'), findsNothing);
    await tester.tap(find.text('Mais').first);
    await tester.pumpAndSettle();
    expect(find.text('Produtos'), findsOneWidget);
    expect(find.text('Relatórios'), findsNothing);

    Sessao.instancia.iniciar(const Usuario(
      id: 4,
      nome: 'Garcom Teste',
      login: 'garcom_teste',
      perfil: 'garcom',
      ativo: true,
    ));
    await tester.pumpWidget(
      const MaterialApp(home: HistoricoEstoqueScreen()),
    );
    expect(
        find.text('Seu perfil não pode acessar o histórico.'), findsOneWidget);
  });

  testWidgets('Produtos nega acesso ao garçom com Scaffold e AppBar',
      (WidgetTester tester) async {
    Sessao.instancia.iniciar(const Usuario(
      id: 4,
      nome: 'Garcom Teste',
      login: 'garcom_teste',
      perfil: 'garcom',
      ativo: true,
    ));
    addTearDown(Sessao.instancia.encerrar);

    await tester.pumpWidget(
      const MaterialApp(home: ProdutosScreen()),
    );

    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Produtos'),
      ),
      findsOneWidget,
    );
    expect(
      find.text('Seu perfil não pode acessar produtos.'),
      findsOneWidget,
    );
  });

  testWidgets('Produtos mostra itens para gerente com banco em memória',
      (WidgetTester tester) async {
    Sessao.instancia.iniciar(const Usuario(
      id: 1,
      nome: 'Gerente Teste',
      login: 'gerente',
      perfil: 'gerente',
      ativo: true,
    ));
    addTearDown(Sessao.instancia.encerrar);

    await tester.runAsync(() async {
      sqfliteFfiInit();
      final database = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 3,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, version) => AppDatabase.criarSchema(db, version),
        ),
      );
      AppDatabase.instance.definirBancoTeste(database);
    });
    addTearDown(() async {
      await tester.runAsync(() => AppDatabase.instance.fechar());
    });

    await tester.pumpWidget(
      const MaterialApp(home: ProdutosScreen()),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();

    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Hambúrguer'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Hambúrguer'), findsOneWidget);
  });
}
