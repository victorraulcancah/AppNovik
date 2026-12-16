import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/cambio_cliente.dart';
import '../../domain/entities/cliente_logistica_entity.dart';
import '../../domain/entities/despacho_info_entity.dart';
import '../../domain/repositories/cliente_logistica_repository.dart';
import '../datasources/auth_local_datasource.dart';
import '../datasources/cliente_logistica_remote_datasource.dart';
import 'token_guard.dart';

class ClienteLogisticaRepositoryImpl with TokenGuard implements ClienteLogisticaRepository {
  final ClienteLogisticaRemoteDataSource remoteDataSource;

  @override
  final AuthLocalDataSource authLocalDataSource;

  ClienteLogisticaRepositoryImpl({required this.remoteDataSource, required this.authLocalDataSource});

  @override
  Future<Either<Failure, LogisticaCliente>> get(int clientId) =>
      withToken((token) => remoteDataSource.get(token, clientId));

  @override
  Future<Either<Failure, void>> guardar(int clientId, Map<String, dynamic> datos) =>
      withToken((token) => remoteDataSource.guardar(token, clientId, datos));

  @override
  Future<Either<Failure, List<CambioCliente>>> historial(int clientId) =>
      withToken((token) => remoteDataSource.historial(token, clientId));

  @override
  Future<Either<Failure, List<ReceptorCliente>>> quitarReceptor(int clientId, int receptorId) =>
      withToken((token) => remoteDataSource.quitarReceptor(token, clientId, receptorId));
}
