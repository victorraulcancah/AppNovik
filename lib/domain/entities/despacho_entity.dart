import 'package:flutter/material.dart';

/// Gestión de despachos (módulo de la web `gestion-despachos`, ver `GestionDespachosController` en 7power): las
/// ventas a despachar en sus 6 estados. Tipos comunes a todo el módulo; cada parte (Información de despacho,
/// almacén, reportes, agencias) tiene los suyos en su propio archivo.

/// Los 6 estados en orden, con el color e ícono de la web (pedido del cliente: cada estado con su color).
enum EstadoDespacho {
  porConfirmar('por_confirmar', 'Por confirmar', 'Por confirmar', 'Pendiente de confirmación del vendedor',
      Color(0xFFB45309), Icons.assignment_outlined),
  porPreparar('por_preparar', 'Por preparar', 'Por preparar', 'Pendiente de atención de almacén', Color(0xFF64748B),
      Icons.inventory_2_outlined),
  preparando('preparando', 'Preparando', 'Preparando', 'Preparación en proceso', Color(0xFF0284C7),
      Icons.qr_code_scanner),
  listo('listo', 'Listos', 'Listo', 'Preparación finalizada', Color(0xFF2563EB), Icons.inventory),
  enCamino('en_camino', 'En camino', 'En camino', 'Pedido en traslado', Color(0xFF0E7490), Icons.local_shipping_outlined),
  entregado('entregado', 'Entregados', 'Entregado', 'Proceso culminado', Color(0xFF15803D), Icons.check_circle_outline),

  /// Fuera de las tarjetas (pedido del cliente, video "resolver incidencias"): con una incidencia registrada el pedido
  /// queda en "Incidencia" hasta resolverla (el chip "Incidencias" de la lista).
  incidencia('incidencia', 'Incidencias', 'Incidencia', 'Pedido detenido hasta resolver su incidencia',
      Color(0xFFD97706), Icons.warning_amber_rounded),

  /// El despacho cerrado al resolver una incidencia (documento reemplazado o rechazo definitivo): sale de la lista.
  anulado('anulado', 'Anulados', 'Anulado', 'Despacho cerrado al resolver una incidencia', Color(0xFF64748B),
      Icons.block);

  /// Los 6 estados de las tarjetas, en orden (sin Incidencia ni Anulado).
  static const tarjetas = [porConfirmar, porPreparar, preparando, listo, enCamino, entregado];

  /// Valor que usa el backend (`por_confirmar`…).
  final String key;

  /// Nombre de la tarjeta (plural: "Listos", "Entregados").
  final String titulo;

  /// Nombre de la etiqueta de una fila (singular: "Listo", "Entregado").
  final String etiqueta;
  final String descripcion;
  final Color color;
  final IconData icono;

  const EstadoDespacho(this.key, this.titulo, this.etiqueta, this.descripcion, this.color, this.icono);

  static EstadoDespacho fromKey(String? key) =>
      values.firstWhere((e) => e.key == key, orElse: () => EstadoDespacho.porConfirmar);
}

/// Modalidad de entrega que elige el vendedor en la Información de despacho.
enum ModalidadDespacho {
  delivery('delivery', 'Delivery (Lima)', 'Delivery', Icons.local_shipping_outlined),
  agencia('agencia', 'Envío a agencia', 'Agencia', Icons.apartment_outlined),
  tienda('tienda', 'Retiro en tienda', 'Retiro', Icons.storefront_outlined);

  final String key;

  /// Nombre en el formulario ("Delivery (Lima)").
  final String titulo;

  /// Nombre corto en la lista ("Delivery").
  final String lista;
  final IconData icono;

  const ModalidadDespacho(this.key, this.titulo, this.lista, this.icono);

  static ModalidadDespacho? fromKey(String? key) {
    for (final m in values) {
      if (m.key == key) return m;
    }
    return null;
  }
}

/// Dirección del delivery para abrirla en Waze o Google Maps: el texto completo y la calle con su ubigeo.
class RutaDespacho {
  final String texto;
  final String direccion;
  final String? departmentId;
  final String? provinceId;
  final String? districtId;

  const RutaDespacho({
    required this.texto,
    required this.direccion,
    this.departmentId,
    this.provinceId,
    this.districtId,
  });
}

