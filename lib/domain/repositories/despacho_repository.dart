import 'dart:typed_data';
import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/despacho_entity.dart';

/// Gestión de despachos: la lista por estados y las acciones del ⋮ de cada pedido.
abstract class DespachoRepository {
  Future<Either<Failure, ListaDespachos>> getLista({required String buscar, DateTime? desde, DateTime? hasta});

  Future<Either<Failure, Uint8List>> exportar({required List<Map<String, dynamic>> filas});

  Future<Either<Failure, IncidenciasPedido>> getIncidencias({required int saleId});

  Future<Either<Failure, void>> registrarIncidencia({required int saleId, required String motivo, String? comentario});

  Future<Either<Failure, void>> actualizarIncidencia({required int id, required String estado, String? solucion});

  Future<Either<Failure, void>> regresarListo({required int saleId, required String motivo});

  Future<Either<Failure, void>> devolverParaCorreccion({required int saleId, required String comentario});

  Future<Either<Failure, Uint8List>> ordenPdf({required int saleId});
}
