import 'dart:typed_data';

import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/despacho_almacen_entity.dart';
import '../../domain/entities/document_entity.dart';
import '../../domain/repositories/despacho_almacen_repository.dart';
import '../datasources/auth_local_datasource.dart';
import '../datasources/despacho_almacen_remote_datasource.dart';
import 'token_guard.dart';

class DespachoAlmacenRepositoryImpl with TokenGuard implements DespachoAlmacenRepository {
  final DespachoAlmacenRemoteDataSource remoteDataSource;

  @override
  final AuthLocalDataSource authLocalDataSource;

  DespachoAlmacenRepositoryImpl({required this.remoteDataSource, required this.authLocalDataSource});

  @override
  Future<Either<Failure, DespachoPreparacion>> getPreparacion(int saleId) =>
      withToken((token) => remoteDataSource.getPreparacion(token, saleId));

  @override
  Future<Either<Failure, String?>> comenzarPreparacion(int saleId) =>
      withToken((token) => remoteDataSource.comenzarPreparacion(token, saleId));

  @override
  Future<Either<Failure, String?>> verificarProducto(
    int saleId, {
    required int productSaleId,
    required bool codigoOk,
    required List<String> series,
    required bool confirmar,
  }) => withToken(
    (token) => remoteDataSource.verificarProducto(
      token,
      saleId,
      productSaleId: productSaleId,
      codigoOk: codigoOk,
      series: series,
      confirmar: confirmar,
    ),
  );

  @override
  Future<Either<Failure, String?>> finalizarPreparacion(int saleId) =>
      withToken((token) => remoteDataSource.finalizarPreparacion(token, saleId));

  @override
  Future<Either<Failure, String?>> cancelarPreparacion(int saleId) =>
      withToken((token) => remoteDataSource.cancelarPreparacion(token, saleId));

  @override
  Future<Either<Failure, String?>> retrocederPreparacion(int saleId) =>
      withToken((token) => remoteDataSource.retrocederPreparacion(token, saleId));

  @override
  Future<Either<Failure, String?>> guardarVerificacion(
    int saleId, {
    required int numero,
    required List<int> productos,
    required bool finalizar,
  }) => withToken(
    (token) => remoteDataSource.guardarVerificacion(
      token,
      saleId,
      numero: numero,
      productos: productos,
      finalizar: finalizar,
    ),
  );

  @override
  Future<Either<Failure, DespachoEmbalaje>> getEmbalaje(int saleId) =>
      withToken((token) => remoteDataSource.getEmbalaje(token, saleId));

  @override
  Future<Either<Failure, String?>> guardarEmbalaje(int saleId, {int? bultos, int? incluidoEnId, double? peso, required bool conGuia}) =>
      withToken(
        (token) => remoteDataSource.guardarEmbalaje(
          token,
          saleId,
          bultos: bultos,
          incluidoEnId: incluidoEnId,
          peso: peso,
          conGuia: conGuia,
        ),
      );

  @override
  Future<Either<Failure, String?>> continuarEmbalaje(int saleId) =>
      withToken((token) => remoteDataSource.continuarEmbalaje(token, saleId));

  @override
  Future<Either<Failure, Uint8List>> getEtiquetas(int saleId, DespachoFormatoEtiqueta formato) =>
      withToken((token) => remoteDataSource.getEtiquetas(token, saleId, formato));

  @override
  Future<Either<Failure, String?>> enCamino(int saleId, {int? choferId, String? repartidor, String? seguimiento}) =>
      withToken(
        (token) => remoteDataSource.enCamino(
          token,
          saleId,
          choferId: choferId,
          repartidor: repartidor,
          seguimiento: seguimiento,
        ),
      );

  @override
  Future<Either<Failure, String?>> entregado(int saleId, DespachoEntrega entrega) =>
      withToken((token) => remoteDataSource.entregado(token, saleId, entrega));

  @override
  Future<Either<Failure, DocumentEntity>> getVenta(int saleId) =>
      withToken((token) => remoteDataSource.getVenta(token, saleId));

  @override
  Future<Either<Failure, Uint8List>> getComprobante(int saleId) =>
      withToken((token) => remoteDataSource.getComprobante(token, saleId));

  @override
  Future<Either<Failure, Uint8List>> getConstancia(int saleId) =>
      withToken((token) => remoteDataSource.getConstancia(token, saleId));

  @override
  Future<Either<Failure, String?>> cambiarComprobante(int saleId, String comprobante) =>
      withToken((token) => remoteDataSource.cambiarComprobante(token, saleId, comprobante));

  @override
  Future<Either<Failure, Uint8List>> getGuiaPdf(int guiaId) =>
      withToken((token) => remoteDataSource.getGuiaPdf(token, guiaId));

  @override
  Future<Either<Failure, String?>> consultarDocumento(String numero) =>
      withToken((token) => remoteDataSource.consultarDocumento(token, numero));
}
