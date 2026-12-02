import 'package:flutter/material.dart';
import '../core/eventos.dart';
import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/estoque_repo.dart';
import 'historico_estoque_screen.dart';

class _Dados {
  final List<ItemEstoque> itens; // filtrados
  final List<ItemEstoque> todos;
  final int baixos;
  _Dados(this.itens, this.todos, this.baixos);
}

class EstoqueScreen extends StatefulWidget {
  const EstoqueScreen({super.key});
  @override
  State<EstoqueScreen> createState() => _EstoqueScreenState();
}

class _EstoqueScreenState extends State<EstoqueScreen> {
  final _repo = EstoqueRepo();
  final _busca = TextEditingController();
  bool _apenasBaixo = false;
  late Future<_Dados> _futuro;

  @override
  void initState() {
    super.initState();
    _futuro = _carregar();
    dadosAlterados.addListener(_aoMudar);
  }

  @override
  void dispose() {
    dadosAlterados.removeListener(_aoMudar);
    _busca.dispose();
    super.dispose();
  }

  void _aoMudar() {
    if (mounted) _recarregar();
  }

  void _recarregar() => setState(() => _futuro = _carregar());

  Future<_Dados> _carregar() async {
    final itens =
        await _repo.listar(busca: _busca.text, apenasBaixo: _apenasBaixo);
    final todos = await _repo.listar();
    return _Dados(itens, todos, todos.where((i) => i.baixo).length);
  }

  Future<void> _movimentar(String tipo, List<ItemEstoque> todos,
      {ItemEstoque? item}) async {
    if (todos.isEmpty) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _MovimentoSheet(tipo: tipo, itens: todos, inicial: item),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Movimentação registrada.')));
    }
  }

  Future<void> _novoItem() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const _NovoItemSheet(),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Item cadastrado.')));
    }
  }

  Future<void> _editarItem(ItemEstoque item) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _EditarItemSheet(item: item),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Item atualizado.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final perfil = Sessao.instancia.usuarioLogado.value?.perfil ?? '';
    if (!podeAcessar(perfil, Recurso.estoque)) {
      return const SafeArea(
          child: Center(child: Text('Seu perfil não pode acessar estoque.')));
    }
    return SafeArea(
      child: FutureBuilder<_Dados>(
        future: _futuro,
        builder: (context, snap) {
          if (!snap.hasData) {
            return snap.hasError
                ? Center(child: Text('Erro ao carregar: ${snap.error}'))
                : const Center(child: CircularProgressIndicator());
          }
          final d = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(children: [
                const Expanded(
                  child: Text('Estoque',
                      style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: Cores.verde)),
                ),
                IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: Cores.laranja),
                  onPressed: _novoItem,
                  icon: const Icon(Icons.add),
                  tooltip: 'Novo item',
                ),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: _busca,
                onChanged: (_) => _recarregar(),
                decoration: InputDecoration(
                  hintText: 'Buscar item',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                ChoiceChip(
                  label: const Text('Todos'),
                  selected: !_apenasBaixo,
                  onSelected: (_) {
                    _apenasBaixo = false;
                    _recarregar();
                  },
                ),
                ChoiceChip(
                  label: Text('Baixo estoque ${d.baixos}'),
                  selected: _apenasBaixo,
                  onSelected: (_) {
                    _apenasBaixo = true;
                    _recarregar();
                  },
                ),
              ]),
              if (d.baixos > 0) ...[
                const SizedBox(height: 12),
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
                            Text('${d.baixos} itens precisam de reposição',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: Cores.alerta)),
                            const Text('Mantenha seu estoque em dia.',
                                style: TextStyle(
                                    color: Cores.alerta, fontSize: 12)),
                          ]),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 12),
              Card(
                child: d.itens.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: Text('Nenhum item encontrado.')),
                      )
                    : Column(children: [
                        for (var i = 0; i < d.itens.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _linha(d.itens[i], d.todos),
                        ],
                      ]),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                        backgroundColor: Cores.sucessoBg,
                        foregroundColor: Cores.sucesso,
                        minimumSize: const Size.fromHeight(48)),
                    onPressed: d.todos.isEmpty
                        ? null
                        : () => _movimentar('entrada', d.todos),
                    icon: const Icon(Icons.add),
                    label: const Text('Registrar entrada'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                        backgroundColor: Cores.erroBg,
                        foregroundColor: Cores.erro,
                        minimumSize: const Size.fromHeight(48)),
                    onPressed: d.todos.isEmpty
                        ? null
                        : () => _movimentar('saida', d.todos),
                    icon: const Icon(Icons.remove),
                    label: const Text('Registrar saída'),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const HistoricoEstoqueScreen())),
                  child: const Text('Histórico de movimentações →',
                      style: TextStyle(color: Colors.black54)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _linha(ItemEstoque i, List<ItemEstoque> todos) {
    return InkWell(
      onTap: () => _movimentar('entrada', todos, item: i),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.nome,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: Cores.verde)),
              const SizedBox(height: 2),
              Text(
                  '${fmtQtd(i.quantidade)} ${i.unidade} disponíveis • Mínimo ${fmtQtd(i.minimo)} ${i.unidade}',
                  style: const TextStyle(color: Colors.black54, fontSize: 12)),
            ]),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: i.baixo ? Cores.alertaBg : Cores.sucessoBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(i.baixo ? 'Baixo' : 'Normal',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: i.baixo ? Cores.alerta : Cores.sucesso)),
              ),
              IconButton(
                tooltip: 'Editar item',
                visualDensity: VisualDensity.compact,
                onPressed: () => _editarItem(i),
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
            ],
          ),
        ]),
      ),
    );
  }
}

