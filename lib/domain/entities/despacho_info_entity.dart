import 'despacho_entity.dart';

/// Información de despacho (`GET /gestion-despachos/{saleId}`, ver `GestionDespachosController::show` en 7power): lo
/// que el ejecutivo confirma para que almacén prepare el pedido. Trae la venta, el cliente, lo ya guardado, el
/// despacho habitual del cliente y los catálogos del formulario (medios de cobro, almacenes y agencias).

/// Entrega en la agencia de destino: el cliente recoge en la sucursal o la agencia lo lleva a su dirección.
const entregaRecojo = 'recojo';
const entregaDomicilio = 'domicilio';

/// Quién paga el flete de la agencia: quien envía (origen) o quien recibe (destino).
const fleteOrigen = 'origen';
const fleteDestino = 'destino';

class VentaDespacho {
  final int id;

  /// F001-2451 o, sin comprobante, la nota de venta (V001-7556).
  final String documento;

  /// `PEN` o `USD`.
  final String moneda;
  final double total;
  final int? warehouseId;

  const VentaDespacho({
    required this.id,
    required this.documento,
    required this.moneda,
    required this.total,
    required this.warehouseId,
  });

  String get simbolo => moneda == 'USD' ? r'$' : 'S/';
}

/// Datos del cliente de la venta: llenan el receptor y la dirección la primera vez.
class ClienteDespacho {
  final String? documento;

  /// Con qué se registró el cliente: dni, ruc, ce (carné de extranjería) o pasaporte.
  final String? tipoDocumento;
  final String nombre;
  final String? telefono;
  final String? departmentId;
  final String? provinceId;
  final String? districtId;
  final String? direccion;
  final String? referencia;

  const ClienteDespacho({
    required this.documento,
    this.tipoDocumento,
    required this.nombre,
    required this.telefono,
    required this.departmentId,
    required this.provinceId,
    required this.districtId,
    required this.direccion,
    required this.referencia,
  });
}

/// Lo que ya se confirmó para el pedido (null si nunca se confirmó).
class DespachoGuardado {
  final EstadoDespacho estado;
  final ModalidadDespacho? modalidad;
  final bool cobrar;
  final double? importeCobrar;
  final int? paymentMethodId;
  final String? receptorDocumento;

  /// dni, ruc, ce o pasaporte de quien recibe.
  final String? receptorTipoDocumento;
  final String? receptorNombre;
  final String? receptorTelefono;
  final String? departmentId;
  final String? provinceId;
  final String? districtId;
  final String? direccion;
  final String? referencia;
  final DateTime? fechaEntrega;

  /// "14:00 - 17:00".
  final String? horarioEntrega;
  final int? agenciaId;
  final int? agenciaSucursalId;

  /// [entregaRecojo] o [entregaDomicilio].
  final String? entregaAgencia;

  /// [fleteOrigen] o [fleteDestino].
  final String? pagoFlete;
  final int? warehouseId;
  final String? indicaciones;

  const DespachoGuardado({
    required this.estado,
    required this.modalidad,
    required this.cobrar,
    required this.importeCobrar,
    required this.paymentMethodId,
    required this.receptorDocumento,
    this.receptorTipoDocumento,
    required this.receptorNombre,
    required this.receptorTelefono,
    required this.departmentId,
    required this.provinceId,
    required this.districtId,
    required this.direccion,
    required this.referencia,
    required this.fechaEntrega,
    required this.horarioEntrega,
    required this.agenciaId,
    required this.agenciaSucursalId,
    required this.entregaAgencia,
    required this.pagoFlete,
    required this.warehouseId,
    required this.indicaciones,
  });
}

/// Persona que ya recibió despachos del cliente: se elige de una lista y trae su DNI y teléfono.
class ReceptorCliente {
  final int id;
  final String nombre;

  /// dni, ruc, ce (carné de extranjería) o pasaporte.
  final String? tipoDocumento;
  final String? documento;
  final String? telefono;

  const ReceptorCliente({
    required this.id,
    required this.nombre,
    required this.tipoDocumento,
    required this.documento,
    required this.telefono,
  });
}

/// Despacho habitual del cliente (pestaña "Despachos" del cliente, pedido del cliente): la modalidad con sus datos y
/// a quién se entrega. Al confirmar un despacho se actualiza con lo que se usó.
class PreferenciaDespacho {
  final ModalidadDespacho? modalidad;
  final String? receptorNombre;
  final String? receptorTipoDocumento;
  final String? receptorDocumento;
  final String? receptorTelefono;
  final int? agenciaId;
  final int? agenciaSucursalId;
  final String? entregaAgencia;
  final String? pagoFlete;
  final String? departmentId;
  final String? provinceId;
  final String? districtId;
  final String? direccion;
  final String? referencia;
  final int? warehouseId;
  final String? indicaciones;

