import 'package:flutter/foundation.dart';

import '../data/usuario_repo.dart';

class Sessao {
  Sessao._();
  static final Sessao instancia = Sessao._();

  final ValueNotifier<Usuario?> usuarioLogado = ValueNotifier<Usuario?>(null);

  void iniciar(Usuario usuario) => usuarioLogado.value = usuario;
  void encerrar() => usuarioLogado.value = null;
}
