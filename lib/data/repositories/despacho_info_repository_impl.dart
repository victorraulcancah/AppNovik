import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/despacho_info_entity.dart';
import '../../domain/repositories/despacho_info_repository.dart';
import '../datasources/auth_local_datasource.dart';
import '../datasources/despacho_info_remote_datasource.dart';
import 'token_guard.dart';

class DespachoInfoRepositoryImpl with TokenGuard implements DespachoInfoRepository {
  final DespachoInfoRemoteDataSource remoteDataSource;

  @override
  final AuthLocalDataSource authLocalDataSource;

  DespachoInfoRepositoryImpl({required this.remoteDataSource, required this.authLocalDataSource});

  @override
  Future<Either<Failure, InformacionDespacho>> getInformacion(int saleId) =>
      withToken((token) => remoteDataSource.getInformacion(token, saleId));

  @override
  Future<Either<Failure, String>> confirmar(int saleId, ConfirmacionDespacho datos) =>
      withToken((token) => remoteDataSource.confirmar(token, saleId, datos));

  @override
  Future<Either<Failure, List<AgenciaDespacho>>> getAgencias() =>
      withToken((token) => remoteDataSource.getAgencias(token));
}
