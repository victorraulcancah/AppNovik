import 'despacho_info_entity.dart';

/// Lo de la pestaña "Logística" de un cliente (`GET /clientes/{id}/despacho`): su despacho habitual, quienes ya
/// recibieron sus pedidos, los datos del cliente para llenar lo que falte y los catálogos.
class LogisticaCliente {
  final DespachoHabitual habitual;
  final ClienteDespacho cliente;
  final List<AgenciaDespacho> agencias;
  final List<AlmacenRetiro> almacenes;

  const LogisticaCliente({
    required this.habitual,
    required this.cliente,
    required this.agencias,
    required this.almacenes,
  });
}
