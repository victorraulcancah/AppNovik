import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/despacho_info_entity.dart';

/// Información de despacho de un pedido (Gestión de despachos): verla, confirmarla y recargar las agencias después de
/// gestionarlas.
abstract class DespachoInfoRepository {
  Future<Either<Failure, InformacionDespacho>> getInformacion(int saleId);

  /// Guarda el despacho y el pedido pasa a "Por preparar" (almacén). Devuelve el mensaje del servidor.
  Future<Either<Failure, String>> confirmar(int saleId, ConfirmacionDespacho datos);

  /// Agencias de transporte de la empresa con sus sedes (todas; el formulario ofrece solo las activas).
  Future<Either<Failure, List<AgenciaDespacho>>> getAgencias();
}
