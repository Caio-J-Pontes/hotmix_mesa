import 'pedido_repo.dart';

class PagamentoRepo {
  final PedidoRepo _pedidos;

  PagamentoRepo({PedidoRepo? pedidos}) : _pedidos = pedidos ?? PedidoRepo();

  Future<void> finalizarPedido({
    required int pedidoId,
    required int usuarioId,
    required String perfil,
    required String formaPagamento,
  }) =>
      _pedidos.finalizarPedido(
        pedidoId: pedidoId,
        usuarioId: usuarioId,
        perfil: perfil,
        formaPagamento: formaPagamento,
      );

  Future<void> estornarPedido({
    required int pedidoId,
    required int usuarioId,
    required String perfil,
  }) =>
      _pedidos.estornarPedido(
        pedidoId: pedidoId,
        usuarioId: usuarioId,
        perfil: perfil,
      );
}
