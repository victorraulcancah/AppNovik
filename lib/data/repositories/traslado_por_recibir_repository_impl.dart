import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/traslado_por_recibir_entity.dart';
import '../../domain/repositories/traslado_por_recibir_repository.dart';
import '../datasources/auth_local_datasource.dart';
import '../datasources/traslado_por_recibir_remote_datasource.dart';
import 'token_guard.dart';

class TrasladoPorRecibirRepositoryImpl with TokenGuard implements TrasladoPorRecibirRepository {
  final TrasladoPorRecibirRemoteDataSource remoteDataSource;

  @override
  final AuthLocalDataSource authLocalDataSource;

  TrasladoPorRecibirRepositoryImpl({required this.remoteDataSource, required this.authLocalDataSource});

  @override
  Future<Either<Failure, List<TrasladoPorRecibir>>> getPorRecibir() =>
      withToken((token) => remoteDataSource.getPorRecibir(token));

  @override
  Future<Either<Failure, void>> recibir(int id) => withToken((token) => remoteDataSource.recibir(token, id));

  @override
  Future<Either<Failure, void>> rechazar(int id, String comentario) =>
      withToken((token) => remoteDataSource.rechazar(token, id, comentario));
}
