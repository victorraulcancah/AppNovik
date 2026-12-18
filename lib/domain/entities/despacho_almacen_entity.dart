import 'dart:math' as math;

import 'despacho_entity.dart';

/// Almacén y reparto de un pedido de la Gestión de despachos (ver `GestionDespachosController` en 7power): la
/// preparación (paso 1), el embalaje y la documentación (paso 2), la salida (En camino), la entrega y el historial
/// de pasos. Es lo que abre el "ojito" de la web desde "Por preparar" en adelante.

/// Un producto del pedido en la preparación, con lo verificado: si el código de barras coincidió, los números de
/// serie escaneados y si se confirmó.
class DespachoProductoPreparacion {
  /// Línea de la venta (`product_sale.id`): con ella se guarda la verificación.
  final int productSaleId;
  final String codigo;
  final String nombre;
  final String? descripcion;
  final String? categoria;
  final String? marca;

  /// Foto como la guarda el servidor (`/storage/images/...`) o `null` sin foto.
  final String? img;

  /// Código de barras registrado en el producto (EAN). Sin él no se puede escanear.
  final String? codBarra;
  final double cantidad;
  final bool codigoOk;
  final List<String> series;
  final bool verificado;

  const DespachoProductoPreparacion({
    required this.productSaleId,
    required this.codigo,
    required this.nombre,
    required this.descripcion,
    required this.categoria,
    required this.marca,
    required this.img,
    required this.codBarra,
    required this.cantidad,
    required this.codigoOk,
    required this.series,
    required this.verificado,
  });

  /// Unidades a preparar: una cantidad con decimales cuenta como la unidad siguiente (como la web y el servidor).
  int get unidades => cantidad.ceil();

  /// Unidades verificadas: todas si se confirmó el producto; si no, las que ya tienen número de serie.
  int get verificadas => verificado ? unidades : math.min(series.length, unidades);
}

/// Una verificación adicional del pedido (pedido del cliente, 16/12): con el pedido Listo o En camino, almacén vuelve
/// a contar los productos por seguridad. La primera es la de la preparación.
class DespachoRecuento {
  /// 2 = segunda, 3 = tercera…
  final int numero;

  /// Líneas de la venta (`product_sale.id`) ya contadas.
  final Set<int> productos;

  /// Quien la finalizó (o, a medias, quien la empezó), "Gustavo M.".
  final String? por;
  final bool finalizada;

  const DespachoRecuento({required this.numero, this.productos = const {}, this.por, this.finalizada = false});

  String get titulo => switch (numero) {
    2 => 'Segunda verificación',
    3 => 'Tercera verificación',
    _ => '$numero.ª verificación',
  };
}

/// Paso 1 de almacén (`GET /gestion-despachos/{saleId}/preparacion`).
class DespachoPreparacion {
  final int saleId;

  /// Nota de venta (V001-7359).
  final String documento;
  final String? cliente;
  final ModalidadDespacho? modalidad;

  /// Indicaciones de despacho del vendedor: se ven desde "Por preparar" (video del cliente del 10/12).
  final String? indicaciones;

  /// Quien las dejó (nombre e inicial del apellido, "George B.").
  final String? vendedor;
  final EstadoDespacho estado;

  /// 1 = preparación; 2 = embalaje y documentación (también en Listo, En camino y Entregado).
  final int paso;
  final DateTime? inicio;
  final DateTime? fin;
  final String? preparadoPor;
  final List<DespachoProductoPreparacion> productos;

  /// Prepara y embala: todos menos el vendedor y el chofer.
  final bool puedePreparar;

  /// Incidencias sin resolver: con alguna, la preparación no sigue.
  final int incidenciasAbiertas;

  /// Código del despacho (D001-0010).
  final String? codigo;

  /// Solo chofer: puede reportar la incidencia de un pedido En camino.
  final bool esChofer;

  /// El documento se anuló: no se sigue con él.
  final AnulacionDocumento? anulado;

  /// Las verificaciones adicionales, por orden; `null` si el servidor todavía no las tiene.
  final List<DespachoRecuento>? verificaciones;

  const DespachoPreparacion({
    this.anulado,
    this.verificaciones,
    this.codigo,
    this.esChofer = false,
    this.indicaciones,
    this.vendedor,
    required this.saleId,
    required this.documento,
    required this.cliente,
    required this.modalidad,
    required this.estado,
    required this.paso,
    required this.inicio,
    required this.fin,
    required this.preparadoPor,
    required this.productos,
    required this.puedePreparar,
    required this.incidenciasAbiertas,
  });

  int get totalUnidades => productos.fold(0, (s, p) => s + p.unidades);
  int get totalVerificadas => productos.fold(0, (s, p) => s + p.verificadas);
  bool get todosConfirmados => productos.isNotEmpty && productos.every((p) => p.verificado);

