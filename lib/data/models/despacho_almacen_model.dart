import '../../domain/entities/despacho_almacen_entity.dart';
import '../../domain/entities/despacho_entity.dart';
import 'despacho_model.dart' show anulacionFromJson;

// Lectura defensiva del JSON de `GestionDespachosController` (preparación, embalaje y su historial): los números
// pueden llegar como texto, los textos vacíos cuentan como nulos y una lista o un objeto que falta no rompe la pantalla.

int? _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? double.tryParse(v.trim())?.toInt();
  return null;
}

double? _double(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim());
  return null;
}

bool _bool(dynamic v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == '1' || v.toLowerCase() == 'true';
  return false;
}

String? _text(dynamic v) {
  if (v == null) return null;
  final t = (v is String ? v : '$v').trim();
  return t.isEmpty ? null : t;
}

/// Las fechas llegan en UTC (`2026-12-03T12:23:45.000000Z`): se muestran en la hora del teléfono.
DateTime? _date(dynamic v) {
  final t = _text(v);
  if (t == null) return null;
  return DateTime.tryParse(t)?.toLocal();
}

Map<String, dynamic> _map(dynamic v) => v is Map ? v.cast<String, dynamic>() : const {};

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? [
        for (final e in v)
          if (e is Map) e.cast<String, dynamic>(),
      ]
    : const [];

/// Foto del producto como en Productos: "/storage/" sola (o vacía) es que no tiene.
String? _foto(dynamic v) {
  final t = _text(v);
  if (t == null || t.replaceAll('/storage/', '').trim().isEmpty) return null;
  return t;
}

DespachoProductoPreparacion despachoProductoFromJson(Map<String, dynamic> j) => DespachoProductoPreparacion(
  productSaleId: _int(j['product_sale_id']) ?? 0,
  codigo: _text(j['codigo']) ?? '—',
  nombre: _text(j['nombre']) ?? '',
  descripcion: _text(j['descripcion']),
  categoria: _text(j['categoria']),
  marca: _text(j['marca']),
  img: _foto(j['img']),
  codBarra: _text(j['cod_barra']),
  cantidad: _double(j['cantidad']) ?? 0,
  codigoOk: _bool(j['codigo_ok']),
  series: j['series'] is List ? [for (final s in j['series'] as List) ?_text(s)] : const [],
  verificado: _bool(j['verificado']),
);

/// `GET /gestion-despachos/{saleId}/preparacion`.
DespachoPreparacion despachoPreparacionFromJson(Map<String, dynamic> j, {required int saleId}) {
  final venta = _map(j['venta']);
  return DespachoPreparacion(
    saleId: _int(venta['id']) ?? saleId,
    documento: _text(venta['documento']) ?? '',
    cliente: _text(j['cliente']),
    modalidad: ModalidadDespacho.fromKey(_text(j['modalidad'])),
    indicaciones: _text(j['indicaciones']),
    vendedor: _text(j['vendedor']),
    estado: EstadoDespacho.fromKey(_text(j['estado'])),
    paso: _int(j['paso']) ?? 1,
    inicio: _date(j['inicio']),
    fin: _date(j['fin']),
    preparadoPor: _text(j['preparadoPor']),
    productos: [for (final p in _maps(j['productos'])) despachoProductoFromJson(p)],
    puedePreparar: _bool(j['puedePreparar']),
    incidenciasAbiertas: _int(j['incidenciasAbiertas']) ?? 0,
    codigo: _text(j['codigo']),
    esChofer: _bool(j['esChofer']),
    anulado: anulacionFromJson(j['anulado']),
    verificaciones: j['verificaciones'] is List
        ? [
            for (final v in _maps(j['verificaciones']))
              DespachoRecuento(
                numero: _int(v['numero']) ?? 2,
                productos: {
                  for (final id in (v['productos'] is List ? v['productos'] as List : const []))
                    if (_int(id) != null) _int(id)!,
                },
                por: _text(v['por']),
                finalizada: _bool(v['finalizada']),
              ),
          ]
        : null,
  );
}

DespachoDetalle despachoDetalleFromJson(Map<String, dynamic> j) => DespachoDetalle(
  agenciaDireccionOrigen: _text(j['agenciaDireccionOrigen']),
  modalidad: ModalidadDespacho.fromKey(_text(j['modalidad'])),
  receptor: _text(j['receptor']),
  documento: _text(j['documento']),
  documentoTipo: _text(j['documentoTipo']),
  telefono: _text(j['telefono']),
  cobrar: _bool(j['cobrar']),
  importe: _double(j['importe']),
  moneda: _text(j['moneda']) ?? 'PEN',
  agencia: _text(j['agencia']),
  sucursal: _text(j['sucursal']),
  sucursalDireccion: _text(j['sucursalDireccion']),
  destino: _text(j['destino']),
  entregaAgencia: _text(j['entregaAgencia']),
  pagoFlete: _text(j['pagoFlete']),
  direccion: _text(j['direccion']),
  ubicacion: _text(j['ubicacion']),
  distrito: _text(j['distrito']),
  referencia: _text(j['referencia']),
  fechaEntrega: _text(j['fechaEntrega']),
  horario: _text(j['horario']),
  almacen: _text(j['almacen']),
  almacenDireccion: _text(j['almacenDireccion']),
  indicaciones: _text(j['indicaciones']),
);

