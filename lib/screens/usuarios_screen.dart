import 'package:flutter/material.dart';

import '../core/permissoes.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/usuario_repo.dart';

class UsuariosScreen extends StatefulWidget {
  const UsuariosScreen({super.key});

  @override
  State<UsuariosScreen> createState() => _UsuariosScreenState();
}

class _UsuariosScreenState extends State<UsuariosScreen> {
  Future<List<Usuario>> _usuarios = UsuarioRepo().listar();

  void _recarregar() => setState(() => _usuarios = UsuarioRepo().listar());

  Future<void> _abrirFormulario({Usuario? usuario}) async {
    final alterado = await showDialog<bool>(
      context: context,
      builder: (context) => _FormularioUsuario(usuario: usuario),
    );
    if (alterado == true) _recarregar();
  }

  Future<void> _alterarSenha(Usuario usuario) async {
    final alterado = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoSenha(usuario: usuario),
    );
    if (alterado == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Senha atualizada.')));
    }
  }

  Future<void> _desativar(Usuario usuario) async {
    if (usuario.id == Sessao.instancia.usuarioLogado.value?.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Você não pode desativar o próprio usuário.')),
      );
      return;
    }
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Desativar usuário?'),
        content: Text('${usuario.nome} não poderá mais entrar no sistema.'),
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
    try {
      await UsuarioRepo().desativar(usuario.id);
      _recarregar();
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não foi possível: $erro')));
      }
    }
  }

  Future<void> _reativar(Usuario usuario) async {
    try {
      await UsuarioRepo().reativar(usuario.id);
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
    if (!podeAcessar(perfil, Recurso.usuarios)) {
      return const Scaffold(
        body: Center(child: Text('Somente gerente pode acessar usuários.')),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Usuários')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _abrirFormulario(),
        child: const Icon(Icons.add),
      ),
      body: FutureBuilder<List<Usuario>>(
        future: _usuarios,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Erro ao carregar: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final usuarios = snap.data!;
          if (usuarios.isEmpty) {
            return const Center(child: Text('Nenhum usuário cadastrado.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: usuarios.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, indice) {
              final usuario = usuarios[indice];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Cores.fundo,
                    child: Text(usuario.nome.characters.first.toUpperCase()),
                  ),
                  title: Text(usuario.nome),
                  subtitle: Text(
                      '${usuario.login} • ${_perfil(usuario.perfil)}${usuario.ativo ? '' : ' • Inativo'}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (acao) {
                      if (acao == 'reativar') _reativar(usuario);
                      if (acao == 'editar') {
                        _abrirFormulario(usuario: usuario);
                      }
                      if (acao == 'senha') _alterarSenha(usuario);
                      if (acao == 'desativar') _desativar(usuario);
                    },
                    itemBuilder: (_) => usuario.ativo
                        ? const [
                            PopupMenuItem(
                                value: 'editar', child: Text('Editar')),
                            PopupMenuItem(
                                value: 'senha', child: Text('Trocar senha')),
                            PopupMenuItem(
                                value: 'desativar', child: Text('Desativar')),
                          ]
                        : const [
                            PopupMenuItem(
                                value: 'reativar', child: Text('Reativar')),
                          ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  String _perfil(String perfil) => switch (perfil) {
        'gerente' => 'Gerente',
        'caixa' => 'Caixa',
        'estoquista' => 'Estoquista',
        _ => 'Garçom',
      };
}

class _FormularioUsuario extends StatefulWidget {
  final Usuario? usuario;

  const _FormularioUsuario({this.usuario});

  @override
  State<_FormularioUsuario> createState() => _FormularioUsuarioState();
}

class _FormularioUsuarioState extends State<_FormularioUsuario> {
  late final _nome = TextEditingController(text: widget.usuario?.nome);
  late final _login = TextEditingController(text: widget.usuario?.login);
  final _senha = TextEditingController();
  late String _perfil = widget.usuario?.perfil ?? 'caixa';
  bool _salvando = false;

  @override
  void dispose() {
    _nome.dispose();
    _login.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      final repo = UsuarioRepo();
      if (widget.usuario == null) {
        await repo.criar(
          nome: _nome.text,
          login: _login.text,
          senha: _senha.text,
          perfil: _perfil,
        );
      } else {
        await repo.editar(
          id: widget.usuario!.id,
          nome: _nome.text,
          login: _login.text,
          perfil: _perfil,
        );
        if (widget.usuario!.id == Sessao.instancia.usuarioLogado.value?.id) {
          final atualizado = await repo.buscarPorId(widget.usuario!.id);
          if (atualizado == null) {
            throw StateError('Usuário não encontrado.');
          }
          Sessao.instancia.iniciar(atualizado);
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não foi possível: $erro')));
        setState(() => _salvando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.usuario == null ? 'Novo usuário' : 'Editar usuário'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: _nome,
                  decoration: const InputDecoration(labelText: 'Nome')),
              TextField(
                  controller: _login,
                  decoration: const InputDecoration(labelText: 'Login')),
              if (widget.usuario == null)
                TextField(
                    controller: _senha,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Senha')),
              DropdownButtonFormField<String>(
                initialValue: _perfil,
                decoration: const InputDecoration(labelText: 'Perfil'),
                items: const [
                  DropdownMenuItem(value: 'gerente', child: Text('Gerente')),
                  DropdownMenuItem(value: 'caixa', child: Text('Caixa')),
                  DropdownMenuItem(
                      value: 'estoquista', child: Text('Estoquista')),
                  DropdownMenuItem(value: 'garcom', child: Text('Garçom')),
                ],
                onChanged: widget.usuario?.id ==
                        Sessao.instancia.usuarioLogado.value?.id
                    ? null
                    : (valor) {
                        if (valor != null) setState(() => _perfil = valor);
                      },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: _salvando ? null : () => Navigator.pop(context, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: _salvando ? null : _salvar,
              child: const Text('Salvar')),
        ],
      );
}

class _DialogoSenha extends StatefulWidget {
  final Usuario usuario;

  const _DialogoSenha({required this.usuario});

  @override
  State<_DialogoSenha> createState() => _DialogoSenhaState();
}

class _DialogoSenhaState extends State<_DialogoSenha> {
  final _senha = TextEditingController();
  final _confirmar = TextEditingController();
  String? _erro;
  bool _salvando = false;

  @override
  void dispose() {
    _senha.dispose();
    _confirmar.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (_senha.text != _confirmar.text) {
      setState(() => _erro = 'As senhas não conferem.');
      return;
    }
    setState(() {
      _erro = null;
      _salvando = true;
    });
    try {
      await UsuarioRepo().alterarSenha(widget.usuario.id, _senha.text);
      if (mounted) Navigator.pop(context, true);
    } catch (erro) {
      if (mounted) {
        setState(() {
          _erro = erro is StateError
              ? erro.message
              : 'Não foi possível trocar a senha: $erro';
          _salvando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Trocar senha de ${widget.usuario.nome}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _senha,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Nova senha'),
            ),
            TextField(
              controller: _confirmar,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirmar senha'),
            ),
            if (_erro != null) ...[
              const SizedBox(height: 8),
              Text(_erro!, style: const TextStyle(color: Cores.erro)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _salvando ? null : () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: _salvando ? null : _salvar,
            child: const Text('Salvar'),
          ),
        ],
      );
}