/// Folha para registrar entrada ou saída.
class _MovimentoSheet extends StatefulWidget {
  final String tipo;
  final List<ItemEstoque> itens;
  final ItemEstoque? inicial;
  const _MovimentoSheet(
      {required this.tipo, required this.itens, this.inicial});
  @override
  State<_MovimentoSheet> createState() => _MovimentoSheetState();
}

class _MovimentoSheetState extends State<_MovimentoSheet> {
  final _qtd = TextEditingController();
  final _motivo = TextEditingController();
  late int _sel = widget.inicial?.id ?? widget.itens.first.id;
  late String _tipo = widget.tipo;
  String? _erro;
  bool _salvando = false;

  @override
  void dispose() {
    _qtd.dispose();
    _motivo.dispose();
    super.dispose();
  }

  String get _unidade => widget.itens.firstWhere((i) => i.id == _sel).unidade;

  Future<void> _salvar() async {
    final q = double.tryParse(_qtd.text.trim().replaceAll(',', '.'));
    if (q == null || !q.isFinite || q <= 0) {
      setState(() => _erro = 'Informe uma quantidade válida.');
      return;
    }
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      final usuario = Sessao.instancia.usuarioLogado.value;
      if (usuario == null) {
        throw StateError('Faça login para movimentar o estoque.');
      }
      await EstoqueRepo().registrarMovimento(
        estoqueId: _sel,
        tipo: _tipo,
        quantidade: q,
        usuarioId: usuario.id,
        motivo: _motivo.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = e is StateError ? e.message : 'Não foi possível salvar: $e';
          _salvando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'entrada', label: Text('Entrada')),
            ButtonSegment(value: 'saida', label: Text('Saída')),
          ],
          selected: {_tipo},
          onSelectionChanged: (s) => setState(() => _tipo = s.first),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          initialValue: _sel,
          decoration: const InputDecoration(
              labelText: 'Item', border: OutlineInputBorder()),
          items: [
            for (final i in widget.itens)
              DropdownMenuItem(
                  value: i.id,
                  child:
                      Text('${i.nome} (${fmtQtd(i.quantidade)} ${i.unidade})')),
          ],
          onChanged: (v) => setState(() => _sel = v ?? _sel),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _qtd,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
              labelText: 'Quantidade ($_unidade)',
              border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _motivo,
          decoration: const InputDecoration(
              labelText: 'Motivo (opcional)', border: OutlineInputBorder()),
        ),
        if (_erro != null) ...[
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerLeft,
              child: Text(_erro!,
                  style: const TextStyle(color: Cores.erro, fontSize: 13))),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: _salvando ? null : _salvar,
            child: Text(
                _tipo == 'entrada' ? 'Confirmar entrada' : 'Confirmar saída'),
          ),
        ),
      ]),
    );
  }
}

class _EditarItemSheet extends StatefulWidget {
  final ItemEstoque item;

  const _EditarItemSheet({required this.item});

  @override
  State<_EditarItemSheet> createState() => _EditarItemSheetState();
}