/// Lo verificado de un pedido que se está preparando, en unidades (Preparando 5/10).
class AvancePreparacion {
  final int verificadas;
  final int unidades;
  const AvancePreparacion({required this.verificadas, required this.unidades});
}

/// Un pedido de la lista (una fila de la tabla de la web).
/// Cuándo y quién anuló el documento de un pedido (PDF del cliente del 14/12).
class AnulacionDocumento {
  final DateTime? fecha;
  final String? por;

  const AnulacionDocumento({required this.fecha, required this.por});
}

class FilaDespacho {
  final int saleId;

  /// Documento de la venta: factura o boleta si tiene comprobante (F001-2451); si no, la nota de venta (V001-7556).
  final String documento;
  final DateTime? fecha;
  final String? cliente;
  final String? ejecutivo;
  final ModalidadDespacho? modalidad;
  final EstadoDespacho estado;

  /// Destino corto: el distrito del delivery, la agencia o el almacén de retiro.
  final String? destino;

  /// Por agencia: su nombre completo (razón social) y a dónde llega ("AREQUIPA · JOSÉ LUIS BUSTAMANTE Y RIVERO").
  final String? agenciaNombre;
  final String? agenciaDestino;
  final RutaDespacho? ruta;
  final bool cobrar;
  final double? importe;

  /// `PEN` o `USD`.
  final String? moneda;
  final int? bultos;

  /// Va dentro del paquete de otro pedido del mismo cliente (0 bultos): su número de venta ("V001-7787").
  final String? incluidoEn;

  /// Peso en kg que quedó al embalar (`null`: sin peso).
  final double? peso;
  final String? chofer;

  /// La orden de despacho (D001-0006): existe desde que se confirma.
  final String? despacho;

  /// Quien tiene el pedido en su etapa: el auxiliar que prepara o embaló, o el chofer (nombre e inicial).
  final String? responsable;
  final AvancePreparacion? avance;

  /// Devuelto por almacén para corrección: lo que hay que corregir.
  final String? devuelto;

  /// Incidencias sin resolver del pedido.
  final int incidencias;

  /// Del que está en "Incidencia": la etapa en la que se registró (a donde vuelve al resolverla).
  final EstadoDespacho? etapa;

  /// Documento anulado hoy (`null`: vigente). Se ve en su estado, con aviso y sin contar.
  final AnulacionDocumento? anulado;

  /// Ya se hizo la tercera verificación, que es la última.
  final bool verificacionesCompletas;

  const FilaDespacho({
    this.verificacionesCompletas = false,
    required this.saleId,
    required this.documento,
    required this.fecha,
    required this.cliente,
    required this.ejecutivo,
    required this.modalidad,
    required this.estado,
    required this.destino,
    required this.ruta,
    required this.cobrar,
    required this.importe,
    required this.moneda,
    required this.bultos,
    required this.chofer,
    required this.despacho,
    required this.responsable,
    required this.avance,
    required this.devuelto,
    required this.incidencias,
    this.etapa,
    this.anulado,
    this.peso,
    this.incluidoEn,
    this.agenciaNombre,
    this.agenciaDestino,
  });

  String get simbolo => moneda == 'USD' ? r'$' : 'S/';
}

/// La lista de la Gestión de despachos y lo que puede hacer el usuario (lo decide el servidor por su rol).
class ListaDespachos {
  final List<FilaDespacho> filas;

  /// Vendedor: solo ve sus pedidos.
  final bool soloPropios;

  /// Abre el documento de la venta y la Información de despacho: todos menos almacén y chofer.
  final bool puedeAbrir;

  /// Prepara y embala: todos menos el vendedor y el chofer.
  final bool puedePreparar;

  /// Saca el pedido a reparto (En camino) y lo entrega.
  final bool puedeRepartir;

  /// Solo chofer: ve los pedidos que le tocan.
  final bool esChofer;
  final bool puedeReporte;

  /// Cambia el estado de las incidencias (darles solución).
  final bool puedeResolver;

  const ListaDespachos({
    required this.filas,
    required this.soloPropios,
    required this.puedeAbrir,
    required this.puedePreparar,
    required this.puedeRepartir,
    required this.esChofer,
    required this.puedeReporte,
    required this.puedeResolver,
  });
}

