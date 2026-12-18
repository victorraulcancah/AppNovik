import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/despacho_entity.dart';
import '../entities/despacho_inicio_entity.dart';
import '../entities/despacho_reporte_entity.dart';

/// Reporte de despachos (pestaña Reportes de la Gestión de despachos): Resumen, Productividad e Incidencias, por meses.
abstract class DespachoReporteRepository {
  /// Pedidos que entraron al despacho en el periodo y lo que pasó con ellos; con [personaId], solo los que trabajó.
  Future<Either<Failure, ResumenDespachos>> getResumen({required PeriodoMeses periodo, int? personaId});

  /// Productividad de los auxiliares o de los choferes en el periodo.
  Future<Either<Failure, ProductividadDespachos>> getProductividad({
    required PeriodoMeses periodo,
    required TipoProductividad tipo,
    int? personaId,
  });

  /// Incidencias del periodo, todas o solo las de los auxiliares o los choferes ([tipo]); el listado, filtrado por
  /// [estado] y [motivo].
  Future<Either<Failure, IncidenciasReporte>> getIncidencias({
    required PeriodoMeses periodo,
    EstadoIncidencia? estado,
    String? motivo,
    TipoProductividad? tipo,
  });

  /// El Inicio del auxiliar, el chofer o el jefe de almacén entre esos días; con [personaId], el de un trabajador (solo el
  /// jefe). Sin [parte], la primera que le toca.
  Future<Either<Failure, InicioDespacho>> getInicio({
    required DateTime desde,
    required DateTime hasta,
    ParteDespacho? parte,
    int? personaId,
  });
}
