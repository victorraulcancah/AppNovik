/// "Tipo de reporte" de Tracking: por quién se reparte la venta del año (el `dimension` de
/// `/ventas/reporte-tracking`, el "Analizar por" de la web).
enum TrackingDimension {
  vendedor('Ejecutivo comercial', 'ejecutivo'),
  cliente('Cliente', 'cliente'),
  marca('Marca', 'marca'),
  categoria('Categoría', 'categoría'),
  producto('Producto', 'producto');

  /// Lo que se ve en el selector.
  final String label;

  /// Cómo se nombra a uno solo ("Todos los ejecutivos", "Elegir cliente").
  final String singular;

  const TrackingDimension(this.label, this.singular);
}

/// Una fila de Tracking: un ejecutivo, cliente, marca, categoría o producto, con su venta de cada mes.
class TrackingRow {
  final String id;
  final String name;

  /// RUC/DNI, solo de los clientes: también se busca por él (pedido del cliente, 15/12).
  final String? documento;

  /// Venta de enero a diciembre (12 valores, en soles).
  final List<double> meses;

  const TrackingRow({required this.id, required this.name, this.documento, required this.meses});

  double get total => meses.fold(0, (a, b) => a + b);
}

/// El reporte Tracking de un año: la venta de cada mes (de todos o de una fila) y las filas.
class TrackingReport {
  final int anio;

  /// Mes de referencia que eligió el servidor: el actual si es este año, diciembre si es uno pasado.
  final int mes;

  final TrackingDimension dimension;

  /// Los años con ventas, del más reciente al más antiguo (los que ofrece el selector).
  final List<int> aniosDisponibles;

  /// Venta de cada mes sumando todas las filas (12 valores).
  final List<double> meses;

  final List<TrackingRow> filas;

  const TrackingReport({
    required this.anio,
    required this.mes,
    required this.dimension,
    required this.aniosDisponibles,
    required this.meses,
    required this.filas,
  });
}