  /// La verificación adicional que toca: la que quedó a medias o la siguiente.
  DespachoRecuento get recuentoQueToca {
    final ultima = verificaciones?.lastOrNull;
    if (ultima == null) return const DespachoRecuento(numero: 2);
    return ultima.finalizada ? DespachoRecuento(numero: ultima.numero + 1) : ultima;
  }

  /// Máximo 3 verificaciones por pedido, contando la de la preparación (pedido del cliente, 16/12).
  bool get quedanVerificaciones => verificaciones != null && recuentoQueToca.numero <= 3;

  /// Preparando y todavía en el paso 1 (se verifican los productos).
  bool get preparando => estado == EstadoDespacho.preparando && paso == 1;
}

/// Lo que registró el vendedor en la Información de despacho, en texto listo para mostrar (`detalleDespacho`).
class DespachoDetalle {
  final ModalidadDespacho? modalidad;
  final String? receptor;
  final String? documento;

  /// "DNI", "RUC", "CARNÉ DE EXTRANJERÍA" o "PASAPORTE": el documento de quien recibe.
  final String? documentoTipo;
  final String? telefono;
  final bool cobrar;
  final double? importe;

  /// `PEN` o `USD`.
  final String moneda;
  final String? agencia;
  final String? sucursal;
  final String? sucursalDireccion;
  final String? destino;

  /// `recojo` o `domicilio`.
  final String? entregaAgencia;

  /// `origen` o `destino`.
  final String? pagoFlete;
  final String? direccion;
  final String? ubicacion;
  final String? distrito;
  final String? referencia;

  /// Ya formateada por el servidor (02/12/2026).
  final String? fechaEntrega;
  final String? horario;
  final String? almacen;
  final String? almacenDireccion;
  final String? indicaciones;

  /// Dirección de la sede de la agencia donde se deja el envío (su primera sede de origen).
  final String? agenciaDireccionOrigen;

  const DespachoDetalle({
    this.agenciaDireccionOrigen,
    required this.modalidad,
    required this.receptor,
    required this.documento,
    this.documentoTipo,
    required this.telefono,
    required this.cobrar,
    required this.importe,
    required this.moneda,
    required this.agencia,
    required this.sucursal,
    required this.sucursalDireccion,
    required this.destino,
    required this.entregaAgencia,
    required this.pagoFlete,
    required this.direccion,
    required this.ubicacion,
    required this.distrito,
    required this.referencia,
    required this.fechaEntrega,
    required this.horario,
    required this.almacen,
    required this.almacenDireccion,
    required this.indicaciones,
  });

  String get simbolo => moneda == 'USD' ? r'$' : 'S/';
}

/// Un paso del despacho con quién lo hizo y cuándo (pedido del cliente: registrar quién hace cada proceso).
class DespachoPasoHistorial {
  final EstadoDespacho estado;
  final String titulo;
  final DateTime? fecha;

  /// Nombre e inicial del apellido ("Gustavo M.").
  final String? por;
  final String? detalle;

  const DespachoPasoHistorial({
    required this.estado,
    required this.titulo,
    required this.fecha,
    required this.por,
    required this.detalle,
  });
}

/// Un usuario con rol chofer de la empresa, para asignarle la salida.
class DespachoChofer {
  final int id;
  final String name;
  const DespachoChofer({required this.id, required this.name});
}

/// La guía de remisión de la venta (TG01-0003).
class DespachoGuia {
  final int id;
  final String numero;
  const DespachoGuia({required this.id, required this.numero});
}

/// Paso 2 de almacén (`GET /gestion-despachos/{saleId}/embalaje`): embalaje, documentación, salida y entrega.
/// Un despacho al que se vincula otro con 0 bultos: "V001-7787 · D001-0058 · 3 bultos · Listo" (pedido del cliente,
/// 15/12): nota de venta, despacho, bultos y estado.
class DespachoVinculado {
  final int id;
  final String documento;

  /// Código del despacho (D001-0058).
  final String? despacho;
  final int bultos;
  final EstadoDespacho estado;
  const DespachoVinculado({
    required this.id,
    required this.documento,
    this.despacho,
    required this.bultos,
    required this.estado,
  });

  String get texto => [documento, ?despacho, '$bultos bulto${bultos == 1 ? '' : 's'}', estado.etiqueta].join(' · ');
}

class DespachoEmbalaje {
  final int saleId;

  /// Nota de venta (V001-7359).
  final String documento;

  /// Código del despacho (D001-0010): el que va en las etiquetas.
  final String? codigo;
  final EstadoDespacho estado;
  final int paso;
  final DespachoDetalle detalle;
  final int unidades;
  final int verificadas;
  final int? bultos;

