import 'package:flutter/material.dart';

import '../core/dinheiro.dart';
import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/estoque_repo.dart';
import '../data/produto_repo.dart';

class ProdutosScreen extends StatefulWidget {
  const ProdutosScreen({super.key});

  @override
  State<ProdutosScreen> createState() => _ProdutosScreenState();
}

class _ProdutosScreenState extends State<ProdutosScreen> {
  final _busca = TextEditingController();
  bool? _filtroAtivo;
  late Future<List<Produto>> _produtos = ProdutoRepo().listar();

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  void _recarregar() =>
      setState(() => _produtos = ProdutoRepo().listar(
          busca: _busca.text, ativo: _filtroAtivo));

  Future<void> _editar({Produto? produto}) async {
    final salvo = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (_) => _FormularioProduto(produto: produto),
    );
    if (salvo == true && mounted) {
      _recarregar();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Produto salvo.')));
    }
  }

  Future<void> _alternarAtivo(Produto produto) async {
    if (produto.ativo) {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Desativar produto?'),
          content: Text('${produto.nome} deixará de aparecer nos pedidos.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Desativar')),
          ],
        ),
      );
      if (confirmar != true) return;
    }
    try {
      await ProdutoRepo().definirAtivo(produto.id, !produto.ativo);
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
    if (!podeAcessar(perfil, Recurso.produtos)) {
      return const SafeArea(
          child: Center(child: Text('Seu perfil não pode acessar produtos.')));
    }
    return SafeArea(
        child: FutureBuilder<List<Produto>>(
          future: _produtos,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('Erro ao carregar: ${snap.error}'));
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final produtos = snap.data!;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Row(children: [
                  const Expanded(
                    child: Text('Produtos',
                        style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: Cores.verde)),
                  ),
                  IconButton.filled(
                    onPressed: () => _editar(),
                    icon: const Icon(Icons.add),
                    tooltip: 'Novo produto',
                  ),
                ]),
                const SizedBox(height: 12),
                TextField(
                  controller: _busca,
                  onChanged: (_) => _recarregar(),
                  decoration: InputDecoration(
                    hintText: 'Buscar nome ou categoria',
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
                    selected: _filtroAtivo == null,
                    onSelected: (_) {
                      _filtroAtivo = null;
                      _recarregar();
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Ativos'),
                    selected: _filtroAtivo == true,
                    onSelected: (_) {
                      _filtroAtivo = true;
                      _recarregar();
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Inativos'),
                    selected: _filtroAtivo == false,
                    onSelected: (_) {
                      _filtroAtivo = false;
                      _recarregar();
                    },
                  ),
                ]),
                const SizedBox(height: 12),
                if (produtos.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('Nenhum produto encontrado.')),
                    ),
                  )
                else
                  ...produtos.map(
                    (produto) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Cores.fundo,
                          child: Text(produto.emoji ?? '🍽️'),
                        ),
                        title: Text(produto.nome),
                        subtitle: Text(
                            '${produto.categoria} • ${brl(produto.precoCentavos)}${produto.ativo ? '' : ' • Inativo'}'),
                        onTap: () => _editar(produto: produto),
                        trailing: IconButton(
                          tooltip: produto.ativo ? 'Desativar' : 'Reativar',
                          onPressed: () => _alternarAtivo(produto),
                          icon: Icon(produto.ativo
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
  }
}

class _FormularioProduto extends StatefulWidget {
  final Produto? produto;

  const _FormularioProduto({this.produto});

  @override
  State<_FormularioProduto> createState() => _FormularioProdutoState();
}

class _FormularioProdutoState extends State<_FormularioProduto> {
  late final _nome = TextEditingController(text: widget.produto?.nome);
  late final _categoria =
      TextEditingController(text: widget.produto?.categoria);
  late final _preco = TextEditingController(
    text: widget.produto == null
        ? ''
        : '${widget.produto!.precoCentavos ~/ 100},${(widget.produto!.precoCentavos % 100).toString().padLeft(2, '0')}',
  );
  late final _emoji = TextEditingController(text: widget.produto?.emoji);
  late final _consumo = TextEditingController(
      text: widget.produto?.consumoPorUnidade.toString() ?? '1');
  late final Future<List<ItemEstoque>> _estoque = EstoqueRepo().listar();
  int? _estoqueId;
  String? _erro;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _estoqueId = widget.produto?.estoqueId;
  }

  @override
  void dispose() {
    _nome.dispose();
    _categoria.dispose();
    _preco.dispose();
    _emoji.dispose();
    _consumo.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final preco = converterParaCentavos(_preco.text);
    final consumo =
        double.tryParse(_consumo.text.trim().replaceAll(',', '.'));
    if (_nome.text.trim().isEmpty || _categoria.text.trim().isEmpty) {
      setState(() => _erro = 'Informe o nome e a categoria.');
      return;
    }
    if (preco == null) {
      setState(() => _erro = 'Informe um preço válido, como 12,50.');
      return;
    }
    if (consumo == null || !consumo.isFinite || consumo <= 0) {
      setState(() => _erro = 'O consumo deve ser maior que zero.');
      return;
    }
    setState(() {
      _erro = null;
      _salvando = true;
    });
    try {
      final repo = ProdutoRepo();
      final produto = widget.produto;
      if (produto == null) {
        await repo.criar(
          nome: _nome.text,
          categoria: _categoria.text,
          precoCentavos: preco,
          emoji: _emoji.text,
          estoqueId: _estoqueId,
          consumoPorUnidade: consumo,
        );
      } else {
        await repo.atualizar(
          id: produto.id,
          nome: _nome.text,
          categoria: _categoria.text,
          precoCentavos: preco,
          emoji: _emoji.text,
          estoqueId: _estoqueId,
          consumoPorUnidade: consumo,
        );
      }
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
        child: FutureBuilder<List<ItemEstoque>>(
          future: _estoque,
          builder: (context, snap) {
            if (snap.hasError) {
              return Text('Erro ao carregar estoque: ${snap.error}');
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final itens = snap.data!;
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(widget.produto == null ? 'Novo produto' : 'Editar produto',
                      style: const TextStyle(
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
                    controller: _categoria,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Categoria'),
                  ),
                  TextField(
                    controller: _preco,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Preço (R\$)'),
                  ),
                  TextField(
                    controller: _emoji,
                    decoration: const InputDecoration(labelText: 'Emoji (opcional)'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    initialValue: _estoqueId,
                    decoration:
                        const InputDecoration(labelText: 'Vínculo de estoque'),
                    items: [
                      const DropdownMenuItem<int?>(
                          value: null, child: Text('Sem vínculo')),
                      for (final item in itens)
                        DropdownMenuItem<int?>(
                          value: item.id,
                          child: Text('${item.nome} (${item.unidade})'),
                        ),
                    ],
                    onChanged: (valor) => setState(() => _estoqueId = valor),
                  ),
                  if (_estoqueId != null)
                    TextField(
                      controller: _consumo,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                          labelText: 'Consumo por unidade'),
                    ),
                  if (_erro != null) ...[
                    const SizedBox(height: 8),
                    Text(_erro!,
                        style: const TextStyle(color: Cores.erro)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _salvando ? null : _salvar,
                    child: const Text('Salvar produto'),
                  ),
                ],
              ),
            );
          },
        ),
      );
}
