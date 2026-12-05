// Agencias de transporte de la Gestión de despachos (pestaña "Ajustes"; ver `GestionDespachosController::agencias`,
// `guardarAgencia` y `guardarSucursal` en 7power). Cada agencia tiene sedes de origen (puntos de envío, donde nuestro
// chofer deja la mercadería) y de destino (puntos de recojo, donde la recoge el cliente).

/// Tipo de sede de la agencia, con los textos del registro de la web.
enum TipoSede {
  origen(
    'origen',
    'Origen',
    'Puntos de envío',
    'Nuevo punto de envío',
    '¿Dónde dejamos la mercadería?',
    'Locales de la agencia donde nuestro chofer entrega los bultos.',
    'Ej. Lima principal',
  ),
  destino(
    'destino',
    'Destino',
    'Puntos de recojo',
    'Nuevo punto de recojo',
    '¿Dónde recoge la mercadería el cliente?',
    'Sucursales de la agencia donde el cliente recibe sus productos.',
    'Ej. Sede Chiclayo',
  );

  final String key;

  /// "Origen" / "Destino" (en la lista de agencias).
  final String corto;

  /// "Puntos de envío" / "Puntos de recojo" (pestañas del registro).
  final String titulo;
  final String nuevo;
  final String pregunta;
  final String detalle;
  final String ejemplo;

  const TipoSede(this.key, this.corto, this.titulo, this.nuevo, this.pregunta, this.detalle, this.ejemplo);

  /// Las sedes antiguas no tienen tipo: eran de destino.
  static TipoSede fromKey(String? key) => key == 'origen' ? origen : destino;
}

/// Una sede (sucursal) de la agencia.
class DespachoSucursal {
  final int id;
  final int agenciaId;
  final TipoSede tipo;
  final String nombre;
  final String? direccion;
  final String? telefono;
  final String? horario;
  final String? departmentId;
  final String? provinceId;
  final String? districtId;
  final String? department;
  final String? province;
  final String? district;

  const DespachoSucursal({
    required this.id,
    required this.agenciaId,
    required this.tipo,
    required this.nombre,
    this.direccion,
    this.telefono,
    this.horario,
    this.departmentId,
    this.provinceId,
    this.districtId,
    this.department,
    this.province,
    this.district,
  });

  /// Distrito y provincia, como en el diseño del cliente ("La Victoria, Lima").
  String get ubicacionCorta {
    final partes = [district, province].map((n) => n?.trim() ?? '').where((n) => n.isNotEmpty).toList();
    return partes.isEmpty ? '—' : partes.join(', ');
  }
}

/// Una agencia de transporte. [nombre] es el nombre comercial; RUC, razón social, teléfono y web son del registro de
/// agencia (las antiguas no los tienen).
class DespachoAgencia {
  final int id;
  final String nombre;
  final String? ruc;
  final String? razonSocial;
  final String? telefono;
  final String? web;

  /// Las inactivas no se ofrecen al confirmar un despacho.
  final bool activo;
  final List<DespachoSucursal> sucursales;

  const DespachoAgencia({
    required this.id,
    required this.nombre,
    this.ruc,
    this.razonSocial,
    this.telefono,
    this.web,
    required this.activo,
    this.sucursales = const [],
  });

  List<DespachoSucursal> sedes(TipoSede tipo) => [
    for (final s in sucursales)
      if (s.tipo == tipo) s,
  ];
}

/// Lo que se manda al guardar los datos generales (`POST /gestion-despachos/agencias`). Sin [id], crea la agencia.
class DespachoAgenciaForm {
  final int? id;
  final String ruc;
  final String razonSocial;
  final String nombre;
  final String? telefono;
  final String? web;
  final bool activo;

  const DespachoAgenciaForm({
    this.id,
    required this.ruc,
    required this.razonSocial,
    required this.nombre,
    this.telefono,
    this.web,
    required this.activo,
  });
}

/// Lo que se manda al guardar un punto de envío o de recojo (`POST /gestion-despachos/sucursales`). Sin [id], lo crea.
class DespachoSucursalForm {
  final int? id;
  final int agenciaId;
  final TipoSede tipo;
  final String nombre;
  final String direccion;
  final String departmentId;
  final String provinceId;
  final String districtId;
  final String? telefono;
  final String? horario;

  const DespachoSucursalForm({
    this.id,
    required this.agenciaId,
    required this.tipo,
    required this.nombre,
    required this.direccion,
    required this.departmentId,
    required this.provinceId,
    required this.districtId,
    this.telefono,
    this.horario,
  });
}
