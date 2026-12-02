import 'package:flutter/material.dart';

import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/estoque_repo.dart';

class HistoricoEstoqueScreen extends StatelessWidget {
  const HistoricoEstoqueScreen({super.key});

  static String _dois(int n) => n.toString().padLeft(2, '0');
  static String _fmt(DateTime d) =>
      '${_dois(d.day)}/${_dois(d.month)}/${d.year} ${_dois(d.hour)}:${_dois(d.minute)}';

  @override
  Widget build(BuildContext context) {
    final perfil = Sessao.instancia.usuarioLogado.value?.perfil ?? '';
    if (!podeAcessar(perfil, Recurso.estoque)) {
      return const Scaffold(
        body: Center(child: Text('Seu perfil não pode acessar o histórico.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
          title: const Text('Movimentações',
              style: TextStyle(fontWeight: FontWeight.w800))),
      body: FutureBuilder<List<MovimentoEstoque>>(
        future: EstoqueRepo().historico(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Erro ao carregar: ${snap.error}'));
          }
          final lista = snap.data!;
          if (lista.isEmpty) {
            return const Center(child: Text('Nenhuma movimentação ainda.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: lista.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, k) {
              final m = lista[k];
              final entrada = m.tipo == 'entrada';
              final cor = entrada ? Cores.sucesso : Cores.erro;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: entrada ? Cores.sucessoBg : Cores.erroBg,
                    child: Icon(
                        entrada ? Icons.arrow_downward : Icons.arrow_upward,
                        color: cor,
                        size: 20),
                  ),
                  title: Text(m.nomeItem,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle:
                      Text('${_fmt(m.criadoEm)}\n${m.usuario} • ${m.motivo}'),
                  trailing: Text(
                      '${entrada ? '+' : '-'}${fmtQtd(m.quantidade)} ${m.unidade}',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, color: cor)),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
