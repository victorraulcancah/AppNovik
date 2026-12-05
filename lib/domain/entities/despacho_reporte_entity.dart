import 'despacho_entity.dart';

// Reporte de despachos (pestaña "Reportes" de la Gestión de despachos; ver `ReporteDespachosController` e
// `IncidenciasDespachoController::reporte` en 7power): Resumen, Productividad e Incidencias. El periodo va por meses
// (uno, varios o el año), igual que en la web: el servidor solo entiende `desde` y `hasta` en `YYYY-MM`.

/// Periodo del reporte: del mes de [desde] al mes de [hasta] (los dos con día 1).
class PeriodoMeses {
  final DateTime desde;
  final DateTime hasta;

  PeriodoMeses(DateTime desde, DateTime hasta)
    : desde = DateTime(desde.year, desde.month),
      hasta = DateTime(hasta.year, hasta.month);

  /// El mes en curso (lo que abre la web).
  factory PeriodoMeses.esteMes() {
    final hoy = DateTime.now();
    return PeriodoMeses(hoy, hoy);
  }

  static String _mes(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

  /// `2026-12`, como lo pide el servidor.
  String get desdeParam => _mes(desde);
  String get hastaParam => _mes(hasta);

  @override
  bool operator ==(Object other) => other is PeriodoMeses && other.desde == desde && other.hasta == hasta;

  @override
  int get hashCode => Object.hash(desde, hasta);
}

/// Una persona del despacho para el filtro (auxiliares, jefe de almacén, choferes y quienes ya hicieron un paso).
class PersonaReporte {
  final int id;
  final String name;
  const PersonaReporte({required this.id, required this.name});
}

/// Las 6 tarjetas del Resumen.
class TarjetasResumen {
  /// Pedidos que el vendedor confirmó (entraron a almacén) en el periodo.
  final int recibidos;
  final int preparados;
  final double preparadosPct;
  final int entregados;
  final double entregadosPct;
  final int unidades;
  final int bultos;

  /// No entregados con la fecha de entrega vencida (o, sin fecha, con más de [ResumenDespachos.diasRetraso] días).
  final int retrasados;

  const TarjetasResumen({
    required this.recibidos,
    required this.preparados,
    required this.preparadosPct,
    required this.entregados,
    required this.entregadosPct,
    required this.unidades,
    required this.bultos,
    required this.retrasados,
  });
}

/// Una barra de la Evolución de despachos (una semana o un mes).
class GrupoEvolucion {
  /// "01/12 – 07/12" o "Dic. 26".
  final String etiqueta;
  final int recibidos;
  final int preparados;
  final int entregados;

  const GrupoEvolucion({
    required this.etiqueta,
    required this.recibidos,
    required this.preparados,
    required this.entregados,
  });
}

/// Un pedido de la lista del Resumen.
class PedidoReporte {
  final int saleId;

  /// Documento de despacho (D001-0001).
  final String documento;

  /// Documento de la venta: factura o boleta si tiene comprobante (F001-1042), si no la nota de venta (V001-7633).
  final String venta;
  final String? cliente;
  final ModalidadDespacho? modalidad;

  /// Quien tiene el pedido en su etapa, con nombre e inicial del apellido (Gustavo M.).
  final String? responsable;

  /// Minutos en su etapa; del entregado, lo que tardó todo (de la confirmación a la entrega).
  final int? minutos;
  final EstadoDespacho estado;
  final bool retrasado;
  final DateTime? fecha;

  const PedidoReporte({
    required this.saleId,
    required this.documento,
    required this.venta,
    required this.cliente,
    required this.modalidad,
    required this.responsable,
    required this.minutos,
    required this.estado,
    required this.retrasado,
    required this.fecha,
  });
}

/// Pestaña Resumen (`GET /gestion-despachos/reporte/resumen`).
class ResumenDespachos {
  final DateTime? periodoDesde;
  final DateTime? periodoHasta;
  final TarjetasResumen tarjetas;

  /// Cuántos pedidos hay en cada estado (sin "por confirmar", que todavía no entró a almacén).
  final Map<EstadoDespacho, int> estados;

  /// Pedidos preparados por modalidad de entrega.
  final Map<ModalidadDespacho, int> modalidades;

