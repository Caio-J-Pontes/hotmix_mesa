import 'package:flutter/material.dart';

import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import 'produtos_screen.dart';
import 'relatorios_screen.dart';
import 'usuarios_screen.dart';

class MaisScreen extends StatelessWidget {
  const MaisScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final usuario = Sessao.instancia.usuarioLogado.value!;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Mais', style: TextStyle(
              fontSize: 26, fontWeight: FontWeight.w800, color: Cores.verde)),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(usuario.nome),
            subtitle: Text(usuario.login),
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
          ),
          if (podeAcessar(usuario.perfil, Recurso.usuarios))
            ListTile(
              leading: const Icon(Icons.people_outline),
              title: const Text('Usuários'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const UsuariosScreen()),
              ),
            ),
          if (podeAcessar(usuario.perfil, Recurso.produtos))
            ListTile(
              leading: const Icon(Icons.restaurant_menu),
              title: const Text('Produtos'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const ProdutosScreen()),
              ),
            ),
          if (podeAcessar(usuario.perfil, Recurso.relatorios))
            ListTile(
              leading: const Icon(Icons.bar_chart_outlined),
              title: const Text('Relatórios'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const RelatoriosScreen()),
              ),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Sair'),
            onTap: () {
              Sessao.instancia.encerrar();
            },
          ),
        ],
      ),
    );
  }
}
