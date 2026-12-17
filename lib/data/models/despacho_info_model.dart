import '../../domain/entities/cliente_logistica_entity.dart';
import '../../domain/entities/despacho_entity.dart';
import '../../domain/entities/despacho_info_entity.dart';

// Lectura defensiva: los números pueden llegar como texto ("23484.00") y casi todo puede venir null.

double? _double(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim());
  return null;
}

int? _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim());
  return null;
}

bool _bool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

String? _text(dynamic v) {
  if (v == null) return null;
  final t = (v is String ? v : '$v').trim();
  return t.isEmpty ? null : t;
}

/// Ubigeo: "15", "1501", "150101" (puede llegar como número).
String? _ubigeo(dynamic v) => v is num ? '${v.toInt()}' : _text(v);

Map<String, dynamic>? _map(dynamic v) => v is Map ? v.cast<String, dynamic>() : null;

List<Map<String, dynamic>> _list(dynamic v) => v is List
    ? [
        for (final e in v)
          if (e is Map) e.cast<String, dynamic>(),
      ]
    : const [];

/// "2026-12-05" (o con hora) → día local.
DateTime? _dia(dynamic v) {
  if (v is! String || v.length < 10) return null;
  final d = DateTime.tryParse(v.substring(0, 10));
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// Fecha y hora en ISO; con zona ("…Z") se pasa a la hora del celular.
DateTime? _fechaHora(dynamic v) {
  if (v is! String) return null;
  final d = DateTime.tryParse(v);
  return d?.isUtc == true ? d!.toLocal() : d;
}

String? _nombreDe(dynamic v) => _text(_map(v)?['name']);

VentaDespacho _venta(Map<String, dynamic> j) => VentaDespacho(
  id: _int(j['id']) ?? 0,
  documento: _text(j['documento']) ?? '—',
  moneda: _text(j['moneda']) == 'USD' ? 'USD' : 'PEN',
  total: _double(j['total']) ?? 0,
  warehouseId: _int(j['warehouse_id']),
);

ClienteDespacho _cliente(Map<String, dynamic> j) => ClienteDespacho(
  documento: _text(j['documento']),
  tipoDocumento: _text(j['tipo_documento']),
  nombre: _text(j['nombre']) ?? '',
  telefono: _text(j['telefono']),
  departmentId: _ubigeo(j['department_id']),
  provinceId: _ubigeo(j['province_id']),
  districtId: _ubigeo(j['district_id']),
  direccion: _text(j['direccion']),
  referencia: _text(j['referencia']),
);

DespachoGuardado _guardado(Map<String, dynamic> j) => DespachoGuardado(
  estado: EstadoDespacho.fromKey(_text(j['estado'])),
  modalidad: ModalidadDespacho.fromKey(_text(j['modalidad'])),
  cobrar: _bool(j['cobrar']),
  importeCobrar: _double(j['importe_cobrar']),
  paymentMethodId: _int(j['payment_method_id']),
  receptorDocumento: _text(j['receptor_documento']),
  receptorTipoDocumento: _text(j['receptor_tipo_documento']),
  receptorNombre: _text(j['receptor_nombre']),
  receptorTelefono: _text(j['receptor_telefono']),
  departmentId: _ubigeo(j['department_id']),
  provinceId: _ubigeo(j['province_id']),
  districtId: _ubigeo(j['district_id']),
  direccion: _text(j['direccion']),
  referencia: _text(j['referencia']),
  fechaEntrega: _dia(j['fecha_entrega']),
  horarioEntrega: _text(j['horario_entrega']),
  agenciaId: _int(j['agencia_id']),
  agenciaSucursalId: _int(j['agencia_sucursal_id']),
  entregaAgencia: _text(j['entrega_agencia']),
  pagoFlete: _text(j['pago_flete']),
  warehouseId: _int(j['warehouse_id']),
  indicaciones: _text(j['indicaciones']),
);

ReceptorCliente _receptor(Map<String, dynamic> j) => ReceptorCliente(
  id: _int(j['id']) ?? 0,
  nombre: _text(j['nombre']) ?? '',
  tipoDocumento: _text(j['tipo_documento']),
  documento: _text(j['documento']),
  telefono: _text(j['telefono']),
);

PreferenciaDespacho _preferencia(Map<String, dynamic> j) => PreferenciaDespacho(
  modalidad: ModalidadDespacho.fromKey(_text(j['modalidad'])),
  receptorNombre: _text(j['receptor_nombre']),
  receptorTipoDocumento: _text(j['receptor_tipo_documento']),
  receptorDocumento: _text(j['receptor_documento']),
  receptorTelefono: _text(j['receptor_telefono']),
  agenciaId: _int(j['agencia_id']),
  agenciaSucursalId: _int(j['agencia_sucursal_id']),
  entregaAgencia: _text(j['entrega_agencia']),
  pagoFlete: _text(j['pago_flete']),
  departmentId: _ubigeo(j['department_id']),
  provinceId: _ubigeo(j['province_id']),
  districtId: _ubigeo(j['district_id']),
  direccion: _text(j['direccion']),
  referencia: _text(j['referencia']),
  warehouseId: _int(j['warehouse_id']),
  indicaciones: _text(j['indicaciones']),
);

DespachoHabitual _habitual(Map<String, dynamic>? j) {
  final pref = _map(j?['preferencia']);
  return DespachoHabitual(
    preferencia: pref == null ? null : _preferencia(pref),
    receptores: [
      for (final r in _list(j?['receptores']))
        if (_text(r['nombre']) != null) _receptor(r),
    ],
  );
}

/// `GET /clientes/{id}/despacho` (pestaña "Logística" del cliente).
LogisticaCliente logisticaClienteFromJson(dynamic json) {
  final j = _map(json) ?? const <String, dynamic>{};
  return LogisticaCliente(
    habitual: _habitual(j),
    cliente: _cliente(_map(j['cliente']) ?? const {}),
    agencias: agenciasDespachoFromJson(j['agencias']),
    almacenes: [
      for (final a in _list(j['almacenes']))
        if (_int(a['id']) != null)
          AlmacenRetiro(id: _int(a['id'])!, nombre: _text(a['name']) ?? '—', direccion: _text(a['direccion'])),
    ],
  );
}

/// La lista de quienes ya recibieron, como la devuelve el servidor al quitar a uno.
List<ReceptorCliente> receptoresClienteFromJson(dynamic json) => _habitual(_map(json)).receptores;

SucursalAgencia _sucursal(Map<String, dynamic> j) => SucursalAgencia(
  id: _int(j['id']) ?? 0,
  agenciaId: _int(j['agencia_id']) ?? 0,
  tipo: _text(j['tipo']) == 'origen' ? 'origen' : 'destino',
  nombre: _text(j['nombre']) ?? '—',
  direccion: _text(j['direccion']),
  departamento: _nombreDe(j['department']),
  provincia: _nombreDe(j['province']),
  distrito: _nombreDe(j['district']),
);

AgenciaDespacho _agencia(Map<String, dynamic> j) => AgenciaDespacho(
  id: _int(j['id']) ?? 0,
  nombre: _text(j['nombre']) ?? '—',
  // Las agencias antiguas no traen `activo`: cuentan como activas (la web usa `activo !== false`).
  activo: j['activo'] == null || _bool(j['activo']),
  sucursales: [for (final s in _list(j['sucursales'])) _sucursal(s)],
);

/// `GET /gestion-despachos/agencias` o la lista `agencias` de la Información de despacho.
List<AgenciaDespacho> agenciasDespachoFromJson(dynamic json) => [for (final a in _list(json)) _agencia(a)];

/// `GET /gestion-despachos/{saleId}`.
InformacionDespacho informacionDespachoFromJson(Map<String, dynamic> j) {
  final cliente = _map(j['cliente']);
  final despacho = _map(j['despacho']);
  final devolucion = _map(j['devolucion']);
  return InformacionDespacho(
    venta: _venta(_map(j['venta']) ?? const {}),
    cliente: cliente == null ? null : _cliente(cliente),
    despacho: despacho == null ? null : _guardado(despacho),
    habitual: _habitual(_map(j['habitual'])),
    estado: EstadoDespacho.fromKey(_text(j['estado'])),
    devolucion: devolucion == null
        ? null
        : DevolucionDespacho(
            comentario: _text(devolucion['comentario']) ?? '',
            por: _text(devolucion['por']),
            fecha: _fechaHora(devolucion['fecha']),
          ),
    editable: _bool(j['editable']),
    enIncidencia: _bool(j['enIncidencia']),
    mediosCobro: [
      for (final m in _list(j['mediosCobro']))
        if (_int(m['id']) != null) MedioCobro(id: _int(m['id'])!, nombre: _text(m['name']) ?? '—'),
    ],
    almacenes: [
      for (final a in _list(j['almacenes']))
        if (_int(a['id']) != null)
          AlmacenRetiro(id: _int(a['id'])!, nombre: _text(a['name']) ?? '—', direccion: _text(a['direccion'])),
    ],
    agencias: agenciasDespachoFromJson(j['agencias']),
  );
}

String _dosDigitos(int v) => v.toString().padLeft(2, '0');

/// Cuerpo de `POST /gestion-despachos/{saleId}/confirmar` (mismos nombres que manda la web).
Map<String, dynamic> confirmacionDespachoToJson(ConfirmacionDespacho c) {
  final f = c.fechaEntrega;
  return {
    'modalidad': c.modalidad.key,
    'cobrar': c.cobrar,
    'importe_cobrar': c.cobrar ? c.importeCobrar : null,
    'payment_method_id': c.cobrar ? c.paymentMethodId : null,
    'receptor_documento': c.receptorDocumento,
    'receptor_tipo_documento': c.receptorDocumento == null ? null : c.receptorTipoDocumento,
    'receptor_nombre': c.receptorNombre,
    'receptor_telefono': c.receptorTelefono,
    'department_id': c.departmentId,
    'province_id': c.provinceId,
    'district_id': c.districtId,
    'direccion': c.direccion,
    'referencia': c.referencia,
    'fecha_entrega': f == null ? null : '${f.year}-${_dosDigitos(f.month)}-${_dosDigitos(f.day)}',
    'horario_entrega': c.horarioEntrega,
    'agencia_id': c.agenciaId,
    'agencia_sucursal_id': c.agenciaSucursalId,
    'entrega_agencia': c.entregaAgencia,
    'pago_flete': c.pagoFlete,
    'warehouse_id': c.warehouseId,
    'indicaciones': c.indicaciones,
  };
}

/// Mensaje de la respuesta de confirmar ("Despacho confirmado: el pedido pasó a almacén").
String confirmacionMensajeFromJson(dynamic json) =>
    _text(_map(json)?['message']) ?? 'Despacho confirmado: el pedido pasó a almacén';
