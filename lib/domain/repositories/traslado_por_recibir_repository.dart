import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/traslado_por_recibir_entity.dart';

/// Traslados entre almacenes que el usuario tiene que recibir o rechazar.
abstract class TrasladoPorRecibirRepository {
  /// Los pendientes hacia los almacenes del usuario (`GET /stock-transfer/por-recibir`).
  Future<Either<Failure, List<TrasladoPorRecibir>>> getPorRecibir();

  /// Recibe el traslado completo: todo entra al almacén de destino (`POST /stock-transfer/{id}/recibir`).
  Future<Either<Failure, void>> recibir(int id);

  /// Lo rechaza: el stock vuelve al origen y el [comentario] queda en el documento (`POST /stock-transfer/{id}/rechazar`).
  Future<Either<Failure, void>> rechazar(int id, String comentario);
}
