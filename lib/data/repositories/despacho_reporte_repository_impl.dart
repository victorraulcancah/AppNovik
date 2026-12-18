import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/despacho_entity.dart';
import '../../domain/entities/despacho_inicio_entity.dart';
import '../../domain/entities/despacho_reporte_entity.dart';
import '../../domain/repositories/despacho_reporte_repository.dart';
import '../datasources/auth_local_datasource.dart';
import '../datasources/despacho_reporte_remote_datasource.dart';
import 'token_guard.dart';

class DespachoReporteRepositoryImpl with TokenGuard implements DespachoReporteRepository {
  final DespachoReporteRemoteDataSource remoteDataSource;

  @override
  final AuthLocalDataSource authLocalDataSource;

  DespachoReporteRepositoryImpl({required this.remoteDataSource, required this.authLocalDataSource});

  @override
  Future<Either<Failure, ResumenDespachos>> getResumen({required PeriodoMeses periodo, int? personaId}) =>
      withToken((token) => remoteDataSource.getResumen(token, periodo: periodo, personaId: personaId));

  @override
  Future<Either<Failure, ProductividadDespachos>> getProductividad({
    required PeriodoMeses periodo,
    required TipoProductividad tipo,
    int? personaId,
  }) => withToken(
    (token) => remoteDataSource.getProductividad(token, periodo: periodo, tipo: tipo, personaId: personaId),
  );

  @override
  Future<Either<Failure, IncidenciasReporte>> getIncidencias({
    required PeriodoMeses periodo,
    EstadoIncidencia? estado,
    String? motivo,
    TipoProductividad? tipo,
  }) => withToken(
    (token) => remoteDataSource.getIncidencias(token, periodo: periodo, estado: estado, motivo: motivo, tipo: tipo),
  );

  @override
  Future<Either<Failure, InicioDespacho>> getInicio({
    required DateTime desde,
    required DateTime hasta,
    ParteDespacho? parte,
    int? personaId,
  }) => withToken(
    (token) => remoteDataSource.getInicio(token, desde: desde, hasta: hasta, parte: parte, personaId: personaId),
  );
}
