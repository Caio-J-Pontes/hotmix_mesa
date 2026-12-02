import 'package:flutter/material.dart';

import '../core/dinheiro.dart';
import '../core/eventos.dart';
import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/caixa_repo.dart';

class CaixaScreen extends StatefulWidget {
  final bool standalone;

  const CaixaScreen({this.standalone = false, super.key});

  @override
  State<CaixaScreen> createState() => _CaixaScreenState();
}

class _CaixaScreenState extends State<CaixaScreen> {
  final _repo = CaixaRepo();
  late Future<ResumoCaixa?> _caixa = _repo.buscarAberto();
  late Future<List<CaixaFechado>> _fechados = _repo.listarFechados(limite: 5);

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
    if (mounted) _recarregar();
  }

  void _recarregar() {
    setState(() {
      _caixa = _repo.buscarAberto();
      _fechados = _repo.listarFechados(limite: 5);
    });
  }

  Future<void> _abrirCaixa() async {
    final controller = TextEditingController();
    final texto = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Abrir caixa'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Fundo inicial (R\$)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Voltar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('Abrir')),
        ],
      ),
    );
    controller.dispose();
    if (texto == null) return;
    final valor = converterParaCentavos(texto);
    if (valor == null) {
      _mensagem('Informe um valor válido, como 100,00.');
      return;
    }
    final usuario = Sessao.instancia.usuarioLogado.value;
    if (usuario == null) {
      _mensagem('Faça login para abrir o caixa.');
      return;
    }
    try {
      await _repo.abrir(usuarioId: usuario.id, valorInicialCentavos: valor);
    } catch (erro) {
      _mensagem('Não foi possível abrir: $erro');
    }
  }

  Future<void> _movimentar(ResumoCaixa caixa, String tipo) async {
    final valorController = TextEditingController();
    final descricaoController = TextEditingController();
    final dados = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_tituloMovimento(tipo)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: valorController,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Valor (R\$)'),
            ),
            TextField(
              controller: descricaoController,
              decoration: const InputDecoration(labelText: 'Descrição'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Voltar')),
          FilledButton(
            onPressed: () => Navigator.pop(context, {
              'valor': valorController.text,
              'descricao': descricaoController.text,
            }),
            child: const Text('Registrar'),
          ),
        ],
      ),
    );
    valorController.dispose();
    descricaoController.dispose();
    if (dados == null) return;
    final valor = converterParaCentavos(dados['valor']!);
    if (valor == null || valor <= 0) {
      _mensagem('Informe um valor maior que zero.');
      return;
    }
    final usuario = Sessao.instancia.usuarioLogado.value;
    if (usuario == null) {
      _mensagem('Faça login para registrar movimentações.');
      return;
    }
    try {
      await _repo.registrarMovimento(
        caixaId: caixa.id,
        usuarioId: usuario.id,
        tipo: tipo,
        valorCentavos: valor,
        descricao: dados['descricao']!,
      );
    } catch (erro) {
      _mensagem('Não foi possível registrar: $erro');
    }
  }

  Future<void> _fecharCaixa(ResumoCaixa caixa) async {
    final valorController = TextEditingController();
    final justificativaController = TextEditingController();
    final dados = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Fechar caixa'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Dinheiro esperado: ${brl(caixa.esperadoCentavos)}'),
              TextField(
                controller: valorController,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration:
                    const InputDecoration(labelText: 'Valor contado (R\$)'),
              ),
              TextField(
                controller: justificativaController,
                decoration:
                    const InputDecoration(labelText: 'Justificativa (se houver diferença)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Voltar')),
          FilledButton(
            onPressed: () => Navigator.pop(context, {
              'contado': valorController.text,
              'justificativa': justificativaController.text,
            }),
            child: const Text('Confirmar fechamento'),
          ),
        ],
      ),
    );
    valorController.dispose();
    justificativaController.dispose();
    if (dados == null) return;
    final contado = converterParaCentavos(dados['contado']!);
    if (contado == null) {
      _mensagem('Informe um valor contado válido.');
      return;
    }
    final usuario = Sessao.instancia.usuarioLogado.value;
    if (usuario == null) {
      _mensagem('Faça login para fechar o caixa.');
      return;
    }
    try {
      await _repo.fechar(
        caixaId: caixa.id,
        usuarioId: usuario.id,
        valorContadoCentavos: contado,
        justificativa: dados['justificativa']!,
      );
      if (mounted) _mensagem('Caixa fechado.');
    } catch (erro) {
      _mensagem('Não foi possível fechar: $erro');
    }
  }

  void _mensagem(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(texto)));
  }

  String _tituloMovimento(String tipo) => switch (tipo) {
        'entrada' => 'Entrada manual',
        'saida' => 'Saída manual',
        _ => 'Sangria',
      };

  @override
  Widget build(BuildContext context) {
    final perfil = Sessao.instancia.usuarioLogado.value?.perfil ?? '';
    if (!podeAcessar(perfil, Recurso.caixa)) {
      const acessoNegado =
          Center(child: Text('Seu perfil não pode acessar o caixa.'));
      if (widget.standalone) {
        return Scaffold(appBar: AppBar(title: const Text('Caixa')), body: acessoNegado);
      }
      return acessoNegado;
    }
    final corpo = SafeArea(
      child: FutureBuilder<ResumoCaixa?>(
        future: _caixa,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Erro ao carregar caixa: ${snap.error}'));
          }
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final caixa = snap.data;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text('Caixa',
                  style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: Cores.verde)),
              const SizedBox(height: 12),
              if (caixa == null)
                _painelFechado()
              else
                _painelAberto(caixa),
              const SizedBox(height: 20),
              const Text('Fechamentos recentes',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: Cores.verde)),
              const SizedBox(height: 8),
              FutureBuilder<List<CaixaFechado>>(
                future: _fechados,
                builder: (context, fechadosSnap) {
                  if (fechadosSnap.hasError) {
                    return Text('Erro ao carregar fechamentos: ${fechadosSnap.error}');
                  }
                  if (!fechadosSnap.hasData) {
                    return const LinearProgressIndicator();
                  }
                  if (fechadosSnap.data!.isEmpty) {
                    return const Text('Nenhum fechamento registrado.');
                  }
                  return Column(
                    children: fechadosSnap.data!
                        .map((fechado) => Card(
                              child: ListTile(
                                title: Text(
                                    'Caixa #${fechado.id} • ${_data(fechado.abertoEm)}'),
                                subtitle: Text(
                                    '${fechado.operador} • Diferença ${brl(fechado.diferencaCentavos)}'),
                                trailing: Text(
                                    brl(fechado.esperadoCentavos),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                              ),
                            ))
                        .toList(),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
    if (!widget.standalone) return corpo;
    return Scaffold(
      appBar: AppBar(title: const Text('Caixa')),
      body: corpo,
    );
  }

  Widget _painelFechado() => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Icon(Icons.point_of_sale,
                  size: 40, color: Cores.verde),
              const SizedBox(height: 8),
              const Text('Não há caixa aberto.'),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _abrirCaixa,
                icon: const Icon(Icons.lock_open),
                label: const Text('Abrir caixa'),
              ),
            ],
          ),
        ),
      );

  Widget _painelAberto(ResumoCaixa caixa) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Caixa aberto',
                      style: TextStyle(
                          color: Cores.verde,
                          fontWeight: FontWeight.w800,
                          fontSize: 18)),
                  const SizedBox(height: 6),
                  Text('Operador: ${caixa.operador}'),
                  Text('Aberto em: ${_data(caixa.abertoEm)}'),
                  Text('Fundo inicial: ${brl(caixa.valorInicialCentavos)}'),
                  const Divider(),
                  Text('Dinheiro esperado: ${brl(caixa.esperadoCentavos)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          color: Cores.verde)),
                  const SizedBox(height: 8),
                  _linhaResumo('Vendas em dinheiro', caixa.dinheiroCentavos),
                  _linhaResumo('Pix', caixa.pixCentavos),
                  _linhaResumo('Débito', caixa.debitoCentavos),
                  _linhaResumo('Crédito', caixa.creditoCentavos),
                  _linhaResumo('Entradas manuais', caixa.entradasCentavos),
                  _linhaResumo('Saídas manuais', caixa.saidasCentavos),
                  _linhaResumo('Sangrias', caixa.sangriasCentavos),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _movimentar(caixa, 'entrada'),
                icon: const Icon(Icons.add),
                label: const Text('Entrada'),
              ),
              OutlinedButton.icon(
                onPressed: () => _movimentar(caixa, 'saida'),
                icon: const Icon(Icons.remove),
                label: const Text('Saída'),
              ),
              OutlinedButton.icon(
                onPressed: () => _movimentar(caixa, 'sangria'),
                icon: const Icon(Icons.arrow_upward),
                label: const Text('Sangria'),
              ),
              FilledButton.icon(
                onPressed: () => _fecharCaixa(caixa),
                icon: const Icon(Icons.lock),
                label: const Text('Fechar caixa'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('Movimentações',
              style:
                  TextStyle(fontWeight: FontWeight.w800, color: Cores.verde)),
          FutureBuilder<List<MovimentoCaixa>>(
            future: _repo.listarMovimentos(caixa.id),
            builder: (context, snap) {
              if (snap.hasError) {
                return Text('Erro ao carregar movimentações: ${snap.error}');
              }
              if (!snap.hasData) {
                return const LinearProgressIndicator();
              }
              if (snap.data!.isEmpty) {
                return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Nenhuma movimentação manual.'));
              }
              return Column(
                children: snap.data!
                    .map((movimento) => Card(
                          child: ListTile(
                            title: Text(_tituloMovimento(movimento.tipo)),
                            subtitle: Text(
                                '${movimento.descricao} • ${movimento.usuario}'),
                            trailing: Text(brl(movimento.valorCentavos)),
                          ),
                        ))
                    .toList(),
              );
            },
          ),
        ],
      );

  Widget _linhaResumo(String rotulo, int valor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(rotulo), Text(brl(valor))],
        ),
      );

  String _data(DateTime data) =>
      '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}/${data.year} ${data.hour.toString().padLeft(2, '0')}:${data.minute.toString().padLeft(2, '0')}';
}