DespachoPasoHistorial despachoPasoFromJson(Map<String, dynamic> j) => DespachoPasoHistorial(
  estado: EstadoDespacho.fromKey(_text(j['estado'])),
  titulo: _text(j['titulo']) ?? '',
  fecha: _date(j['fecha']),
  por: _text(j['por']),
  detalle: _text(j['detalle']),
);

/// `GET /gestion-despachos/{saleId}/embalaje`.
DespachoEmbalaje despachoEmbalajeFromJson(Map<String, dynamic> j, {required int saleId}) {
  final guia = _map(j['guia']);
  final guiaId = _int(guia['id']);
  final firma = _text(j['firma']);
  DespachoVinculado? vinculado(dynamic v) {
    final m = _map(v);
    final id = _int(m['id']);
    return id == null
        ? null
        : DespachoVinculado(
            id: id,
            documento: _text(m['documento']) ?? '',
            despacho: _text(m['despacho']),
            bultos: _int(m['bultos']) ?? 0,
            estado: EstadoDespacho.fromKey(_text(m['estado'])),
          );
  }

  return DespachoEmbalaje(
    incluidoEn: vinculado(j['incluidoEn']),
    incluidos: [for (final v in _maps(j['incluidos'])) ?vinculado(v)],
    vinculables: [for (final v in _maps(j['vinculables'])) ?vinculado(v)],
    saleId: _int(_map(j['venta'])['id']) ?? saleId,
    documento: _text(j['documento']) ?? '',
    codigo: _text(j['codigo']),
    estado: EstadoDespacho.fromKey(_text(j['estado'])),
    paso: _int(j['paso']) ?? 1,
    detalle: despachoDetalleFromJson(_map(j['detalle'])),
    unidades: _int(j['unidades']) ?? 0,
    verificadas: _int(j['verificadas']) ?? 0,
    bultos: _int(j['bultos']),
    peso: _double(j['peso']) ?? 0,
    pesoCalculado: _double(j['pesoCalculado']) ?? 0,
    pesoManual: _bool(j['pesoManual']),
    conGuia: _bool(j['conGuia']),
    guia: guiaId == null ? null : DespachoGuia(id: guiaId, numero: _text(guia['numero']) ?? ''),
    listoAt: _date(j['listoAt']),
    historial: [for (final p in _maps(j['historial'])) despachoPasoFromJson(p)],
    firma: firma != null && firma.startsWith('data:image/') ? firma : null,
    puedePreparar: _bool(j['puedePreparar']),
    incidenciasAbiertas: _int(j['incidenciasAbiertas']) ?? 0,
    puedeRepartir: _bool(j['puedeRepartir']),
    esChofer: _bool(j['esChofer']),
    chofer: _text(j['chofer']),
    choferes: [
      for (final c in _maps(j['choferes']))
        if (_int(c['id']) != null && _text(c['name']) != null)
          DespachoChofer(id: _int(c['id'])!, name: _text(c['name'])!),
    ],
    tieneComprobante: _bool(j['tieneComprobante']),
    tieneConstancia: _bool(j['tieneConstancia']),
    puedeCambiarComprobante: _bool(j['puedeCambiarComprobante']),
    cambiarComprobanteHasta: _date(j['cambiarComprobanteHasta']),
    responsable: _text(j['responsable']) ?? _text(j['chofer']),
    enCaminoAt: _date(j['enCaminoAt']),
  );
}

/// Cuerpo de `POST /gestion-despachos/{saleId}/entregado`: sin los campos vacíos.
Map<String, dynamic> despachoEntregaToJson(DespachoEntrega e) => {
  'recibido_por': _text(e.recibidoPor),
  'recibido_documento': _text(e.recibidoDocumento),
  'observacion': _text(e.observacion),
  'firma': e.firma,
  'comprobante': e.comprobante,
};

/// Respuesta de `GET /consulta/reniec`: la razón social (RUC) o los nombres y apellidos (DNI).
String? despachoNombreConsultaFromJson(dynamic j) {
  if (j is! Map) return null;
  final m = j.cast<String, dynamic>();
  final razon = _text(m['razonSocial']);
  if (razon != null) return razon;
  final partes = [_text(m['nombres']), _text(m['apellidoPaterno']), _text(m['apellidoMaterno'])].whereType<String>();
  return partes.isEmpty ? null : partes.join(' ');
}

/// El mensaje de una acción (`{"message": "Pedido en camino"}`).
String? despachoMensajeFromJson(dynamic j) => j is Map ? _text(j['message']) : null;