/// Filtros del botón de filtros. Las fechas las aplica el servidor (sin fechas: lo que está en curso y los entregados
/// de hoy); lo demás se filtra en la app, así las tarjetas de estado cuentan lo filtrado.
class FiltrosDespachos {
  final DateTimeRange? fechas;
  final ModalidadDespacho? modalidad;
  final List<String> ejecutivos;
  final List<String> clientes;

  /// Solo los documentos anulados (pedido del cliente, 14/12).
  final bool anulados;

  const FiltrosDespachos({
    this.fechas,
    this.modalidad,
    this.ejecutivos = const [],
    this.clientes = const [],
    this.anulados = false,
  });

  int get cuantos => (fechas != null ? 1 : 0) + (modalidad != null ? 1 : 0) + (ejecutivos.isNotEmpty ? 1 : 0) +
      (clientes.isNotEmpty ? 1 : 0) + (anulados ? 1 : 0);

  FiltrosDespachos copyWith({
    DateTimeRange? fechas,
    bool sinFechas = false,
    ModalidadDespacho? modalidad,
    bool sinModalidad = false,
    List<String>? ejecutivos,
    List<String>? clientes,
    bool? anulados,
  }) =>
      FiltrosDespachos(
        fechas: sinFechas ? null : (fechas ?? this.fechas),
        modalidad: sinModalidad ? null : (modalidad ?? this.modalidad),
        ejecutivos: ejecutivos ?? this.ejecutivos,
        clientes: clientes ?? this.clientes,
        anulados: anulados ?? this.anulados,
      );
}

/// Estado de una incidencia del despacho, con su color (el de la web).
enum EstadoIncidencia {
  pendiente('pendiente', 'Pendiente', Color(0xFFE11D48), Icons.error_outline),
  enRevision('en_revision', 'En revisión', Color(0xFFD97706), Icons.schedule),
  resuelta('resuelta', 'Resuelta', Color(0xFF15803D), Icons.check_circle_outline);

  final String key;
  final String titulo;
  final Color color;
  final IconData icono;

  const EstadoIncidencia(this.key, this.titulo, this.color, this.icono);

  static EstadoIncidencia fromKey(String? key) =>
      values.firstWhere((e) => e.key == key, orElse: () => EstadoIncidencia.pendiente);
}

/// Una incidencia de un pedido (producto dañado, cliente ausente…): quién la registró, en qué etapa y su solución.
class IncidenciaDespacho {
  final int id;

  /// INC-0001.
  final String codigo;
  final int saleId;
  final String documento;
  final String motivo;
  final String motivoTexto;

  /// Estado del pedido cuando se registró.
  final EstadoDespacho etapa;
  final String? comentario;
  final EstadoIncidencia estado;
  final String? solucion;
  final String registradoPor;
  final String? resueltoPor;
  final DateTime? fecha;

  /// Minutos abierta (o hasta que se resolvió).
  final int minutos;

  /// "Resolver incidencia": el despacho (D001), el estado del pedido ahora, quién se encarga y las soluciones del motivo.
  final String? despacho;
  final EstadoDespacho? despachoEstado;
  final String? responsable;
  final List<SolucionIncidencia> soluciones;

  /// De la resuelta (o devuelta al vendedor): la solución aplicada y lo que pasó con el pedido.
  final String? solucionTipo;
  final String? solucionTexto;
  final AccionIncidencia? accion;
  final String? accionTexto;
  final String? nuevoDocumento;
  final DateTime? fechaReprogramada;

  /// Producto dañado o faltante: qué productos y cuántos; y si se adjuntó una foto (se pide aparte).
  final List<ProductoAfectado> productos;
  final bool tieneEvidencia;

  const IncidenciaDespacho({
    required this.id,
    required this.codigo,
    required this.saleId,
    required this.documento,
    required this.motivo,
    required this.motivoTexto,
    required this.etapa,
    required this.comentario,
    required this.estado,
    required this.solucion,
    required this.registradoPor,
    required this.resueltoPor,
    required this.fecha,
    required this.minutos,
    this.despacho,
    this.despachoEstado,
    this.responsable,
    this.soluciones = const [],
    this.solucionTipo,
    this.solucionTexto,
    this.accion,
    this.accionTexto,
    this.nuevoDocumento,
    this.fechaReprogramada,
    this.productos = const [],
    this.tieneEvidencia = false,
  });

