int? converterParaCentavos(String texto) {
  final valor = texto.trim();
  final partes = RegExp(r'^(\d+)(?:[,.](\d{1,2}))?$').firstMatch(valor);
  if (partes == null) return null;

  const maxReais = 92233720368547758;
  final reais = int.tryParse(partes.group(1)!);
  if (reais == null || reais > maxReais) return null;
  final fracao = (partes.group(2) ?? '').padRight(2, '0');
  final centavos = fracao.isEmpty ? 0 : int.parse(fracao);
  if (reais == maxReais && centavos > 7) return null;
  return reais * 100 + centavos;
}