  const PreferenciaDespacho({
    required this.modalidad,
    required this.receptorNombre,
    required this.receptorTipoDocumento,
    required this.receptorDocumento,
    required this.receptorTelefono,
    required this.agenciaId,
    required this.agenciaSucursalId,
    required this.entregaAgencia,
    required this.pagoFlete,
    required this.departmentId,
    required this.provinceId,
    required this.districtId,
    required this.direccion,
    required this.referencia,
    required this.warehouseId,
    required this.indicaciones,
  });
}

class DespachoHabitual {
  final PreferenciaDespacho? preferencia;

  /// Del último usado al primero.
  final List<ReceptorCliente> receptores;

  const DespachoHabitual({required this.preferencia, required this.receptores});
}

/// Almacén lo devolvió para corrección: qué hay que corregir, quién y cuándo.
class DevolucionDespacho {
  final String comentario;
  final String? por;
  final DateTime? fecha;

  const DevolucionDespacho({required this.comentario, required this.por, required this.fecha});
}

/// Medio de cobro: los activos de la empresa, sin Crédito, Contraentrega ni Transferencia bancaria.
class MedioCobro {
  final int id;
  final String nombre;
  const MedioCobro({required this.id, required this.nombre});
}

/// Almacén de la empresa, para el retiro en tienda.
class AlmacenRetiro {
  final int id;
  final String nombre;
  final String? direccion;
  const AlmacenRetiro({required this.id, required this.nombre, required this.direccion});
}

/// Sede de una agencia de transporte: de origen (donde se deja el envío) o de destino (donde llega).
class SucursalAgencia {
  final int id;
  final int agenciaId;

  /// `origen` o `destino`.
  final String tipo;
  final String nombre;
  final String? direccion;
  final String? departamento;
  final String? provincia;
  final String? distrito;

  const SucursalAgencia({
    required this.id,
    required this.agenciaId,
    required this.tipo,
    required this.nombre,
    required this.direccion,
    required this.departamento,
    required this.provincia,
    required this.distrito,
  });

  bool get esOrigen => tipo == 'origen';

  /// "Av. Restauración 444 · Chiclayo, Chiclayo, Lambayeque" (como `direccionSucursal` de la web).
  String get direccionCompleta {
    final lugar = [distrito, provincia, departamento].map((n) => n?.trim() ?? '').where((n) => n.isNotEmpty).join(', ');
    return [direccion?.trim() ?? '', lugar].where((t) => t.isNotEmpty).join(' · ');
  }
}

/// Agencia de transporte de la empresa con sus sedes.
class AgenciaDespacho {
  final int id;
  final String nombre;
  final bool activo;
  final List<SucursalAgencia> sucursales;

  const AgenciaDespacho({required this.id, required this.nombre, required this.activo, required this.sucursales});
}

class InformacionDespacho {
  final VentaDespacho venta;
  final ClienteDespacho? cliente;
  final DespachoGuardado? despacho;
  final DespachoHabitual habitual;
  final EstadoDespacho estado;
  final DevolucionDespacho? devolucion;

  /// El vendedor puede cambiar el despacho mientras almacén no lo haya empezado a preparar.
  final bool editable;

  /// El jefe la corrige con el pedido en "Incidencia" (Cambiar información de despacho): se guarda sin moverlo.
  final bool enIncidencia;
  final List<MedioCobro> mediosCobro;
  final List<AlmacenRetiro> almacenes;
  final List<AgenciaDespacho> agencias;

  const InformacionDespacho({
    required this.venta,
    required this.cliente,
    required this.despacho,
    required this.habitual,
    required this.estado,
    required this.devolucion,
    required this.editable,
    this.enIncidencia = false,
    required this.mediosCobro,
    required this.almacenes,
    required this.agencias,
  });
}

/// Lo que se manda a `POST /gestion-despachos/{saleId}/confirmar`. Solo van los datos de la modalidad elegida (el
/// resto en null), como guarda el servidor.
class ConfirmacionDespacho {
  final ModalidadDespacho modalidad;
  final bool cobrar;
  final double? importeCobrar;
  final int? paymentMethodId;
  final String? receptorDocumento;
  final String? receptorTipoDocumento;
  final String receptorNombre;
  final String receptorTelefono;
  final String? departmentId;
  final String? provinceId;
  final String? districtId;
  final String? direccion;
  final String? referencia;
  final DateTime? fechaEntrega;

  /// "14:00 - 17:00".
  final String? horarioEntrega;
  final int? agenciaId;
  final int? agenciaSucursalId;
  final String? entregaAgencia;
  final String? pagoFlete;
  final int? warehouseId;
  final String? indicaciones;

  const ConfirmacionDespacho({
    required this.modalidad,
    required this.cobrar,
    required this.importeCobrar,
    required this.paymentMethodId,
    required this.receptorDocumento,
    this.receptorTipoDocumento,
    required this.receptorNombre,
    required this.receptorTelefono,
    this.departmentId,
    this.provinceId,
    this.districtId,
    this.direccion,
    this.referencia,
    this.fechaEntrega,
    this.horarioEntrega,
    this.agenciaId,
    this.agenciaSucursalId,
    this.entregaAgencia,
    this.pagoFlete,
    this.warehouseId,
    this.indicaciones,
  });
}
