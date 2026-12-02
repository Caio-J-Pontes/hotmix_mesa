import 'dart:async';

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
  ResumoCaixa? _caixa;
  List<MovimentoCaixa> _movimentos = [];
  List<CaixaFechado> _fechados = [];
  bool _carregou = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    unawaited(_carregar());
    dadosAlterados.addListener(_aoMudar);
  }

  @override
  void dispose() {
    dadosAlterados.removeListener(_aoMudar);
    super.dispose();
  }

  void _aoMudar() {
    if (mounted) unawaited(_carregar());
  }

  Future<void> _carregar() async {
    try {
      final caixa = await _repo.buscarAberto();
      final fechados = await _repo.listarFechados(limite: 5);
      final movimentos = caixa == null
          ? <MovimentoCaixa>[]
          : await _repo.listarMovimentos(caixa.id);
      if (!mounted) return;
      setState(() {
        _caixa = caixa;
        _fechados = fechados;
        _movimentos = movimentos;
        _carregou = true;
        _erro = null;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _carregou = true;
        _erro = 'Erro ao carregar caixa: $erro';
      });
    }
  }

  Future<void> _abrirCaixa() async {
    final valor = await showDialog<int>(
      context: context,
      builder: (_) => const _DialogoAbrirCaixa(),
    );
    if (valor == null) return;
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
    final dados = await showDialog<({int valor, String descricao})>(
      context: context,
      builder: (_) => _DialogoMovimento(tipo: tipo),
    );
    if (dados == null) return;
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
        valorCentavos: dados.valor,
        descricao: dados.descricao,
      );
    } catch (erro) {
      _mensagem('Não foi possível registrar: $erro');
    }
  }

  Future<void> _fecharCaixa(ResumoCaixa caixa) async {
    final dados = await showDialog<({int contado, String justificativa})>(
      context: context,
      builder: (_) =>
          _DialogoFecharCaixa(esperadoCentavos: caixa.esperadoCentavos),
    );
    if (dados == null) return;
    final usuario = Sessao.instancia.usuarioLogado.value;
    if (usuario == null) {
      _mensagem('Faça login para fechar o caixa.');
      return;
    }
    try {
      await _repo.fechar(
        caixaId: caixa.id,
        usuarioId: usuario.id,
        valorContadoCentavos: dados.contado,
        justificativa: dados.justificativa,
      );
      if (mounted) _mensagem('Caixa fechado.');
    } catch (erro) {
      _mensagem('Não foi possível fechar: $erro');
    }
  }

  void _mensagem(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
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
        return Scaffold(
            appBar: AppBar(title: const Text('Caixa')), body: acessoNegado);
      }
      return acessoNegado;
    }
    final corpo = SafeArea(
      child: !_carregou
          ? const Center(child: CircularProgressIndicator())
          : _erro != null
              ? Center(child: Text(_erro!))
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const Text('Caixa',
                        style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: Cores.verde)),
                    const SizedBox(height: 12),
                    if (_caixa == null)
                      _painelFechado()
                    else
                      _painelAberto(_caixa!),
                    const SizedBox(height: 20),
                    const Text('Fechamentos recentes',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, color: Cores.verde)),
                    const SizedBox(height: 8),
                    if (_fechados.isEmpty)
                      const Text('Nenhum fechamento registrado.')
                    else
                      ..._fechados.map((fechado) => Card(
                            child: ListTile(
                              title: Text(
                                  'Caixa #${fechado.id} • ${_data(fechado.abertoEm)}'),
                              subtitle: Text(
                                  '${fechado.operador} • Diferença ${brl(fechado.diferencaCentavos)}'),
                              trailing: Text(brl(fechado.esperadoCentavos),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                            ),
                          )),
                  ],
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
              const Icon(Icons.point_of_sale, size: 40, color: Cores.verde),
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
          if (_movimentos.isEmpty)
            const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Nenhuma movimentação manual.'))
          else
            ..._movimentos.map((movimento) => Card(
                  child: ListTile(
                    title: Text(_tituloMovimento(movimento.tipo)),
                    subtitle:
                        Text('${movimento.descricao} • ${movimento.usuario}'),
                    trailing: Text(brl(movimento.valorCentavos)),
                  ),
                )),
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