  /// Con 0 bultos, el despacho listo del mismo cliente en cuyo paquete va: sale y se entrega con él.
  final DespachoVinculado? incluidoEn;

  /// Los pedidos que van dentro del paquete de este.
  final List<DespachoVinculado> incluidos;

  /// Los despachos listos del mismo cliente en los que se puede incluir.
  final List<DespachoVinculado> vinculables;

  /// Peso que vale: el escrito a mano o el calculado con los productos.
  final double peso;
  final double pesoCalculado;
  final bool pesoManual;
  final bool conGuia;
  final DespachoGuia? guia;
  final DateTime? listoAt;
  final List<DespachoPasoHistorial> historial;

  /// Firma de quien recibió, como data URL (`data:image/png;base64,...`), si se firmó al entregar.
  final String? firma;
  final bool puedePreparar;
  final int incidenciasAbiertas;

  /// Saca el pedido a reparto y lo entrega: todos menos el vendedor.
  final bool puedeRepartir;

  /// Solo chofer: el que marca la salida se lleva el pedido.
  final bool esChofer;

  /// Chofer que lleva el pedido.
  final String? chofer;
  final List<DespachoChofer> choferes;

  /// Entregado por agencia con su comprobante en PDF.
  final bool tieneComprobante;

  /// Delivery y retiro en tienda entregados: su constancia de entrega en PDF (pedido del cliente, 17/12).
  final bool tieneConstancia;

  /// En los 5 minutos después de entregar por agencia, el comprobante se puede cambiar (pedido del cliente, 17/12).
  final bool puedeCambiarComprobante;
  final DateTime? cambiarComprobanteHasta;

  /// Quién lo lleva ("Gustavo M." o el nombre escrito al salir) y cuándo salió.
  final String? responsable;
  final DateTime? enCaminoAt;

  const DespachoEmbalaje({
    this.incluidoEn,
    this.incluidos = const [],
    this.vinculables = const [],
    this.tieneComprobante = false,
    this.tieneConstancia = false,
    this.puedeCambiarComprobante = false,
    this.cambiarComprobanteHasta,
    this.responsable,
    this.enCaminoAt,
    required this.saleId,
    required this.documento,
    required this.codigo,
    required this.estado,
    required this.paso,
    required this.detalle,
    required this.unidades,
    required this.verificadas,
    required this.bultos,
    required this.peso,
    required this.pesoCalculado,
    required this.pesoManual,
    required this.conGuia,
    required this.guia,
    required this.listoAt,
    required this.historial,
    required this.firma,
    required this.puedePreparar,
    required this.incidenciasAbiertas,
    required this.puedeRepartir,
    required this.esChofer,
    required this.chofer,
    required this.choferes,
  });

  /// Embalando: se escriben los bultos, el peso y si lleva guía.
  bool get editable => puedePreparar && estado == EstadoDespacho.preparando && paso == 2;

  /// Los bultos y el peso se corrigen también con el pedido Listo, hasta que sale (pedido del cliente).
  bool get editaBultos => editable || (puedePreparar && estado == EstadoDespacho.listo);
}

/// La acción del último tramo que le toca al pedido: salir (En camino) o entregarse. Todas las modalidades, también
/// el retiro en tienda, pasan por En camino antes de entregarse (confirmado por el cliente, 10/12).
enum DespachoAccionSalida { enCamino, entregado }

extension DespachoEmbalajeSalida on DespachoEmbalaje {
  DespachoAccionSalida? get accionSalida {
    // Lo que va dentro del paquete de otro pedido sale y se entrega con él.
    if (!puedeRepartir || incluidoEn != null) return null;
    return switch (estado) {
      EstadoDespacho.listo => DespachoAccionSalida.enCamino,
      EstadoDespacho.enCamino => DespachoAccionSalida.entregado,
      _ => null,
    };
  }
}

/// Formato de las etiquetas de despacho: A4 (dos por hoja) o ticket de 80 mm (una por etiqueta).
enum DespachoFormatoEtiqueta {
  a4('a4', 'A4'),
  ticket('80mm', 'Ticket 80 mm');

  /// Valor de `?formato=` en el servidor.
  final String key;
  final String titulo;
  const DespachoFormatoEtiqueta(this.key, this.titulo);
}

/// Lo que se manda al marcar el pedido entregado.
class DespachoEntrega {
  final String recibidoPor;
  final String? recibidoDocumento;
  final String? observacion;

  /// Firma de quien recibe como data URL (`data:image/png;base64,...`), opcional.
  final String? firma;

  /// Por agencia: el comprobante en PDF como data URL (`data:application/pdf;base64,...`); no se pide quién recibe.
  final String? comprobante;

  const DespachoEntrega({
    this.recibidoPor = '',
    this.recibidoDocumento,
    this.observacion,
    this.firma,
    this.comprobante,
  });
}
