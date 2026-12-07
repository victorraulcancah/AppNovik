import 'dart:typed_data';

import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/despacho_entity.dart';
import '../entities/document_entity.dart';

/// Gestión de despachos: la lista por estados y las acciones del ⋮ de cada pedido.
abstract class DespachoRepository {
  Future<Either<Failure, ListaDespachos>> getLista({required String buscar, DateTime? desde, DateTime? hasta});

  Future<Either<Failure, Uint8List>> exportar({required List<Map<String, dynamic>> filas});

  Future<Either<Failure, IncidenciasPedido>> getIncidencias({required int saleId});

  Future<Either<Failure, void>> registrarIncidencia({required int saleId, required String motivo, String? comentario});

  /// "Resolver incidencia": la solución del motivo, su observación y lo que pide (nuevo documento, verificación o la
  /// nueva fecha). El pedido sigue en su etapa, regresa a Listo, vuelve al vendedor o se cierra.
  Future<Either<Failure, void>> resolverIncidencia({
    required int id,
    required String solucionTipo,
    required String observacion,
    String? nuevoDocumento,
    bool? verificado,
    DateTime? fecha,
  });

  Future<Either<Failure, void>> regresarListo({required int saleId, required String motivo});

  Future<Either<Failure, void>> devolverParaCorreccion({required int saleId, required String comentario});

  Future<Either<Failure, Uint8List>> ordenPdf({required int saleId});

  /// La venta de un pedido, para abrir su documento. El servidor la niega al chofer, al auxiliar y al jefe de almacén.
  Future<Either<Failure, DocumentEntity>> getDocumento({required int saleId});
}
