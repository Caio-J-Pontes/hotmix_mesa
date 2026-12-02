import 'package:flutter/material.dart';

import '../core/eventos.dart';
import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/caixa_repo.dart';
import '../data/relatorio_repo.dart';

class RelatoriosScreen extends StatefulWidget {
  const RelatoriosScreen({super.key});

  @override
  State<RelatoriosScreen> createState() => _RelatoriosScreenState();
}

class _RelatoriosScreenState extends State<RelatoriosScreen> {
  final _repo = RelatorioRepo();
  String _periodo = 'hoje';
  DateTime _inicio = DateTime.now();
  DateTime _fim = DateTime.now();
  late Future<VendasPeriodo> _vendas;
  late Future<List<CaixaFechado>> _fechamentos;

  @override
  void initState() {
    super.initState();
    _ajustarDatas();
    _carregar();
    dadosAlterados.addListener(_aoMudar);
  }

  @override
  void dispose() {
    dadosAlterados.removeListener(_aoMudar);
    super.dispose();
  }

  void _ajustarDatas() {
    final hoje = DateTime.now();
    _fim = DateTime(hoje.year, hoje.month, hoje.day);
    _inicio = switch (_periodo) {
      '7dias' => _fim.subtract(const Duration(days: 6)),
      'mes' => DateTime(_fim.year, _fim.month),
      _ => _fim,
    };
  }

  void _carregar() {
    _vendas = _repo.vendas(inicio: _inicio, fim: _fim);
    _fechamentos = _repo.fechamentos();
  }

  void _aoMudar() {
    if (mounted) setState(_carregar);
  }

  void _trocarPeriodo(String periodo) {
    setState(() {
      _periodo = periodo;
      if (periodo != 'personalizado') _ajustarDatas();
      _carregar();
    });
    if (periodo == 'personalizado') _selecionarDatas();
  }

  Future<void> _selecionarDatas() async {
    final inicio = await showDatePicker(
      context: context,
      initialDate: _inicio,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (inicio == null || !mounted) return;
    final fim = await showDatePicker(
      context: context,
      initialDate: _fim.isBefore(inicio) ? inicio : _fim,
      firstDate: inicio,
      lastDate: DateTime.now(),
    );
    if (fim == null || !mounted) return;
    setState(() {
      _inicio = inicio;
      _fim = fim;
      _carregar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final perfil = Sessao.instancia.usuarioLogado.value?.perfil ?? '';
    if (!podeAcessar(perfil, Recurso.relatorios)) {
      return const Scaffold(
        body: Center(child: Text('Seu perfil não pode acessar relatórios.')),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Relatórios')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('Vendas por período',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Cores.verde)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _periodo,
              decoration: const InputDecoration(labelText: 'Período'),
              items: const [
                DropdownMenuItem(value: 'hoje', child: Text('Hoje')),
                DropdownMenuItem(value: '7dias', child: Text('Últimos 7 dias')),
                DropdownMenuItem(value: 'mes', child: Text('Este mês')),
                DropdownMenuItem(
                    value: 'personalizado',
                    child: Text('Intervalo personalizado')),
              ],
              onChanged: (valor) {
                if (valor != null) _trocarPeriodo(valor);
              },
            ),
            if (_periodo == 'personalizado')
              TextButton.icon(
                onPressed: _selecionarDatas,
                icon: const Icon(Icons.date_range),
                label: Text('${_data(_inicio)} a ${_data(_fim)}'),
              ),
            const SizedBox(height: 12),
            FutureBuilder<VendasPeriodo>(
              future: _vendas,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text('Erro no relatório: ${snap.error}')));
                }
                if (!snap.hasData) {
                  return const LinearProgressIndicator();
                }
                final vendas = snap.data!;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(brl(vendas.totalCentavos),
                            style: const TextStyle(
                                fontSize: 28,
                                color: Cores.verde,
                                fontWeight: FontWeight.w800)),
                        Text('${vendas.pedidos} pedidos concluídos'),
                        if (vendas.pedidos == 0)
                          const Text('Nenhuma venda confirmada neste período.'),
                        const Divider(),
                        _linha('Dinheiro', vendas.dinheiroCentavos),
                        _linha('Pix', vendas.pixCentavos),
                        _linha('Débito', vendas.debitoCentavos),
                        _linha('Crédito', vendas.creditoCentavos),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            const Text('Fechamentos de caixa',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Cores.verde)),
            const SizedBox(height: 8),
            FutureBuilder<List<CaixaFechado>>(
              future: _fechamentos,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Text('Erro nos fechamentos: ${snap.error}');
                }
                if (!snap.hasData) {
                  return const LinearProgressIndicator();
                }
                final fechamentos = snap.data!;
                if (fechamentos.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Nenhum fechamento registrado.'),
                    ),
                  );
                }
                return Column(
                  children: fechamentos
                      .map((caixa) => Card(
                            child: ListTile(
                              title: Text(
                                  'Caixa #${caixa.id} • ${caixa.operador}'),
                              subtitle: Text(
                                  'Abertura: ${_formatarDataHora(caixa.abertoEm)}\nFechamento: ${_formatarDataHora(caixa.fechadoEm!)}\nEsperado: ${brl(caixa.esperadoCentavos)} • Contado: ${brl(caixa.contadoCentavos)}\nDiferença: ${brl(caixa.diferencaCentavos)}'),
                              onTap: () => showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                builder: (_) =>
                                    _DetalheFechamentoSheet(caixaId: caixa.id),
                              ),
                            ),
                          ))
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _linha(String titulo, int valor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(titulo), Text(brl(valor))],
        ),
      );

  String _data(DateTime data) =>
      '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}/${data.year}';
}