  /// Se resuelve con el pedido en "Incidencia"; la devuelta al vendedor se resuelve sola cuando la confirma de nuevo.
  bool get resolvible =>
      estado != EstadoIncidencia.resuelta && despachoEstado == EstadoDespacho.incidencia && soluciones.isNotEmpty;
}

/// Lo que pasa con el pedido al resolver una incidencia: sigue en su etapa, regresa a Listo con la nueva fecha, vuelve
/// al vendedor o se cierra el despacho.
enum AccionIncidencia {
  continuar('continuar'),
  listo('listo'),
  porConfirmar('por_confirmar'),
  anulado('anulado');

  final String key;
  const AccionIncidencia(this.key);

  static AccionIncidencia? fromKey(String? key) => values.where((e) => e.key == key).firstOrNull;
}

/// Lo que pide una solución además de la observación.
enum RequisitoSolucion {
  /// El nuevo documento de venta (y verificar la anulación del original).
  documento('documento'),

  /// La nueva fecha de entrega.
  fecha('fecha'),

  /// Una verificación (información validada, autorización del cliente).
  verificado('verificado');

  final String key;
  const RequisitoSolucion(this.key);

  static RequisitoSolucion? fromKey(String? key) => values.where((e) => e.key == key).firstOrNull;
}

/// Una solución posible para el motivo de la incidencia (Mercadería localizada, Entrega reprogramada…).
class SolucionIncidencia {
  final String value;
  final String label;
  final AccionIncidencia accion;

  /// "Continuar preparación", "Reprogramar entrega", "Cerrar despacho original"…
  final String accionTexto;

  /// La línea bajo la "Acción resultante" ("Se habilitará el proceso si no existen otros bloqueos pendientes.").
  final String? accionAyuda;
  final RequisitoSolucion? requiere;

  const SolucionIncidencia({
    required this.value,
    required this.label,
    required this.accion,
    required this.accionTexto,
    this.accionAyuda,
    this.requiere,
  });
}

/// Un motivo de incidencia que se puede registrar en la etapa actual del pedido.
class MotivoIncidencia {
  final String value;
  final String label;
  const MotivoIncidencia({required this.value, required this.label});
}

/// Lo que devuelve `GET /gestion-despachos/{saleId}/incidencias`: los motivos permitidos ahora (vacío si en este
/// estado o para este usuario no se registran) y las incidencias que ya tiene el pedido.
class IncidenciasPedido {
  final EstadoDespacho estado;
  final List<MotivoIncidencia> motivos;
  final List<IncidenciaDespacho> incidencias;

  /// Lo que lleva el pedido, para elegir los productos afectados.
  final List<ProductoDelPedido> productos;

  const IncidenciasPedido({
    required this.estado,
    required this.motivos,
    required this.incidencias,
    this.productos = const [],
  });
}

/// Los motivos que piden elegir los productos afectados (como `DespachoIncidencia::CON_PRODUCTOS`).
const motivosConProductos = {'producto_danado', 'faltante'};

/// Un producto del pedido: su código y lo que pidió el cliente.
class ProductoDelPedido {
  final int productSaleId;
  final String codigo;
  final String nombre;
  final double cantidad;

  const ProductoDelPedido({
    required this.productSaleId,
    required this.codigo,
    required this.nombre,
    required this.cantidad,
  });
}

/// Lo que se manda al registrar: cuántas unidades de una línea del pedido están dañadas o faltan.
class ProductoReportado {
  final int productSaleId;
  final double cantidad;
  final String? serie;

  const ProductoReportado({required this.productSaleId, required this.cantidad, this.serie});
}

/// Un producto de una incidencia ya registrada.
class ProductoAfectado {
  final String codigo;
  final String nombre;
  final double solicitado;
  final double cantidad;
  final String? serie;

  const ProductoAfectado({
    required this.codigo,
    required this.nombre,
    required this.solicitado,
    required this.cantidad,
    this.serie,
  });
}

/// Tiempo legible a partir de minutos, como la web: "45 min", "3 h 10 min", "2 d 4 h".
String tiempoDespacho(int minutos) {
  if (minutos < 60) return '$minutos min';
  if (minutos < 1440) return '${minutos ~/ 60} h ${minutos % 60} min';
  return '${minutos ~/ 1440} d ${(minutos % 1440) ~/ 60} h';
}
