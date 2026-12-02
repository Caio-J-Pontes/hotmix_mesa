enum Recurso {
  caixa,
  pagamento,
  pedidos,
  estoque,
  produtos,
  usuarios,
  relatorios,
  estorno,
}

bool podeAcessar(String perfil, Recurso recurso) {
  if (perfil == 'gerente') return true;
  return switch (recurso) {
    Recurso.caixa ||
    Recurso.pagamento ||
    Recurso.relatorios =>
      perfil == 'caixa',
    Recurso.pedidos => perfil == 'caixa' || perfil == 'garcom',
    Recurso.estoque || Recurso.produtos => perfil == 'estoquista',
    Recurso.usuarios || Recurso.estorno => false,
  };
}