class _DialogoAbrirCaixa extends StatefulWidget {
  const _DialogoAbrirCaixa();

  @override
  State<_DialogoAbrirCaixa> createState() => _DialogoAbrirCaixaState();
}

class _DialogoAbrirCaixaState extends State<_DialogoAbrirCaixa> {
  final _valor = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  void _confirmar() {
    final valor = converterParaCentavos(_valor.text);
    if (valor == null || valor < 0) {
      setState(() => _erro = 'Informe um valor válido, como 100,00.');
      return;
    }
    Navigator.pop(context, valor);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Abrir caixa'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _valor,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  const InputDecoration(labelText: 'Fundo inicial (R\$)'),
            ),
            if (_erro != null) ...[
              const SizedBox(height: 8),
              Text(_erro!, style: const TextStyle(color: Cores.erro)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: _confirmar,
            child: const Text('Abrir'),
          ),
        ],
      );
}

class _DialogoMovimento extends StatefulWidget {
  final String tipo;

  const _DialogoMovimento({required this.tipo});

  @override
  State<_DialogoMovimento> createState() => _DialogoMovimentoState();
}

class _DialogoMovimentoState extends State<_DialogoMovimento> {
  final _valor = TextEditingController();
  final _descricao = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _valor.dispose();
    _descricao.dispose();
    super.dispose();
  }

  void _confirmar() {
    final valor = converterParaCentavos(_valor.text);
    if (valor == null || valor <= 0) {
      setState(() => _erro = 'Informe um valor maior que zero.');
      return;
    }
    if (_descricao.text.trim().isEmpty) {
      setState(() => _erro = 'Informe a descrição da movimentação.');
      return;
    }
    Navigator.pop(
      context,
      (valor: valor, descricao: _descricao.text.trim()),
    );
  }

  String get _titulo => switch (widget.tipo) {
        'entrada' => 'Entrada manual',
        'saida' => 'Saída manual',
        _ => 'Sangria',
      };

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(_titulo),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _valor,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Valor (R\$)'),
            ),
            TextField(
              controller: _descricao,
              decoration: const InputDecoration(labelText: 'Descrição'),
            ),
            if (_erro != null) ...[
              const SizedBox(height: 8),
              Text(_erro!, style: const TextStyle(color: Cores.erro)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: _confirmar,
            child: const Text('Registrar'),
          ),
        ],
      );
}

class _DialogoFecharCaixa extends StatefulWidget {
  final int esperadoCentavos;

  const _DialogoFecharCaixa({required this.esperadoCentavos});

  @override
  State<_DialogoFecharCaixa> createState() => _DialogoFecharCaixaState();
}

class _DialogoFecharCaixaState extends State<_DialogoFecharCaixa> {
  final _contado = TextEditingController();
  final _justificativa = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _contado.dispose();
    _justificativa.dispose();
    super.dispose();
  }

  int? get _contadoCentavos => converterParaCentavos(_contado.text);

  void _confirmar() {
    final contado = _contadoCentavos;
    if (contado == null || contado < 0) {
      setState(() => _erro = 'Informe um valor contado válido.');
      return;
    }
    if (contado != widget.esperadoCentavos &&
        _justificativa.text.trim().isEmpty) {
      setState(
          () => _erro = 'Informe a justificativa para a diferença do caixa.');
      return;
    }
    Navigator.pop(
      context,
      (
        contado: contado,
        justificativa: _justificativa.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final contado = _contadoCentavos;
    return AlertDialog(
      title: const Text('Fechar caixa'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Dinheiro esperado: ${brl(widget.esperadoCentavos)}'),
            TextField(
              controller: _contado,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration:
                  const InputDecoration(labelText: 'Valor contado (R\$)'),
            ),
            if (contado != null)
              Text('Diferença: ${brl(contado - widget.esperadoCentavos)}'),
            TextField(
              controller: _justificativa,
              decoration: const InputDecoration(
                  labelText: 'Justificativa (se houver diferença)'),
            ),
            if (_erro != null) ...[
              const SizedBox(height: 8),
              Text(_erro!, style: const TextStyle(color: Cores.erro)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: _confirmar,
          child: const Text('Confirmar fechamento'),
        ),
      ],
    );
  }
}
