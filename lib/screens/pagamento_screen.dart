import 'package:flutter/material.dart';

import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/pedido_repo.dart';
import 'caixa_screen.dart';

class PagamentoScreen extends StatefulWidget {
  final int pedidoId;

  const PagamentoScreen({required this.pedidoId, super.key});

  @override
  State<PagamentoScreen> createState() => _PagamentoScreenState();
}

class _PagamentoScreenState extends State<PagamentoScreen> {
  late final Future<int?> _total = PedidoRepo().totalDosItens(widget.pedidoId);
  String _forma = 'dinheiro';
  bool _confirmando = false;
  bool _semCaixa = false;
  String? _erro;

  Future<void> _confirmar() async {
    final usuario = Sessao.instancia.usuarioLogado.value;
    if (usuario == null) {
      setState(() => _erro = 'Faça login para confirmar o pagamento.');
      return;
    }
    setState(() {
      _confirmando = true;
      _erro = null;
    });
    try {
      await PedidoRepo().finalizarPedido(
        pedidoId: widget.pedidoId,
        usuarioId: usuario.id,
        perfil: usuario.perfil,
        formaPagamento: _forma,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (erro) {
      if (mounted) {
        setState(() {
          _erro = erro.toString().replaceFirst('Bad state: ', '');
          _semCaixa = _erro == 'Não existe caixa aberto.';
          _confirmando = false;
        });
      }
    }
  }

  Future<void> _abrirCaixa() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CaixaScreen(standalone: true)),
    );
    if (mounted) {
      setState(() {
        _erro = null;
        _semCaixa = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pagamento')),
        body: !podeAcessar(Sessao.instancia.usuarioLogado.value?.perfil ?? '',
                Recurso.pagamento)
            ? const Center(
                child: Text('Seu perfil não pode acessar pagamentos.'))
            : FutureBuilder<int?>(
                future: _total,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(
                        child: Text('Erro ao carregar: ${snap.error}'));
                  }
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final total = snap.data;
                  if (total == null) {
                    return const Center(child: Text('Pedido não encontrado.'));
                  }
                  return ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Text('Pedido #${widget.pedidoId}'),
                              const SizedBox(height: 8),
                              const Text('Total a pagar'),
                              Text(brl(total),
                                  style: const TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.w800,
                                      color: Cores.verde)),
                            ],
                          ),
                        ),
                      ),
                      if (total == 0) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'O pedido não tem itens para receber pagamento.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 20),
                      const Text('Forma de pagamento',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _formaChip('dinheiro', 'Dinheiro'),
                          _formaChip('pix', 'Pix'),
                          _formaChip('debito', 'Débito'),
                          _formaChip('credito', 'Crédito'),
                        ],
                      ),
                      if (_erro != null) ...[
                        const SizedBox(height: 8),
                        Text(_erro!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Cores.erro)),
                      ],
                      if (_semCaixa) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _abrirCaixa,
                          icon: const Icon(Icons.point_of_sale),
                          label: const Text('Abrir caixa'),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed:
                            _confirmando || total <= 0 ? null : _confirmar,
                        child: _confirmando
                            ? const CircularProgressIndicator()
                            : const Text('Confirmar pagamento'),
                      ),
                    ],
                  );
                },
              ),
      );

  Widget _formaChip(String valor, String texto) => ChoiceChip(
        label: Text(texto),
        selected: _forma == valor,
        onSelected: _confirmando ? null : (_) => setState(() => _forma = valor),
      );
}
