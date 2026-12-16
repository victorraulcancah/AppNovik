import '../../domain/entities/despacho_entity.dart';

double? _doubleOrNull(dynamic v) {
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

String? _text(dynamic v) {
  if (v is num) return '$v';
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

bool _bool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

/// Las fechas del servidor vienen sin zona ("2026-12-04 10:30:00", hora de Lima) o en ISO con zona.
DateTime? _date(dynamic v) {
  if (v is! String || v.isEmpty) return null;
  final d = DateTime.tryParse(v);
  return d == null ? null : (d.isUtc ? d.toLocal() : d);
}

Map<String, dynamic>? _map(dynamic v) => v is Map ? v.cast<String, dynamic>() : null;

RutaDespacho? _ruta(dynamic v) {
  final j = _map(v);
  final texto = _text(j?['texto']);
  if (j == null || texto == null) return null;
  return RutaDespacho(
    texto: texto,
    direccion: _text(j['direccion']) ?? texto,
    departmentId: _text(j['department_id']),
    provinceId: _text(j['province_id']),
    districtId: _text(j['district_id']),
  );
}

/// `anulado: {fecha, por}`; null en los documentos vigentes.
AnulacionDocumento? anulacionFromJson(dynamic v) {
  final j = _map(v);
  return j == null ? null : AnulacionDocumento(fecha: _date(j['fecha']), por: _text(j['por']));
}

FilaDespacho filaDespachoFromJson(Map<String, dynamic> j) {
  final avance = _map(j['avance']);
  return FilaDespacho(
    saleId: _int(j['sale_id']) ?? 0,
    documento: _text(j['documento']) ?? '—',
    fecha: _date(j['fecha']),
    cliente: _text(j['cliente']),
    ejecutivo: _text(j['ejecutivo']),
    modalidad: ModalidadDespacho.fromKey(_text(j['modalidad'])),
    estado: EstadoDespacho.fromKey(_text(j['estado'])),
    destino: _text(j['destino']),
    agenciaNombre: _text(j['agencia_nombre']),
    agenciaDestino: _text(j['agencia_destino']),
    ruta: _ruta(j['ruta']),
    cobrar: _bool(j['cobrar']),
    importe: _doubleOrNull(j['importe']),
    moneda: _text(j['moneda']),
    bultos: _int(j['bultos']),
    incluidoEn: _text(j['incluidoEn']),
    peso: _doubleOrNull(j['peso']),
    chofer: _text(j['chofer']),
    despacho: _text(j['despacho']),
    responsable: _text(j['responsable']),
    avance: avance == null
        ? null
        : AvancePreparacion(verificadas: _int(avance['verificadas']) ?? 0, unidades: _int(avance['unidades']) ?? 0),
    devuelto: _text(j['devuelto']),
    incidencias: _int(j['incidencias']) ?? 0,
    etapa: _text(j['etapa']) == null ? null : EstadoDespacho.fromKey(_text(j['etapa'])),
    anulado: anulacionFromJson(j['anulado']),
    verificacionesCompletas: _bool(j['verificacionesCompletas']),
  );
}

/// `GET /gestion-despachos`: `{conteos, filas, total, soloPropios, puedeAbrir, puedePreparar, puedeRepartir,
/// esChofer, puedeReporte, puedeResolver}`. Los conteos se recalculan en la app con los filtros puestos.
ListaDespachos listaDespachosFromJson(Map<String, dynamic> j) {
  final filas = j['filas'];
  return ListaDespachos(
    filas: filas is List
        ? [for (final f in filas) if (f is Map) filaDespachoFromJson(f.cast<String, dynamic>())]
        : const [],
    soloPropios: _bool(j['soloPropios']),
    puedeAbrir: _bool(j['puedeAbrir']),
    puedePreparar: _bool(j['puedePreparar']),
    puedeRepartir: _bool(j['puedeRepartir']),
    esChofer: _bool(j['esChofer']),
    puedeReporte: _bool(j['puedeReporte']),
    puedeResolver: _bool(j['puedeResolver']),
  );
}

IncidenciaDespacho incidenciaDespachoFromJson(Map<String, dynamic> j) => IncidenciaDespacho(
      id: _int(j['id']) ?? 0,
      codigo: _text(j['codigo']) ?? '',
      saleId: _int(j['sale_id']) ?? 0,
      documento: _text(j['documento']) ?? '',
      motivo: _text(j['motivo']) ?? '',
      motivoTexto: _text(j['motivo_texto']) ?? _text(j['motivo']) ?? '',
      etapa: EstadoDespacho.fromKey(_text(j['etapa'])),
      comentario: _text(j['comentario']),
      estado: EstadoIncidencia.fromKey(_text(j['estado'])),
      solucion: _text(j['solucion']),
      registradoPor: _text(j['registrado_por']) ?? '—',
      resueltoPor: _text(j['resuelto_por']),
      fecha: _date(j['fecha']),
      minutos: _int(j['minutos']) ?? 0,
      despacho: _text(j['despacho']),
      despachoEstado: _text(j['despacho_estado']) == null ? null : EstadoDespacho.fromKey(_text(j['despacho_estado'])),
      responsable: _text(j['responsable']),
      soluciones: [
        if (j['soluciones'] is List)
          for (final s in j['soluciones'] as List)
            if (s is Map && _text(s['value']) != null)
              SolucionIncidencia(
                value: _text(s['value'])!,
                label: _text(s['label']) ?? _text(s['value'])!,
                accion: AccionIncidencia.fromKey(_text(s['accion'])) ?? AccionIncidencia.continuar,
                accionTexto: _text(s['accion_texto']) ?? '',
                accionAyuda: _text(s['accion_ayuda']),
                requiere: RequisitoSolucion.fromKey(_text(s['requiere'])),
              ),
      ],
      solucionTipo: _text(j['solucion_tipo']),
      solucionTexto: _text(j['solucion_texto']),
      accion: AccionIncidencia.fromKey(_text(j['accion'])),
      accionTexto: _text(j['accion_texto']),
      nuevoDocumento: _text(j['nuevo_documento']),
      fechaReprogramada: _date(j['fecha_reprogramada']),
      productos: [
        for (final p in _maps(j['productos']))
          ProductoAfectado(
            codigo: _text(p['codigo']) ?? '—',
            nombre: _text(p['nombre']) ?? '',
            solicitado: _doubleOrNull(p['solicitado']) ?? 0,
            cantidad: _doubleOrNull(p['cantidad']) ?? 0,
            serie: _text(p['serie']),
          ),
      ],
      tieneEvidencia: _bool(j['tiene_evidencia']),
    );

Iterable<Map<String, dynamic>> _maps(dynamic v) =>
    v is List ? v.whereType<Map>().map((m) => m.cast<String, dynamic>()) : const [];

/// `GET /gestion-despachos/{saleId}/incidencias`: `{estado, motivos: [{value, label}], productos: [...],
/// incidencias: [...]}`.
IncidenciasPedido incidenciasPedidoFromJson(Map<String, dynamic> j) {
  final motivos = j['motivos'];
  final incidencias = j['incidencias'];
  return IncidenciasPedido(
    estado: EstadoDespacho.fromKey(_text(j['estado'])),
    motivos: motivos is List
        ? [
            for (final m in motivos)
              if (m is Map && _text(m['value']) != null)
                MotivoIncidencia(value: _text(m['value'])!, label: _text(m['label']) ?? _text(m['value'])!),
          ]
        : const [],
    incidencias: incidencias is List
        ? [for (final i in incidencias) if (i is Map) incidenciaDespachoFromJson(i.cast<String, dynamic>())]
        : const [],
    productos: [
      for (final p in _maps(j['productos']))
        if (_int(p['product_sale_id']) != null)
          ProductoDelPedido(
            productSaleId: _int(p['product_sale_id'])!,
            codigo: _text(p['codigo']) ?? _text(p['nombre']) ?? '—',
            nombre: _text(p['nombre']) ?? '',
            cantidad: _doubleOrNull(p['cantidad']) ?? 0,
          ),
    ],
  );
}
