import 'dart:async';

import 'package:flutter/material.dart';

import '../core/eventos.dart';
import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/pedido_repo.dart';
import '../data/produto_repo.dart';
import 'pagamento_screen.dart';

class PedidoDetalheScreen extends StatefulWidget {
  final int pedidoId;

  const PedidoDetalheScreen({required this.pedidoId, super.key});

  @override
  State<PedidoDetalheScreen> createState() => _PedidoDetalheScreenState();
}

class _PedidoDetalheScreenState extends State<PedidoDetalheScreen> {
  final _busca = TextEditingController();
  String? _categoria;
  late Future<Pedido?> _pedido;
  late Future<List<ItemPedido>> _itens;
  late final Future<List<Produto>> _produtos;
  late Future<bool> _podeEstornar;

  @override
  void initState() {
    super.initState();
    _produtos = ProdutoRepo().listar(ativo: true);
    _carregar();
    dadosAlterados.addListener(_aoMudar);
  }

  @override
  void dispose() {
    dadosAlterados.removeListener(_aoMudar);
    _busca.dispose();
    super.dispose();
  }

  void _carregar() {
    _pedido = PedidoRepo().buscar(widget.pedidoId);
    _itens = PedidoRepo().itens(widget.pedidoId);
    _podeEstornar = PedidoRepo().podeEstornarPedido(widget.pedidoId);
  }

  void _aoMudar() {
    if (mounted) setState(_carregar);
  }

