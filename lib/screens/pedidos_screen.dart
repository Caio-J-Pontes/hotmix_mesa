import 'package:flutter/material.dart';

import '../core/eventos.dart';
import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/pedido_repo.dart';
import 'pedido_detalhe_screen.dart';

class PedidosScreen extends StatefulWidget {
  const PedidosScreen({super.key});

  @override
  State<PedidosScreen> createState() => _PedidosScreenState();
}

class _PedidosScreenState extends State<PedidosScreen> {
  String? _status;
  String _periodo = 'todos';
  late Future<List<Pedido>> _pedidos;

  @override
  void initState() {
    super.initState();
    _pedidos = _carregar();
    dadosAlterados.addListener(_aoMudar);
  }

  @override
  void dispose() {
    dadosAlterados.removeListener(_aoMudar);
    super.dispose();
  }

  void _aoMudar() {
    if (mounted) _recarregar();
  }

  DateTime? get _inicio => switch (_periodo) {
        'hoje' => DateTime.now(),
        '7dias' => DateTime.now().subtract(const Duration(days: 6)),
        _ => null,
      };

  Future<List<Pedido>> _carregar() {
    final inicio = _inicio;
    return PedidoRepo().listar(
      status: _status,
      inicio: inicio == null
          ? null
          : DateTime(inicio.year, inicio.month, inicio.day),
      fim: _periodo == 'hoje' ? DateTime.now() : null,
    );
  }

  void _recarregar() => setState(() => _pedidos = _carregar());

  Future<void> _novoPedido() async {
    final usuario = Sessao.instancia.usuarioLogado.value;
    if (usuario == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Faça login para criar um pedido.')));
      return;
    }
    try {
      final id = await PedidoRepo().criar(usuarioId: usuario.id);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PedidoDetalheScreen(pedidoId: id)),
      );
      _recarregar();
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não foi possível: $erro')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final perfil = Sessao.instancia.usuarioLogado.value?.perfil ?? '';
    if (!podeAcessar(perfil, Recurso.pedidos)) {
      return const SafeArea(
          child: Center(child: Text('Seu perfil não pode acessar pedidos.')));
    }
    return SafeArea(
        child: FutureBuilder<List<Pedido>>(
          future: _pedidos,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('Erro ao carregar: ${snap.error}'));
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final pedidos = snap.data!;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Row(children: [
                  const Expanded(
                    child: Text('Pedidos',
                        style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: Cores.verde)),
                  ),
                  IconButton.filled(
                    onPressed: _novoPedido,
                    icon: const Icon(Icons.add),
                    tooltip: 'Novo pedido',
                  ),
                ]),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _periodo,
                  decoration:
                      const InputDecoration(labelText: 'Período'),
                  items: const [
                    DropdownMenuItem(value: 'todos', child: Text('Todas as datas')),
                    DropdownMenuItem(value: 'hoje', child: Text('Hoje')),
                    DropdownMenuItem(
                        value: '7dias', child: Text('Últimos 7 dias')),
                  ],
                  onChanged: (valor) {
                    if (valor != null) {
                      _periodo = valor;
                      _recarregar();
                    }
                  },
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _filtro('Todos', null),
                    _filtro('Pendentes', 'pendente'),
                    _filtro('Em andamento', 'em_andamento'),
                    _filtro('Concluídos', 'concluido'),
                    _filtro('Cancelados', 'cancelado'),
                  ]),
                ),
                const SizedBox(height: 12),
                if (pedidos.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('Nenhum pedido encontrado.')),
                    ),
                  )
                else
                  ...pedidos.map(
                    (pedido) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text('Pedido #${pedido.id} • ${_statusLabel(pedido.status)}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                            '${_data(pedido.criadoEm)} • ${pedido.usuario} • ${pedido.quantidadeItens} itens'),
                        trailing: Text(brl(pedido.totalCentavos),
                            style: const TextStyle(
                                color: Cores.verde,
                                fontWeight: FontWeight.w800)),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                PedidoDetalheScreen(pedidoId: pedido.id),
                          ),
                        ).then((_) => _recarregar()),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
  }

  Widget _filtro(String titulo, String? status) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(titulo),
          selected: _status == status,
          onSelected: (_) {
            _status = status;
            _recarregar();
          },
        ),
      );

  String _statusLabel(String status) => switch (status) {
        'pendente' => 'Pendente',
        'em_andamento' => 'Em andamento',
        'concluido' => 'Concluído',
        _ => 'Cancelado',
      };

  String _data(DateTime data) =>
      '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')} ${data.hour.toString().padLeft(2, '0')}:${data.minute.toString().padLeft(2, '0')}';
}
