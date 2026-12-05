import '../../domain/entities/despacho_agencia_entity.dart';

// JSON de las agencias de transporte (`GET /gestion-despachos/agencias`: las agencias con `sucursales` y, en cada
// una, `department`, `province` y `district` con su `name`).

int? _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v.trim());
  return null;
}

String? _text(dynamic v) {
  if (v == null) return null;
  final t = '$v'.trim();
  return t.isEmpty ? null : t;
}

String? _name(dynamic v) => v is Map ? _text(v['name']) : null;

/// Los activos llegan como `true` o `1`; sin dato, activa (las antiguas no lo tenían).
bool _bool(dynamic v) => v == null || v == true || v == 1 || v == '1';

DespachoSucursal despachoSucursalFromJson(Map<String, dynamic> j) => DespachoSucursal(
  id: _int(j['id']) ?? 0,
  agenciaId: _int(j['agencia_id']) ?? 0,
  tipo: TipoSede.fromKey(_text(j['tipo'])),
  nombre: _text(j['nombre']) ?? '—',
  direccion: _text(j['direccion']),
  telefono: _text(j['telefono']),
  horario: _text(j['horario']),
  // El ubigeo va como texto ("20", "2001", "200101"), como lo espera el selector.
  departmentId: _text(j['department_id']),
  provinceId: _text(j['province_id']),
  districtId: _text(j['district_id']),
  department: _name(j['department']),
  province: _name(j['province']),
  district: _name(j['district']),
);

DespachoAgencia despachoAgenciaFromJson(Map<String, dynamic> j) {
  final sucursales = j['sucursales'];
  return DespachoAgencia(
    id: _int(j['id']) ?? 0,
    nombre: _text(j['nombre']) ?? '—',
    ruc: _text(j['ruc']),
    razonSocial: _text(j['razon_social']),
    telefono: _text(j['telefono']),
    web: _text(j['web']),
    activo: _bool(j['activo']),
    sucursales: [
      if (sucursales is List)
        for (final s in sucursales)
          if (s is Map) despachoSucursalFromJson(s.cast<String, dynamic>()),
    ],
  );
}

List<DespachoAgencia> despachoAgenciasFromJson(dynamic json) => [
  if (json is List)
    for (final a in json)
      if (a is Map) despachoAgenciaFromJson(a.cast<String, dynamic>()),
];

/// Cuerpo de `POST /gestion-despachos/agencias` con los datos generales.
Map<String, dynamic> despachoAgenciaFormToJson(DespachoAgenciaForm f) => {
  'id': f.id,
  'ruc': f.ruc.trim(),
  'razon_social': f.razonSocial.trim(),
  'nombre': f.nombre.trim(),
  'telefono': _text(f.telefono),
  'web': _text(f.web),
  'activo': f.activo,
};

/// Cuerpo de `POST /gestion-despachos/sucursales`.
Map<String, dynamic> despachoSucursalFormToJson(DespachoSucursalForm f) => {
  'id': f.id,
  'agencia_id': f.agenciaId,
  'tipo': f.tipo.key,
  'nombre': f.nombre.trim(),
  'direccion': f.direccion.trim(),
  'department_id': f.departmentId,
  'province_id': f.provinceId,
  'district_id': f.districtId,
  'telefono': _text(f.telefono),
  'horario': _text(f.horario),
};
