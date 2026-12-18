import '../../domain/entities/despacho_entity.dart';
import '../../domain/entities/despacho_inicio_entity.dart';
import '../../domain/entities/despacho_reporte_entity.dart';
import 'despacho_model.dart' show incidenciaDespachoFromJson;

// JSON del Reporte de despachos (`ReporteDespachosController::resumen` y `productividad`,
// `IncidenciasDespachoController::reporte`).

int _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return num.tryParse(v.trim())?.round() ?? 0;
  return 0;
}

int? _intOrNull(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.round();
  if (v is String) return num.tryParse(v.trim())?.round();
  return null;
}

double _double(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim()) ?? 0;
  return 0;
}

String? _text(dynamic v) {
  if (v == null) return null;
  final t = '$v'.trim();
  return t.isEmpty ? null : t;
}

/// Las fechas llegan sin zona ("2026-12-04 09:29:46"): se leen como hora local, como en la web.
DateTime? _date(dynamic v) => v is String ? DateTime.tryParse(v.trim()) : null;

Map<String, dynamic> _map(dynamic v) => v is Map ? v.cast<String, dynamic>() : const {};

List<Map<String, dynamic>> _list(dynamic v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) e.cast<String, dynamic>(),
];

List<PersonaReporte> _personas(dynamic v) => [
  for (final p in _list(v))
    if (_intOrNull(p['id']) != null) PersonaReporte(id: _int(p['id']), name: _text(p['name']) ?? '—'),
];

ResumenDespachos resumenDespachosFromJson(Map<String, dynamic> j) {
  final periodo = _map(j['periodo']);
  final t = _map(j['tarjetas']);
  final estados = _map(j['estados']);
  final modalidades = _map(j['modalidades']);
  final evolucion = _map(j['evolucion']);
  return ResumenDespachos(
    periodoDesde: _date(periodo['desde']),
    periodoHasta: _date(periodo['hasta']),
    tarjetas: TarjetasResumen(
      recibidos: _int(t['recibidos']),
      preparados: _int(t['preparados']),
      preparadosPct: _double(t['preparadosPct']),
      entregados: _int(t['entregados']),
      entregadosPct: _double(t['entregadosPct']),
      unidades: _int(t['unidades']),
      bultos: _int(t['bultos']),
      retrasados: _int(t['retrasados']),
    ),
    estados: {
      for (final e in EstadoDespacho.tarjetas)
        if (e != EstadoDespacho.porConfirmar) e: _int(estados[e.key]),
    },
    modalidades: {for (final m in ModalidadDespacho.values) m: _int(modalidades[m.key])},
    agrupado: _text(evolucion['agrupado']) ?? 'semana',
    evolucion: [
      for (final g in _list(evolucion['grupos']))
        GrupoEvolucion(
          etiqueta: _text(g['etiqueta']) ?? '',
          recibidos: _int(g['recibidos']),
          preparados: _int(g['preparados']),
          entregados: _int(g['entregados']),
        ),
    ],
    pedidos: [
      for (final p in _list(j['pedidos']))
        PedidoReporte(
          saleId: _int(p['sale_id']),
          documento: _text(p['documento']) ?? '—',
          venta: _text(p['venta']) ?? '—',
          cliente: _text(p['cliente']),
          modalidad: ModalidadDespacho.fromKey(_text(p['modalidad'])),
          responsable: _text(p['responsable']),
          minutos: _intOrNull(p['minutos']),
          estado: EstadoDespacho.fromKey(_text(p['estado'])),
          retrasado: p['retrasado'] == true,
          fecha: _date(p['fecha']),
        ),
    ],
    personas: _personas(j['personas']),
    diasRetraso: _intOrNull(j['diasRetraso']) ?? 2,
    puedeAbrir: j['puedeAbrir'] == true,
  );
}

CifrasDespacho _cifras(Map<String, dynamic> j) => CifrasDespacho(
  pedidos: _int(j['pedidos']),
  unidades: _int(j['unidades']),
  bultos: _int(j['bultos']),
  porDia: _double(j['porDia']),
  minutos: _int(j['minutos']),
  rutas: _int(j['rutas']),
  exitosas: j['exitosas'] == null ? null : _double(j['exitosas']),
);