  /// `semana` o `mes` (más de dos meses van por mes, para que no se llene de barras).
  final String agrupado;
  final List<GrupoEvolucion> evolucion;
  final List<PedidoReporte> pedidos;
  final List<PersonaReporte> personas;
  final int diasRetraso;

  /// Si abre el documento de la venta (todos menos jefe de almacén, auxiliar y chofer).
  final bool puedeAbrir;

  const ResumenDespachos({
    required this.periodoDesde,
    required this.periodoHasta,
    required this.tarjetas,
    required this.estados,
    required this.modalidades,
    required this.agrupado,
    required this.evolucion,
    required this.pedidos,
    required this.personas,
    required this.diasRetraso,
    required this.puedeAbrir,
  });
}

/// De quién es la Productividad: los auxiliares (de "Comenzar" a "Finalizar preparación") o los choferes (de
/// "En camino" a "Entregado").
enum TipoProductividad {
  auxiliares('auxiliares', 'Auxiliares'),
  choferes('choferes', 'Choferes');

  final String key;
  final String label;
  const TipoProductividad(this.key, this.label);
}

/// Totales del periodo en Productividad.
class TotalesProductividad {
  final int pedidos;
  final int bultos;
  final int unidades;

  /// Tiempo promedio por pedido, en minutos.
  final int minutos;

  const TotalesProductividad({
    required this.pedidos,
    required this.bultos,
    required this.unidades,
    required this.minutos,
  });
}

/// Un trabajador en la Productividad (diseño del cliente).
class TrabajadorProductividad {
  final int id;
  final String nombre;

  /// Días que trabajó en el periodo.
  final int dias;
  final int pedidos;
  final int bultos;
  final int unidades;

  /// Pedidos por día trabajado.
  final double porDia;

  /// Tiempo promedio por pedido.
  final int minutos;

  const TrabajadorProductividad({
    required this.id,
    required this.nombre,
    required this.dias,
    required this.pedidos,
    required this.bultos,
    required this.unidades,
    required this.porDia,
    required this.minutos,
  });
}

/// Un pedido del historial de Productividad.
class HistorialProductividad {
  final int saleId;

  /// Documento de despacho (D001-0001).
  final String documento;
  final String venta;
  final String? cliente;
  final int bultos;
  final int unidades;
  final int minutos;
  final int responsableId;
  final String responsable;

  /// Día en que terminó.
  final DateTime? fecha;

  const HistorialProductividad({
    required this.saleId,
    required this.documento,
    required this.venta,
    required this.cliente,
    required this.bultos,
    required this.unidades,
    required this.minutos,
    required this.responsableId,
    required this.responsable,
    required this.fecha,
  });
}

/// Pestaña Productividad (`GET /gestion-despachos/reporte/productividad`).
class ProductividadDespachos {
  final DateTime? periodoDesde;
  final DateTime? periodoHasta;
  final TotalesProductividad totales;

  /// De más a menos pedidos (así llega del servidor).
  final List<TrabajadorProductividad> trabajadores;
  final List<HistorialProductividad> historial;
  final List<PersonaReporte> personas;

  const ProductividadDespachos({
    required this.periodoDesde,
    required this.periodoHasta,
    required this.totales,
    required this.trabajadores,
    required this.historial,
    required this.personas,
  });
}

/// Un motivo de incidencia con cuántas hubo en el periodo.
class MotivoConteo {
  final String value;
  final String label;
  final int total;
  const MotivoConteo({required this.value, required this.label, required this.total});
}

/// Pestaña Incidencias (`GET /gestion-despachos/reporte/incidencias`). Los totales y los motivos cuentan todas las del
/// periodo; el listado viene filtrado por estado y motivo.
class IncidenciasReporte {
  final int total;
  final Map<EstadoIncidencia, int> porEstado;

  /// De más a menos.
  final List<MotivoConteo> motivos;
  final List<IncidenciaDespacho> listado;

  /// Quien ve el reporte puede darles solución (lo dice el servidor; hoy siempre `true`).
  final bool puedeResolver;

  const IncidenciasReporte({
    required this.total,
    required this.porEstado,
    required this.motivos,
    required this.listado,
    required this.puedeResolver,
  });
}
