import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

String gerarHashSenha(String senha) {
  final aleatorio = Random.secure();
  final salt = List<int>.generate(16, (_) => aleatorio.nextInt(256))
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  final hash = sha256.convert(utf8.encode('$salt:$senha')).toString();
  return '$salt:$hash';
}

bool verificarSenha(String senha, String senhaHash) {
  final partes = senhaHash.split(':');
  if (partes.length != 2) return false;
  final hash = sha256.convert(utf8.encode('${partes[0]}:$senha')).toString();
  return hash == partes[1];
}
