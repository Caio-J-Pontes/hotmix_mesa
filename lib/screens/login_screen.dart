import 'package:flutter/material.dart';

import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/usuario_repo.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _login = TextEditingController();
  final _senha = TextEditingController();
  final _form = GlobalKey<FormState>();
  String? _erro;
  bool _entrando = false;

  @override
  void dispose() {
    _login.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _entrando = true;
      _erro = null;
    });
    try {
      final usuario = await UsuarioRepo().autenticar(_login.text, _senha.text);
      if (!mounted) return;
      if (usuario == null) {
        setState(() => _erro = 'Login ou senha inválidos.');
      } else {
        Sessao.instancia.iniciar(usuario);
      }
    } catch (erro) {
      if (mounted) setState(() => _erro = 'Não foi possível entrar: $erro');
    } finally {
      if (mounted) setState(() => _entrando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.restaurant,
                          size: 56, color: Cores.verde),
                      const SizedBox(height: 12),
                      const Text('Hot Mix',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: Cores.verde)),
                      const SizedBox(height: 28),
                      TextFormField(
                        controller: _login,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                            labelText: 'Login',
                            prefixIcon: Icon(Icons.person_outline)),
                        validator: (valor) =>
                            valor == null || valor.trim().isEmpty
                                ? 'Informe seu login.'
                                : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _senha,
                        obscureText: true,
                        onFieldSubmitted: (_) => _entrar(),
                        decoration: const InputDecoration(
                            labelText: 'Senha',
                            prefixIcon: Icon(Icons.lock_outline)),
                        validator: (valor) => valor == null || valor.isEmpty
                            ? 'Informe sua senha.'
                            : null,
                      ),
                      if (_erro != null) ...[
                        const SizedBox(height: 12),
                        Text(_erro!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Cores.erro)),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _entrando ? null : _entrar,
                        child: _entrando
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Entrar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
