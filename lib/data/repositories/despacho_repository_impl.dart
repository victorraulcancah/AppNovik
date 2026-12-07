import 'dart:typed_data';

import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/despacho_entity.dart';
import '../../domain/entities/document_entity.dart';
import '../../domain/repositories/despacho_repository.dart';
import '../datasources/auth_local_datasource.dart';
import '../datasources/despacho_remote_datasource.dart';
import 'token_guard.dart';

class DespachoRepositoryImpl with TokenGuard implements DespachoRepository {
  final DespachoRemoteDataSource remoteDataSource;

  @override
  final AuthLocalDataSource authLocalDataSource;

  DespachoRepositoryImpl({required this.remoteDataSource, required this.authLocalDataSource});

  @override
  Future<Either<Failure, ListaDespachos>> getLista({required String buscar, DateTime? desde, DateTime? hasta}) =>
      withToken((token) => remoteDataSource.getLista(token, buscar: buscar, desde: desde, hasta: hasta));

  @override
  Future<Either<Failure, Uint8List>> exportar({required List<Map<String, dynamic>> filas}) =>
      withToken((token) => remoteDataSource.exportar(token, filas: filas));

  @override
  Future<Either<Failure, IncidenciasPedido>> getIncidencias({required int saleId}) =>
      withToken((token) => remoteDataSource.getIncidencias(token, saleId: saleId));

  @override
  Future<Either<Failure, void>> registrarIncidencia({
    required int saleId,
    required String motivo,
    String? comentario,
    List<ProductoReportado> productos = const [],
    String? evidencia,
  }) => withToken(
    (token) => remoteDataSource.registrarIncidencia(
      token,
      saleId: saleId,
      motivo: motivo,
      comentario: comentario,
      productos: productos,
      evidencia: evidencia,
    ),
  );

  @override
  Future<Either<Failure, String>> getEvidencia({required int id}) =>
      withToken((token) => remoteDataSource.getEvidencia(token, id: id));

  @override
  Future<Either<Failure, void>> resolverIncidencia({
    required int id,
    required String solucionTipo,
    required String observacion,
    String? nuevoDocumento,
    bool? verificado,
    DateTime? fecha,
  }) => withToken(
    (token) => remoteDataSource.resolverIncidencia(
      token,
      id: id,
      solucionTipo: solucionTipo,
      observacion: observacion,
      nuevoDocumento: nuevoDocumento,
      verificado: verificado,
      fecha: fecha,
    ),
  );

  @override
  Future<Either<Failure, void>> regresarListo({required int saleId, required String motivo}) =>
      withToken((token) => remoteDataSource.regresarListo(token, saleId: saleId, motivo: motivo));

  @override
  Future<Either<Failure, void>> devolverParaCorreccion({required int saleId, required String comentario}) =>
      withToken((token) => remoteDataSource.devolverParaCorreccion(token, saleId: saleId, comentario: comentario));

  @override
  Future<Either<Failure, Uint8List>> ordenPdf({required int saleId}) =>
      withToken((token) => remoteDataSource.ordenPdf(token, saleId: saleId));

  @override
  Future<Either<Failure, DocumentEntity>> getDocumento({required int saleId}) =>
      withToken((token) => remoteDataSource.getDocumento(token, saleId: saleId));
}
