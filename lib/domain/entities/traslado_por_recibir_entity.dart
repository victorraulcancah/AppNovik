/// Un producto de un traslado que el almacén de destino todavía tiene que recibir.
class ProductoPorRecibir {
  final int id;
  final String codigo;
  final String descripcion;
  final String? marca;
  final String? categoria;
  final double cantidad;

  /// Ya entró al almacén de destino.
  final bool aceptado;

  const ProductoPorRecibir({
    required this.id,
    required this.codigo,
    required this.descripcion,
    this.marca,
    this.categoria,
    required this.cantidad,
    this.aceptado = false,
  });
}

/// Un traslado entre almacenes pendiente de recepción (`GET /stock-transfer/por-recibir`): el almacén de destino lo
/// recibe completo o lo rechaza con un comentario (pedido del cliente, 15/12).
class TrasladoPorRecibir {
  final int id;

  /// `T001-0001`.
  final String documento;
  final int origenId;
  final String origen;
  final int destinoId;
  final String destino;
  final DateTime? fecha;
  final String? registradoPor;
  final List<ProductoPorRecibir> productos;

  const TrasladoPorRecibir({
    required this.id,
    required this.documento,
    required this.origenId,
    required this.origen,
    required this.destinoId,
    required this.destino,
    this.fecha,
    this.registradoPor,
    this.productos = const [],
  });

  /// Las unidades que faltan por recibir.
  double get unidades => productos.fold(0, (suma, p) => suma + (p.aceptado ? 0 : p.cantidad));

  /// Con algún producto ya recibido no se puede rechazar (se recibe completo o se rechaza completo).
  bool get conRecibidos => productos.any((p) => p.aceptado);
}