class _EditarItemSheetState extends State<_EditarItemSheet> {
  late final _nome = TextEditingController(text: widget.item.nome);
  late final _minimo = TextEditingController(text: fmtQtd(widget.item.minimo));
  late String _unidade = widget.item.unidade;
  String? _erro;
  bool _salvando = false;

  @override
  void dispose() {
    _nome.dispose();
    _minimo.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final minimo = double.tryParse(_minimo.text.trim().replaceAll(',', '.'));
    if (_nome.text.trim().isEmpty) {
      setState(() => _erro = 'Informe o nome do item.');
      return;
    }
    if (minimo == null || !minimo.isFinite || minimo < 0) {
      setState(() => _erro = 'Informe um mínimo válido.');
      return;
    }
    setState(() {
      _erro = null;
      _salvando = true;
    });
    try {
      await EstoqueRepo().atualizarItem(
        id: widget.item.id,
        nome: _nome.text,
        minimo: minimo,
        unidade: _unidade,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (erro) {
      if (mounted) {
        setState(() {
          _erro = 'Não foi possível salvar: $erro';
          _salvando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Editar item',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Cores.verde)),
              const SizedBox(height: 12),
              TextField(
                controller: _nome,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nome'),
              ),
              TextField(
                controller: _minimo,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Mínimo'),
              ),
              DropdownButtonFormField<String>(
                initialValue: _unidade,
                decoration: const InputDecoration(labelText: 'Unidade'),
                items: [
                  for (final unidade in {'kg', 'g', 'l', 'un', _unidade})
                    DropdownMenuItem(value: unidade, child: Text(unidade)),
                ],
                onChanged: (valor) {
                  if (valor != null) setState(() => _unidade = valor);
                },
              ),
              if (_erro != null) ...[
                const SizedBox(height: 8),
                Text(_erro!, style: const TextStyle(color: Cores.erro)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _salvando ? null : _salvar,
                child: const Text('Salvar alterações'),
              ),
            ],
          ),
        ),
      );
}

/// Folha para cadastrar um item novo no estoque.
class _NovoItemSheet extends StatefulWidget {
  const _NovoItemSheet();
  @override
  State<_NovoItemSheet> createState() => _NovoItemSheetState();
}

class _NovoItemSheetState extends State<_NovoItemSheet> {
  final _nome = TextEditingController();
  final _qtd = TextEditingController(text: '0');
  final _min = TextEditingController(text: '0');
  String _un = 'kg';
  String? _erro;
  bool _salvando = false;

  @override
  void dispose() {
    _nome.dispose();
    _qtd.dispose();
    _min.dispose();
    super.dispose();
  }

  double? _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _salvar() async {
    final q = _num(_qtd);
    final m = _num(_min);
    if (_nome.text.trim().isEmpty) {
      setState(() => _erro = 'Informe o nome do item.');
      return;
    }
    if (q == null ||
        !q.isFinite ||
        q < 0 ||
        m == null ||
        !m.isFinite ||
        m < 0) {
      setState(() => _erro = 'Quantidade e mínimo devem ser números válidos.');
      return;
    }
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      await EstoqueRepo()
          .criarItem(nome: _nome.text, quantidade: q, minimo: m, unidade: _un);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = e is StateError ? e.message : 'Não foi possível salvar: $e';
          _salvando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Align(
            alignment: Alignment.centerLeft,
            child: Text('Novo item',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Cores.verde))),
        const SizedBox(height: 12),
        TextField(
          controller: _nome,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
              labelText: 'Nome', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _qtd,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Quantidade', border: OutlineInputBorder()),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _min,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Mínimo', border: OutlineInputBorder()),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _un,
          decoration: const InputDecoration(
              labelText: 'Unidade', border: OutlineInputBorder()),
          items: const [
            DropdownMenuItem(value: 'kg', child: Text('kg')),
            DropdownMenuItem(value: 'g', child: Text('g')),
            DropdownMenuItem(value: 'l', child: Text('l')),
            DropdownMenuItem(value: 'un', child: Text('un')),
          ],
          onChanged: (v) => setState(() => _un = v ?? 'kg'),
        ),
        if (_erro != null) ...[
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerLeft,
              child: Text(_erro!,
                  style: const TextStyle(color: Cores.erro, fontSize: 13))),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: _salvando ? null : _salvar,
            child: const Text('Cadastrar item'),
          ),
        ),
      ]),
    );
  }
}