class _DetalheFechamentoSheet extends StatelessWidget {
  final int caixaId;

  const _DetalheFechamentoSheet({required this.caixaId});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: FutureBuilder<DetalheFechamento?>(
            future: RelatorioRepo().detalheFechamento(caixaId),
            builder: (context, snap) {
              if (snap.hasError) {
                return Text('Erro ao carregar fechamento: ${snap.error}');
              }
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (!snap.hasData) {
                return const Text('Fechamento não encontrado.');
              }
              final detalhe = snap.data!;
              final caixa = detalhe.caixa;
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Fechamento #${caixa.id}',
                        style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Cores.verde)),
                    const SizedBox(height: 8),
                    Text('Operador: ${caixa.operador}'),
                    Text('Abertura: ${_formatarDataHora(caixa.abertoEm)}'),
                    Text('Fechamento: ${_formatarDataHora(caixa.fechadoEm!)}'),
                    const Divider(),
                    _linha('Esperado', caixa.esperadoCentavos),
                    _linha('Contado', caixa.contadoCentavos),
                    _linha('Diferença', caixa.diferencaCentavos),
                    if (caixa.justificativa != null)
                      Text('Justificativa: ${caixa.justificativa}'),
                    const Divider(),
                    _linha('Dinheiro recebido', detalhe.dinheiroCentavos),
                    _linha('Pix', detalhe.pixCentavos),
                    _linha('Débito', detalhe.debitoCentavos),
                    _linha('Crédito', detalhe.creditoCentavos),
                    const Divider(),
                    const Text('Movimentações manuais',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    if (detalhe.movimentos.isEmpty)
                      const Text('Nenhuma movimentação.')
                    else
                      for (final movimento in detalhe.movimentos)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                              '${movimento.tipo.toUpperCase()} • ${brl(movimento.valorCentavos)}'),
                          subtitle: Text(
                              '${_formatarDataHora(movimento.criadoEm)} • ${movimento.descricao} • ${movimento.usuario}'),
                        ),
                  ],
                ),
              );
            },
          ),
        ),
      );

  Widget _linha(String titulo, int valor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(titulo), Text(brl(valor))],
        ),
      );
}

String _formatarDataHora(DateTime data) =>
    '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}/${data.year} ${data.hour.toString().padLeft(2, '0')}:${data.minute.toString().padLeft(2, '0')}';
