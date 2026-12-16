import '../../domain/entities/tracking_entity.dart';

double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

/// Los 12 meses de `meses`. PHP manda el arreglo 1..12 como objeto (`{"1": .., "12": ..}`), pero se
/// acepta también una lista por si cambia.
List<double> _meses(Object? json) {
  if (json is List) {
    return [for (var i = 0; i < 12; i++) i < json.length ? _num(json[i]) : 0];
  }
  if (json is Map) {
    return [for (var m = 1; m <= 12; m++) _num(json['$m'])];
  }
  return List.filled(12, 0);
}

/// La respuesta de `/ventas/reporte-tracking`. Solo se lee lo que usa el app: los meses de cada fila y
/// del total; los indicadores, metas y tops de la web se ignoran.
TrackingReport trackingFromJson(Map<String, dynamic> json, TrackingDimension dimension) {
  final filas = json['filas'];
  final totales = json['totales'];
  final anios = json['anios_disponibles'];
  final anio = _num(json['anio']).round();
  return TrackingReport(
    anio: anio,
    mes: _num(json['mes']).round().clamp(1, 12),
    dimension: dimension,
    aniosDisponibles: anios is List ? [for (final a in anios) _num(a).round()] : [anio],
    meses: _meses(totales is Map ? totales['meses'] : null),
    filas: [
      if (filas is List)
        for (final f in filas)
          if (f is Map)
            TrackingRow(
              id: '${f['vendedor_id']}',
              name: '${f['vendedor'] ?? '—'}'.trim(),
              documento: f['documento'] == null ? null : '${f['documento']}'.trim(),
              meses: _meses(f['meses']),
            ),
    ],
  );
}
