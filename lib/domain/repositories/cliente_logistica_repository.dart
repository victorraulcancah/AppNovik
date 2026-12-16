import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/cliente_logistica_entity.dart';
import '../entities/cambio_cliente.dart';
import '../entities/despacho_info_entity.dart';

/// El despacho habitual de un cliente (pestaña "Logística", la misma de la web).
abstract class ClienteLogisticaRepository {
  Future<Either<Failure, LogisticaCliente>> get(int clientId);

  /// [datos] con los nombres del servidor (`modalidad`, `receptor_nombre`, `agencia_id`…): solo lo que se ve con la
  /// modalidad elegida, así lo guardado de las otras modalidades no se borra.
  Future<Either<Failure, void>> guardar(int clientId, Map<String, dynamic> datos);

  /// Los cambios que se le hicieron al cliente, lo último primero (pestaña "Historial", la misma de la web).
  Future<Either<Failure, List<CambioCliente>>> historial(int clientId);

  /// Saca a alguien de la lista de quienes ya recibieron. Devuelve la lista que queda.
  Future<Either<Failure, List<ReceptorCliente>>> quitarReceptor(int clientId, int receptorId);
}
