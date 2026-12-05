import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/despacho_agencia_entity.dart';

/// Agencias de transporte de la Gestión de despachos (pestaña Ajustes) con sus puntos de envío y de recojo.
abstract class DespachoAgenciaRepository {
  Future<Either<Failure, List<DespachoAgencia>>> getAgencias();

  /// Crea o edita los datos generales; devuelve la agencia guardada (sin sus sedes).
  Future<Either<Failure, DespachoAgencia>> guardarAgencia(DespachoAgenciaForm form);

  Future<Either<Failure, void>> cambiarEstadoAgencia({required int id, required bool activo});

  /// No se puede si ya se usó en un despacho (lo dice el servidor).
  Future<Either<Failure, String>> eliminarAgencia(int id);

  Future<Either<Failure, void>> guardarSucursal(DespachoSucursalForm form);

  Future<Either<Failure, String>> eliminarSucursal(int id);
}