  Future<void> _adicionar(Produto produto) async {
    try {
      await PedidoRepo().adicionarItem(
        pedidoId: widget.pedidoId,
        produtoId: produto.id,
      );
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não foi possível: $erro')));
      }
    }
  }

  Future<void> _alterarQuantidade(ItemPedido item, double quantidade) async {
    try {
      if (quantidade <= 0) {
        await PedidoRepo()
            .removerItem(pedidoId: widget.pedidoId, itemId: item.id);
      } else {
        await PedidoRepo().definirQuantidade(
          pedidoId: widget.pedidoId,
          itemId: item.id,
          quantidade: quantidade,
        );
      }
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não foi possível: $erro')));
      }
    }
  }

  Future<void> _iniciarPreparo() async {
    try {
      await PedidoRepo().iniciarPreparo(widget.pedidoId);
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não foi possível: $erro')));
      }
    }
  }

  Future<void> _cancelar() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancelar pedido?'),
        content: const Text('O pedido será cancelado sem pagamento.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Voltar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancelar pedido')),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await PedidoRepo().cancelar(widget.pedidoId);
      if (mounted) Navigator.pop(context);
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não foi possível: $erro')));
      }
    }
  }

  Future<void> _receberPagamento() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PagamentoScreen(pedidoId: widget.pedidoId),
      ),
    );
  }

  Future<void> _estornar() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Estornar pedido?'),
        content: const Text(
            'O pagamento será estornado e os itens voltarão ao estoque.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Voltar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Estornar pedido')),
        ],
      ),
    );
    if (confirmar != true) return;
    final usuario = Sessao.instancia.usuarioLogado.value;
    if (usuario == null) {
      _mensagem('Faça login para estornar o pedido.');
      return;
    }
    try {
      await PedidoRepo().estornarPedido(
        pedidoId: widget.pedidoId,
        usuarioId: usuario.id,
        perfil: usuario.perfil,
      );
      if (mounted) _mensagem('Pedido estornado.');
    } catch (erro) {
      if (mounted) {
        _mensagem('Não foi possível estornar: $erro');
      }
    }
  }

  void _mensagem(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) {
            unawaited(PedidoRepo().descartarSeVazio(widget.pedidoId));
          }
        },
        child: Scaffold(
          appBar: AppBar(title: Text('Pedido #${widget.pedidoId}')),
          body: !podeAcessar(Sessao.instancia.usuarioLogado.value?.perfil ?? '',
                  Recurso.pedidos)
              ? const Center(
                  child: Text('Seu perfil não pode acessar pedidos.'),
                )
              : FutureBuilder<Pedido?>(
                  future: _pedido,
                  builder: (context, pedidoSnap) {
                    if (pedidoSnap.hasError) {
                      return Center(
                          child: Text(
                              'Erro ao carregar pedido: ${pedidoSnap.error}'));
                    }
                    final pedido = pedidoSnap.data;
                    if (pedido == null) {
                      return pedidoSnap.connectionState == ConnectionState.done
                          ? const Center(child: Text('Pedido não encontrado.'))
                          : const Center(child: CircularProgressIndicator());
                    }
                    final editavel = pedido.status == 'pendente' ||
                        pedido.status == 'em_andamento';
                    final podePagar = podeAcessar(
                        Sessao.instancia.usuarioLogado.value?.perfil ?? '',
                        Recurso.pagamento);
                    final podeEstornar = podeAcessar(
                        Sessao.instancia.usuarioLogado.value?.perfil ?? '',
                        Recurso.estorno);
                    return Column(
                      children: [
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          'Status: ${_statusLabel(pedido.status)}'),
                                      const SizedBox(height: 4),
                                      Text('Criado por ${pedido.usuario}'),
                                      const Divider(),
                                      FutureBuilder<List<ItemPedido>>(
                                        future: _itens,
                                        builder: (context, snap) {
                                          if (snap.hasError) {
                                            return Text(
                                                'Erro nos itens: ${snap.error}');
                                          }
                                          if (!snap.hasData) {
                                            return const LinearProgressIndicator();
                                          }
                                          if (snap.data!.isEmpty) {
                                            return const Padding(
                                              padding: EdgeInsets.symmetric(
                                                  vertical: 12),
                                              child: Text(
                                                  'Adicione produtos ao pedido.'),
                                            );
                                          }
                                          return Column(
                                            children: [
                                              for (final item in snap.data!)
                                                ListTile(
                                                  contentPadding:
                                                      EdgeInsets.zero,
                                                  leading:
                                                      Text(item.emoji ?? '🍽️'),
                                                  title: Text(item.produto),
                                                  subtitle: Text(
                                                      '${_quantidade(item.quantidade)} × ${brl(item.precoUnitCentavos)}'),
                                                  trailing: editavel
                                                      ? Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            IconButton(
                                                              onPressed: () =>
                                                                  _alterarQuantidade(
                                                                      item,
                                                                      item.quantidade -
                                                                          1),
                                                              icon: const Icon(Icons
                                                                  .remove_circle_outline),
                                                            ),
                                                            Text(_quantidade(item
                                                                .quantidade)),
                                                            IconButton(
                                                              onPressed: () =>
                                                                  _alterarQuantidade(
                                                                      item,
                                                                      item.quantidade +
                                                                          1),
                                                              icon: const Icon(Icons
                                                                  .add_circle_outline),
                                                            ),
                                                            IconButton(
                                                              tooltip:
                                                                  'Remover item',
                                                              onPressed: () =>
                                                                  _alterarQuantidade(
                                                                      item, 0),
                                                              icon: const Icon(Icons
                                                                  .delete_outline),
                                                            ),
                                                          ],
                                                        )
                                                      : Text(brl(item
                                                          .subtotalCentavos)),
                                                ),
                                            ],
                                          );
                                        },
                                      ),
                                      const Divider(),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text('Subtotal'),
                                          Text(brl(pedido.subtotalCentavos)),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text('Total',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.w800)),
                                          Text(brl(pedido.totalCentavos),
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 20,
                                                  color: Cores.verde)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (editavel) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _busca,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Buscar produtos',
                                    prefixIcon: Icon(Icons.search),
                                  ),
                                ),
                                FutureBuilder<List<Produto>>(
                                  future: _produtos,
                                  builder: (context, snap) {
                                    if (snap.hasError) {
                                      return Text(
                                          'Erro ao carregar produtos: ${snap.error}');
                                    }
                                    if (!snap.hasData) {
                                      return const LinearProgressIndicator();
                                    }
                                    final todos = snap.data!;
                                    final categorias = todos
                                        .map((produto) => produto.categoria)
                                        .toSet()
                                        .toList()
                                      ..sort();
                                    final filtrados = todos.where((produto) {
                                      final busca =
                                          _busca.text.trim().toLowerCase();
                                      final combinaBusca = busca.isEmpty ||
                                          produto.nome
                                              .toLowerCase()
                                              .contains(busca) ||
                                          produto.categoria
                                              .toLowerCase()
                                              .contains(busca);
                                      return combinaBusca &&
                                          (_categoria == null ||
                                              produto.categoria == _categoria);
                                    }).toList();
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const SizedBox(height: 8),
                                        SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: Row(children: [
                                            _categoriaChip('Todas', null),
                                            for (final categoria in categorias)
                                              _categoriaChip(
                                                  categoria, categoria),
                                          ]),
                                        ),
                                        for (final produto in filtrados)
                                          ListTile(
                                            contentPadding: EdgeInsets.zero,
                                            leading:
                                                Text(produto.emoji ?? '🍽️'),
                                            title: Text(produto.nome),
                                            subtitle: Text(
                                                brl(produto.precoCentavos)),
                                            trailing: IconButton(
                                              onPressed: () =>
                                                  _adicionar(produto),
                                              icon: const Icon(Icons.add_circle,
                                                  color: Cores.verde),
                                            ),
                                          ),
                                        if (filtrados.isEmpty)
                                          const Padding(
                                            padding: EdgeInsets.all(16),
                                            child: Text(
                                                'Nenhum produto ativo encontrado para essa busca.'),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (editavel)
                          SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (pedido.quantidadeItens > 0 && podePagar)
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.icon(
                                        onPressed: _receberPagamento,
                                        icon:
                                            const Icon(Icons.payments_outlined),
                                        label: const Text('Receber pagamento'),
                                      ),
                                    ),
                                  const SizedBox(height: 8),
                                  Row(children: [
                                    if (pedido.status == 'pendente')
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _iniciarPreparo,
                                          child: const Text('Iniciar preparo'),
                                        ),
                                      ),
                                    if (pedido.status == 'pendente')
                                      const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: _cancelar,
                                        child: const Text('Cancelar'),
                                      ),
                                    ),
                                  ]),
                                ],
                              ),
                            ),
                          ),
                        if (!editavel &&
                            pedido.status == 'concluido' &&
                            podeEstornar)
                          SafeArea(
                            top: false,
                            child: FutureBuilder<bool>(
                              future: _podeEstornar,
                              builder: (context, snap) {
                                if (snap.hasError) {
                                  return Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Text(
                                        'Erro ao verificar o caixa do pagamento: ${snap.error}'),
                                  );
                                }
                                if (!snap.hasData) {
                                  return const LinearProgressIndicator();
                                }
                                if (!snap.data!) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: FilledButton.icon(
                                      onPressed: _estornar,
                                      icon: const Icon(Icons.undo),
                                      label: const Text('Estornar pedido'),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
        ),
      );

  Widget _categoriaChip(String texto, String? categoria) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(texto),
          selected: _categoria == categoria,
          onSelected: (_) => setState(() => _categoria = categoria),
        ),
      );

  String _statusLabel(String status) => switch (status) {
        'pendente' => 'Pendente',
        'em_andamento' => 'Em andamento',
        'concluido' => 'Concluído',
        _ => 'Cancelado',
      };

  String _quantidade(double valor) =>
      valor % 1 == 0 ? valor.toInt().toString() : valor.toString();
}