/// `ProductividadDespachosController::inicio`.
InicioDespacho inicioDespachoFromJson(Map<String, dynamic> j) {
  final parte = ParteDespacho.desde(j['tipo']) ?? ParteDespacho.almacen;
  final puestos = j['puestos'];
  final partes = [if (puestos is List) for (final p in puestos) ?ParteDespacho.desde(p)];
  return InicioDespacho(
    parte: parte,
    partes: partes.isEmpty ? [parte] : partes,
    totales: _cifras(_map(j['totales'])),
    incidencias: j['incidencias'] is Map
        ? [
            for (final m in _list(_map(j['incidencias'])['motivos']))
              MotivoIncidencias(nombre: _text(m['nombre']) ?? '—', cantidad: _int(m['cantidad'])),
          ]
        : null,
    equipo: j['equipo'] is List
        ? [
            for (final t in _list(j['equipo']))
              TrabajadorEquipo(id: _int(t['id']), nombre: _text(t['nombre']) ?? '—', cifras: _cifras(t)),
          ]
        : null,
    actividad: [
      for (final d in _list(j['actividad']))
        if (_date(d['fecha']) case final fecha?) DiaActividad(fecha: fecha, pedidos: _int(d['pedidos'])),
    ],
  );
}

ProductividadDespachos productividadDespachosFromJson(Map<String, dynamic> j) {
  final periodo = _map(j['periodo']);
  final t = _map(j['totales']);
  return ProductividadDespachos(
    periodoDesde: _date(periodo['desde']),
    periodoHasta: _date(periodo['hasta']),
    totales: TotalesProductividad(
      pedidos: _int(t['pedidos']),
      bultos: _int(t['bultos']),
      unidades: _int(t['unidades']),
      minutos: _int(t['minutos']),
    ),
    trabajadores: [
      for (final w in _list(j['trabajadores']))
        TrabajadorProductividad(
          id: _int(w['id']),
          nombre: _text(w['nombre']) ?? '—',
          dias: _int(w['dias']),
          pedidos: _int(w['pedidos']),
          bultos: _int(w['bultos']),
          unidades: _int(w['unidades']),
          porDia: _double(w['porDia']),
          minutos: _int(w['minutos']),
        ),
    ],
    historial: [
      for (final h in _list(j['historial']))
        HistorialProductividad(
          saleId: _int(h['sale_id']),
          documento: _text(h['documento']) ?? '—',
          venta: _text(h['venta']) ?? '—',
          cliente: _text(h['cliente']),
          bultos: _int(h['bultos']),
          unidades: _int(h['unidades']),
          minutos: _int(h['minutos']),
          responsableId: _int(h['responsable_id']),
          responsable: _text(h['responsable']) ?? '—',
          fecha: _date(h['fecha']),
        ),
    ],
    personas: _personas(j['personas']),
  );
}

/// Una fila de incidencia (`IncidenciasDespachoController::fila`): la misma de la lista de despachos.
IncidenciaDespacho incidenciaReporteFromJson(Map<String, dynamic> i) => incidenciaDespachoFromJson(i);

IncidenciasReporte incidenciasReporteFromJson(Map<String, dynamic> j) {
  final t = _map(j['totales']);
  return IncidenciasReporte(
    total: _int(t['total']),
    porEstado: {for (final e in EstadoIncidencia.values) e: _int(t[e.key])},
    motivos: [
      for (final m in _list(j['motivos']))
        MotivoConteo(value: _text(m['value']) ?? '', label: _text(m['label']) ?? '—', total: _int(m['total'])),
    ],
    listado: [for (final i in _list(j['listado'])) incidenciaReporteFromJson(i)],
    // Las versiones del servidor sin el dato dejaban resolver a todos los que ven el reporte.
    puedeResolver: j['puedeResolver'] != false,
  );
}
