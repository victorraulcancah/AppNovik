import 'dart:typed_data';

import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/despacho_almacen_entity.dart';
import '../entities/document_entity.dart';

/// Almacén y reparto de un pedido de la Gestión de despachos: preparación (verificar productos), embalaje (bultos,
/// peso, guía y etiquetas), salida (En camino) y entrega. Las acciones devuelven el mensaje del servidor.
abstract class DespachoAlmacenRepository {
  Future<Either<Failure, DespachoPreparacion>> getPreparacion(int saleId);

  /// "Comenzar preparación": el pedido pasa a Preparando y empieza a contar el tiempo.
  Future<Either<Failure, String?>> comenzarPreparacion(int saleId);

  /// Guarda lo verificado de un producto; con [confirmar] queda confirmado (sin poder cambiarlo).
  Future<Either<Failure, String?>> verificarProducto(
    int saleId, {
    required int productSaleId,
    required bool codigoOk,
    required List<String> series,
    required bool confirmar,
  });

  /// Con todos los productos confirmados y sin incidencias abiertas sigue el paso 2 (embalaje).
  Future<Either<Failure, String?>> finalizarPreparacion(int saleId);

  /// El pedido vuelve a Por preparar y se borra lo avanzado (códigos, series, bultos y peso).
  Future<Either<Failure, String?>> cancelarPreparacion(int saleId);

  /// Del embalaje (paso 2) de vuelta a la verificación (paso 1): conserva lo avanzado, deja los productos sin confirmar.
  Future<Either<Failure, String?>> retrocederPreparacion(int saleId);

  /// Guarda la verificación adicional [numero] con las líneas contadas; con [finalizar] queda registrada en el
  /// Seguimiento con quién la hizo.
  Future<Either<Failure, String?>> guardarVerificacion(
    int saleId, {
    required int numero,
    required List<int> productos,
    required bool finalizar,
  });

  Future<Either<Failure, DespachoEmbalaje>> getEmbalaje(int saleId);

  /// Guardado automático del paso 2. Sin [peso] vale el calculado.
  Future<Either<Failure, String?>> guardarEmbalaje(int saleId, {int? bultos, int? incluidoEnId, double? peso, required bool conGuia});

  /// "Continuar": el pedido queda Listo para salir.
  Future<Either<Failure, String?>> continuarEmbalaje(int saleId);

  /// PDF de las etiquetas (una por bulto) que arma el servidor.
  Future<Either<Failure, Uint8List>> getEtiquetas(int saleId, DespachoFormatoEtiqueta formato);

  /// "En camino": con un chofer registrado ([choferId]) o el nombre de quien lo lleva ([repartidor]); en agencia,
  /// el número de seguimiento.
  Future<Either<Failure, String?>> enCamino(int saleId, {int? choferId, String? repartidor, String? seguimiento});

  Future<Either<Failure, String?>> entregado(int saleId, DespachoEntrega entrega);

  /// PDF del comprobante de la agencia de un pedido entregado.
  Future<Either<Failure, Uint8List>> getComprobante(int saleId);

  /// PDF de la constancia de entrega (delivery y retiro en tienda entregados).
  Future<Either<Failure, Uint8List>> getConstancia(int saleId);

  /// Cambia el comprobante de la agencia (en los 5 minutos después de entregar). [comprobante]: PDF como data URL.
  Future<Either<Failure, String?>> cambiarComprobante(int saleId, String comprobante);

  Future<Either<Failure, DocumentEntity>> getVenta(int saleId);

  Future<Either<Failure, Uint8List>> getGuiaPdf(int guiaId);

  Future<Either<Failure, String?>> consultarDocumento(String numero);
}
