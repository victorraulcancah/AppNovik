import '../../domain/entities/traslado_por_recibir_entity.dart';

double _double(dynamic v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) ?? 0 : 0);

int _int(dynamic v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) ?? 0 : 0);

String? _text(dynamic v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

/// La lista de `GET /stock-transfer/por-recibir`.
List<TrasladoPorRecibir> trasladosPorRecibirFromJson(dynamic body) => [
  for (final t in (body is List ? body : const []))
    if (t is Map) _traslado(t.cast<String, dynamic>()),
];

TrasladoPorRecibir _traslado(Map<String, dynamic> j) {
  final origen = j['origen'] is Map ? (j['origen'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
  final destino = j['destino'] is Map ? (j['destino'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
  final fecha = j['fecha'];
  return TrasladoPorRecibir(
    id: _int(j['id']),
    documento: _text(j['documento']) ?? '',
    origenId: _int(origen['id']),
    origen: _text(origen['name']) ?? '',
    destinoId: _int(destino['id']),
    destino: _text(destino['name']) ?? '',
    fecha: fecha is String ? DateTime.tryParse(fecha)?.toLocal() : null,
    registradoPor: _text(j['registrado_por']),
    productos: [
      for (final p in (j['productos'] is List ? j['productos'] as List : const []))
        if (p is Map)
          ProductoPorRecibir(
            id: _int(p['id']),
            codigo: _text(p['codigo']) ?? '',
            descripcion: _text(p['descripcion']) ?? '',
            marca: _text(p['marca']),
            categoria: _text(p['categoria']),
            cantidad: _double(p['cantidad']),
            aceptado: p['aceptado'] == true || p['aceptado'] == 1,
          ),
    ],
  );
}
