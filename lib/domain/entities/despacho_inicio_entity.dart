// El Inicio de quienes trabajan el despacho (PDF del cliente "dashboard auxiliar, chofer y jefe almacén"; ver
// `ProductividadDespachosController` en 7power): lo que preparó el auxiliar, lo que entregó el chofer y, para el jefe de
// almacén, lo de todo su equipo.

/// Las dos partes del despacho: quien tiene los dos puestos (auxiliar y chofer) ve ambas.
enum ParteDespacho {
  almacen('almacen', 'Almacén'),
  reparto('reparto', 'Reparto');

  final String key;
  final String label;
  const ParteDespacho(this.key, this.label);

  static ParteDespacho? desde(Object? key) {
    for (final p in values) {
      if (p.key == key) return p;
    }
    return null;
  }
}

/// Las cifras de un periodo: de una persona o del equipo.
class CifrasDespacho {
  /// Preparados (almacén) o entregados (reparto).
  final int pedidos;
  final int unidades;
  final int bultos;

  /// Promedio por día trabajado.
  final double porDia;

  /// Tiempo promedio de preparación, en minutos.
  final int minutos;

  /// Salidas completadas (solo reparto).
  final int rutas;

  /// % de entregas sin incidencias (solo reparto); `null` si no hubo entregas.
  final double? exitosas;

  const CifrasDespacho({
    this.pedidos = 0,
    this.unidades = 0,
    this.bultos = 0,
    this.porDia = 0,
    this.minutos = 0,
    this.rutas = 0,
    this.exitosas,
  });
}

/// Un trabajador del equipo.
class TrabajadorEquipo {
  final int id;

  /// "Bruno M.".
  final String nombre;
  final CifrasDespacho cifras;

  const TrabajadorEquipo({required this.id, required this.nombre, required this.cifras});
}

/// Cuántas incidencias hubo de un motivo.
class MotivoIncidencias {
  final String nombre;
  final int cantidad;
  const MotivoIncidencias({required this.nombre, required this.cantidad});
}

/// Los pedidos de un día (para "Actividad diaria").
class DiaActividad {
  final DateTime fecha;
  final int pedidos;
  const DiaActividad({required this.fecha, required this.pedidos});
}

/// Respuesta de `GET /gestion-despachos/inicio`.
class InicioDespacho {
  final ParteDespacho parte;

  /// Las partes que se pueden ver: con una sola no hay selector.
  final List<ParteDespacho> partes;
  final CifrasDespacho totales;

  /// Solo para el jefe de almacén.
  final List<MotivoIncidencias>? incidencias;

  /// El equipo, del que más hizo al que menos. `null` si las cifras son de una persona.
  final List<TrabajadorEquipo>? equipo;

  /// Los últimos 30 días, del más antiguo al más reciente.
  final List<DiaActividad> actividad;

  const InicioDespacho({
    required this.parte,
    required this.partes,
    required this.totales,
    this.incidencias,
    this.equipo,
    this.actividad = const [],
  });

  int get totalIncidencias => (incidencias ?? const []).fold(0, (s, i) => s + i.cantidad);
}
