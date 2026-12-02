import 'package:flutter/material.dart';

import '../core/eventos.dart';
import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/resumo_repo.dart';

class InicioScreen extends StatefulWidget {
  final VoidCallback onNovoPedido;
  final bool podeCriarPedido;

  const InicioScreen({
    required this.onNovoPedido,
    required this.podeCriarPedido,
    super.key,
  });

  @override
  State<InicioScreen> createState() => _InicioScreenState();
}

class _InicioScreenState extends State<InicioScreen> {
  late Future<ResumoInicio> _futuro = ResumoRepo().carregar();

  @override
  void initState() {
    super.initState();
    dadosAlterados.addListener(_aoMudar);
  }

  @override
  void dispose() {
    dadosAlterados.removeListener(_aoMudar);
    super.dispose();
  }

  void _aoMudar() {
    if (mounted) setState(() => _futuro = ResumoRepo().carregar());
  }

  Future<void> _atualizar() async {
    final carregamento = ResumoRepo().carregar();
    setState(() => _futuro = carregamento);
    await carregamento;
  }

  static const _dias = [
    'Segunda',
    'Terça',
    'Quarta',
    'Quinta',
    'Sexta',
    'Sábado',
    'Domingo'
  ];
  static const _meses = [
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez'
  ];

  @override
  Widget build(BuildContext context) {
    final hoje = DateTime.now();
    final data =
        '${_dias[hoje.weekday - 1]}-feira, ${hoje.day} de ${_meses[hoje.month - 1]} de ${hoje.year}';
    final usuario = Sessao.instancia.usuarioLogado.value;
    final verFinanceiro = podeAcessar(usuario?.perfil ?? '', Recurso.caixa);
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _atualizar,
        child: FutureBuilder<ResumoInicio>(
          future: _futuro,
          builder: (context, snap) {
            if (snap.hasError) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text('Não foi possível carregar o resumo: ${snap.error}'),
                ],
              );
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final resumo = snap.data!;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('Olá, ${usuario?.nome ?? ''}',
                    style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Cores.verde)),
                const SizedBox(height: 4),
                Text(data, style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 16),
                if (verFinanceiro) ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                        color: Cores.verde,
                        borderRadius: BorderRadius.circular(20)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Vendas hoje',
                              style: TextStyle(color: Colors.white70)),
                          const SizedBox(height: 6),
                          Text(brl(resumo.vendasHojeCentavos),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text('${resumo.pedidosHoje} pedidos concluídos',
                              style: const TextStyle(color: Colors.white70)),
                        ]),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(children: [
                  if (verFinanceiro) ...[
                    _card('Caixa', resumo.caixaAberto ? 'Aberto' : 'Fechado'),
                    const SizedBox(width: 12),
                  ],
                  _card('Estoque baixo', '${resumo.estoqueBaixo} itens',
                      cor: Cores.alerta),
                ]),
                if (verFinanceiro && resumo.caixaAberto) ...[
                  const SizedBox(height: 8),
                  Card(
                    child: ListTile(
                      leading:
                          const Icon(Icons.point_of_sale, color: Cores.verde),
                      title: Text('Operador: ${resumo.operadorCaixa}'),
                      subtitle: Text(
                          'Aberto desde ${_dataHora(resumo.caixaAbertoEm!)}'),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (widget.podeCriarPedido)
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: Cores.laranja),
                      onPressed: widget.onNovoPedido,
                      icon: const Icon(Icons.add),
                      label: const Text('Nova venda'),
                    ),
                  ),
                if (resumo.alertaEstoque != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                        color: Cores.alertaBg,
                        borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      const Icon(Icons.warning_amber_rounded,
                          color: Cores.alerta),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Atenção ao estoque',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: Cores.alerta)),
                              Text(resumo.alertaEstoque!,
                                  style: const TextStyle(
                                      color: Cores.alerta, fontSize: 12)),
                            ]),
                      ),
                    ]),
                  ),
                ],
                if (verFinanceiro)
                  if (resumo.ultimoFechamento case final fechamento?) ...[
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Último fechamento',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: Cores.verde)),
                            const SizedBox(height: 8),
                            Text(
                                '${_dataHora(fechamento.fechadoEm)} • Caixa #${fechamento.id}'),
                            _linha(
                                'Esperado', brl(fechamento.esperadoCentavos)),
                            _linha('Contado', brl(fechamento.contadoCentavos)),
                            _linha(
                                'Diferença', brl(fechamento.diferencaCentavos)),
                          ],
                        ),
                      ),
                    ),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _card(String titulo, String valor, {Color cor = Cores.verde}) =>
      Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo,
                  style: const TextStyle(color: Colors.black54, fontSize: 12)),
              const SizedBox(height: 6),
              Text(valor,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16, color: cor)),
            ]),
          ),
        ),
      );

  Widget _linha(String titulo, String valor) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(titulo), Text(valor)],
        ),
      );

  String _dataHora(DateTime data) =>
      '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}/${data.year} ${data.hour.toString().padLeft(2, '0')}:${data.minute.toString().padLeft(2, '0')}';
}
