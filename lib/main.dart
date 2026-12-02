import 'package:flutter/material.dart';
import 'core/permissoes.dart';
import 'core/sessao.dart';
import 'core/theme.dart';
import 'data/database.dart';
import 'data/pedido_repo.dart';
import 'screens/caixa_screen.dart';
import 'screens/estoque_screen.dart';
import 'screens/inicio_screen.dart';
import 'screens/login_screen.dart';
import 'screens/mais_screen.dart';
import 'screens/pedido_detalhe_screen.dart';
import 'screens/pedidos_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Object? erro;
  try {
    await AppDatabase.instance.db;
  } catch (e) {
    erro = e;
  }
  runApp(erro == null ? const HotMixApp() : ErroInicializacaoApp(erro: erro));
}

class ErroInicializacaoApp extends StatelessWidget {
  final Object erro;

  const ErroInicializacaoApp({super.key, required this.erro});

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: temaApp(),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 48),
                  const SizedBox(height: 16),
                  const Text(
                    'Não foi possível abrir o banco de dados',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Feche e abra o aplicativo novamente. Se o erro continuar, reinstale o aplicativo.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  SelectableText('$erro'),
                ],
              ),
            ),
          ),
        ),
      );
}

class HotMixApp extends StatelessWidget {
  const HotMixApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Hot Mix',
        debugShowCheckedModeBanner: false,
        theme: temaApp(),
        home: const LoginGate(),
      );
}

class LoginGate extends StatelessWidget {
  const LoginGate({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Sessao.instancia.usuarioLogado,
        builder: (context, usuario, _) =>
            usuario == null ? const LoginScreen() : const Shell(),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;

  List<_Aba> _abas(String perfil) => [
        _Aba(
          titulo: 'Início',
          icone: Icons.home_outlined,
          iconeSelecionado: Icons.home,
          tela: InicioScreen(
            onNovoPedido: _novoPedido,
            podeCriarPedido: podeAcessar(perfil, Recurso.pedidos),
          ),
        ),
        if (podeAcessar(perfil, Recurso.caixa))
          const _Aba(
            titulo: 'Caixa',
            icone: Icons.point_of_sale_outlined,
            iconeSelecionado: Icons.point_of_sale,
            tela: CaixaScreen(),
          ),
        if (podeAcessar(perfil, Recurso.pedidos))
          const _Aba(
            titulo: 'Vendas',
            icone: Icons.receipt_long_outlined,
            iconeSelecionado: Icons.receipt_long,
            tela: PedidosScreen(),
          ),
        if (podeAcessar(perfil, Recurso.estoque))
          const _Aba(
            titulo: 'Estoque',
            icone: Icons.inventory_2_outlined,
            iconeSelecionado: Icons.inventory_2,
            tela: EstoqueScreen(),
          ),
        const _Aba(
          titulo: 'Mais',
          icone: Icons.more_horiz,
          iconeSelecionado: Icons.more_horiz,
          tela: MaisScreen(),
        ),
      ];

  Future<void> _novoPedido() async {
    final usuario = Sessao.instancia.usuarioLogado.value;
    if (usuario == null) return;
    if (!podeAcessar(usuario.perfil, Recurso.pedidos)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Seu perfil não pode criar pedidos.')));
      return;
    }
    try {
      final id = await PedidoRepo().criar(usuarioId: usuario.id);
      if (!mounted) return;
      final indicePedidos =
          _abas(usuario.perfil).indexWhere((aba) => aba.titulo == 'Vendas');
      setState(() => _i = indicePedidos);
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PedidoDetalheScreen(pedidoId: id)),
      );
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não foi possível: $erro')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final perfil = Sessao.instancia.usuarioLogado.value?.perfil;
    if (perfil == null) return const SizedBox.shrink();
    final abas = _abas(perfil);
    return Scaffold(
      body: IndexedStack(
        index: _i,
        children: abas.map((aba) => aba.tela).toList(),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (v) => setState(() => _i = v),
        backgroundColor: Colors.white,
        destinations: abas
            .map((aba) => NavigationDestination(
                  icon: Icon(aba.icone),
                  selectedIcon: Icon(aba.iconeSelecionado),
                  label: aba.titulo,
                ))
            .toList(),
      ),
    );
  }
}

class _Aba {
  final String titulo;
  final IconData icone;
  final IconData iconeSelecionado;
  final Widget tela;

  const _Aba({
    required this.titulo,
    required this.icone,
    required this.iconeSelecionado,
    required this.tela,
  });
}
