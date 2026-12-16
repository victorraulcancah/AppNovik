import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/traslado_por_recibir_entity.dart';
import '../repositories/traslado_por_recibir_repository.dart';

class GetTrasladosPorRecibirUseCase {
  final TrasladoPorRecibirRepository repository;
  GetTrasladosPorRecibirUseCase({required this.repository});

  Future<Either<Failure, List<TrasladoPorRecibir>>> call() => repository.getPorRecibir();
}

/// Recibe un traslado completo. Suma el stock al destino, así que no se repite.
class RecibirTrasladoUseCase {
  final TrasladoPorRecibirRepository repository;
  RecibirTrasladoUseCase({required this.repository});

  Future<Either<Failure, void>> call(TrasladoPorRecibir traslado) => repository.recibir(traslado.id);
}

/// Rechaza un traslado: pide el motivo (queda en el documento) y no deja rechazar uno que ya recibió productos.
class RechazarTrasladoUseCase {
  final TrasladoPorRecibirRepository repository;
  RechazarTrasladoUseCase({required this.repository});

  Future<Either<Failure, void>> call(TrasladoPorRecibir traslado, String comentario) async {
    final motivo = comentario.trim();
    if (motivo.isEmpty) {
      return Either.left(const ValidationFailure('Escribe por qué se rechaza el traslado'));
    }
    if (traslado.conRecibidos) {
      return Either.left(const ValidationFailure('Ya se recibieron productos de este traslado: no se puede rechazar'));
    }
    return repository.rechazar(traslado.id, motivo);
  }
}
