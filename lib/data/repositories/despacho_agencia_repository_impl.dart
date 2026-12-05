import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/despacho_agencia_entity.dart';
import '../../domain/repositories/despacho_agencia_repository.dart';
import '../datasources/auth_local_datasource.dart';
import '../datasources/despacho_agencia_remote_datasource.dart';
import 'token_guard.dart';

class DespachoAgenciaRepositoryImpl with TokenGuard implements DespachoAgenciaRepository {
  final DespachoAgenciaRemoteDataSource remoteDataSource;

  @override
  final AuthLocalDataSource authLocalDataSource;

  DespachoAgenciaRepositoryImpl({required this.remoteDataSource, required this.authLocalDataSource});

  @override
  Future<Either<Failure, List<DespachoAgencia>>> getAgencias() => withToken(remoteDataSource.getAgencias);

  @override
  Future<Either<Failure, DespachoAgencia>> guardarAgencia(DespachoAgenciaForm form) =>
      withToken((token) => remoteDataSource.guardarAgencia(token, form));

  @override
  Future<Either<Failure, void>> cambiarEstadoAgencia({required int id, required bool activo}) =>
      withToken((token) => remoteDataSource.cambiarEstadoAgencia(token, id: id, activo: activo));

  @override
  Future<Either<Failure, String>> eliminarAgencia(int id) =>
      withToken((token) => remoteDataSource.eliminarAgencia(token, id));

  @override
  Future<Either<Failure, void>> guardarSucursal(DespachoSucursalForm form) =>
      withToken((token) => remoteDataSource.guardarSucursal(token, form));

  @override
  Future<Either<Failure, String>> eliminarSucursal(int id) =>
      withToken((token) => remoteDataSource.eliminarSucursal(token, id));
}
