import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../../core/network/api_request.dart';
import '../../domain/entities/despacho_almacen_entity.dart';
import '../../domain/entities/document_entity.dart';
import '../models/despacho_almacen_model.dart';
import '../models/document_model.dart' show documentFromJson;

/// Almacén y reparto de un pedido (`/gestion-despachos/{saleId}/...` de 7power): preparación, embalaje, etiquetas,
/// salida y entrega. Las acciones devuelven el mensaje del servidor ("Preparación iniciada").
abstract class DespachoAlmacenRemoteDataSource {
  Future<DespachoPreparacion> getPreparacion(String token, int saleId);

  Future<String?> comenzarPreparacion(String token, int saleId);

  Future<String?> verificarProducto(
    String token,
    int saleId, {
    required int productSaleId,
    required bool codigoOk,
    required List<String> series,
    required bool confirmar,
  });

  Future<String?> finalizarPreparacion(String token, int saleId);

  Future<String?> cancelarPreparacion(String token, int saleId);

  /// Del embalaje (paso 2) de vuelta a la verificación (paso 1), sin perder códigos, series ni bultos.
  Future<String?> retrocederPreparacion(String token, int saleId);

  Future<String?> guardarVerificacion(
    String token,
    int saleId, {
    required int numero,
    required List<int> productos,
    required bool finalizar,
  });

  Future<DespachoEmbalaje> getEmbalaje(String token, int saleId);

  Future<String?> guardarEmbalaje(String token, int saleId, {int? bultos, int? incluidoEnId, double? peso, required bool conGuia});

  Future<String?> continuarEmbalaje(String token, int saleId);

  Future<Uint8List> getEtiquetas(String token, int saleId, DespachoFormatoEtiqueta formato);

  Future<String?> enCamino(String token, int saleId, {int? choferId, String? repartidor, String? seguimiento});

  Future<String?> entregado(String token, int saleId, DespachoEntrega entrega);

  /// PDF del comprobante de la agencia de un pedido entregado.
  Future<Uint8List> getComprobante(String token, int saleId);

  /// PDF de la constancia de entrega (delivery y retiro en tienda entregados).
  Future<Uint8List> getConstancia(String token, int saleId);

  /// Cambia el comprobante de la agencia (en los 5 minutos después de entregar). [comprobante]: PDF como data URL.
  Future<String?> cambiarComprobante(String token, int saleId, String comprobante);

  /// La venta completa (`GET /ventas/{id}`), para registrar su guía de remisión con el formulario de Documentos.
  Future<DocumentEntity> getVenta(String token, int saleId);

  /// PDF de la guía de remisión que arma el servidor.
  Future<Uint8List> getGuiaPdf(String token, int guiaId);

  /// Nombre de un DNI (8 dígitos) o la razón social de un RUC (11) en RENIEC / SUNAT; `null` si no se encontró.
  Future<String?> consultarDocumento(String token, String numero);
}

class DespachoAlmacenRemoteDataSourceImpl implements DespachoAlmacenRemoteDataSource {
  final http.Client client;

  DespachoAlmacenRemoteDataSourceImpl({http.Client? client}) : client = client ?? http.Client();

  Uri _uri(int saleId, String path, [Map<String, String>? query]) =>
      Uri.parse('${ApiConstants.baseUrl}/gestion-despachos/$saleId$path').replace(queryParameters: query);

  Future<String?> _post(String token, int saleId, String path, [Map<String, dynamic> body = const {}]) async =>
      despachoMensajeFromJson(
        await sendApiRequest(
          () => client.post(_uri(saleId, path), headers: ApiConstants.authHeaders(token), body: jsonEncode(body)),
        ),
      );

  @override
  Future<DespachoPreparacion> getPreparacion(String token, int saleId) async {
    final body = await sendApiRequest(
      () => client.get(_uri(saleId, '/preparacion'), headers: ApiConstants.authHeaders(token)),
      retry: true,
    );
    return despachoPreparacionFromJson(body is Map ? body.cast<String, dynamic>() : const {}, saleId: saleId);
  }

  @override
  Future<String?> comenzarPreparacion(String token, int saleId) => _post(token, saleId, '/preparacion/comenzar');

  @override
  Future<String?> verificarProducto(
    String token,
    int saleId, {
    required int productSaleId,
    required bool codigoOk,
    required List<String> series,
    required bool confirmar,
  }) => _post(token, saleId, '/preparacion/productos/$productSaleId', {
    'codigo_ok': codigoOk,
    'series': series,
    'confirmar': confirmar,
  });

  @override
  Future<String?> finalizarPreparacion(String token, int saleId) => _post(token, saleId, '/preparacion/finalizar');

  @override
  Future<String?> cancelarPreparacion(String token, int saleId) => _post(token, saleId, '/preparacion/cancelar');

  @override
  Future<String?> retrocederPreparacion(String token, int saleId) => _post(token, saleId, '/preparacion/retroceder');

  @override
  Future<String?> guardarVerificacion(
    String token,
    int saleId, {
    required int numero,
    required List<int> productos,
    required bool finalizar,
  }) => _post(token, saleId, '/verificaciones', {'numero': numero, 'productos': productos, 'finalizar': finalizar});

  @override
  Future<DespachoEmbalaje> getEmbalaje(String token, int saleId) async {
    final body = await sendApiRequest(
      () => client.get(_uri(saleId, '/embalaje'), headers: ApiConstants.authHeaders(token)),
      retry: true,
    );
    return despachoEmbalajeFromJson(body is Map ? body.cast<String, dynamic>() : const {}, saleId: saleId);
  }

  @override
  Future<String?> guardarEmbalaje(String token, int saleId, {int? bultos, int? incluidoEnId, double? peso, required bool conGuia}) =>
      // Peso vacío: el servidor vuelve al calculado con los productos. Con 0 bultos va el despacho en cuyo paquete va.
      _post(token, saleId, '/embalaje', {'bultos': bultos, 'incluido_en_id': incluidoEnId, 'peso': peso, 'con_guia': conGuia});

  @override
  Future<String?> continuarEmbalaje(String token, int saleId) => _post(token, saleId, '/embalaje/continuar');

  @override
  Future<Uint8List> getEtiquetas(String token, int saleId, DespachoFormatoEtiqueta formato) => sendApiBytes(
    () => client.get(_uri(saleId, '/etiquetas', {'formato': formato.key}), headers: ApiConstants.authHeaders(token)),
  );

  @override
  Future<String?> enCamino(String token, int saleId, {int? choferId, String? repartidor, String? seguimiento}) =>
      _post(token, saleId, '/en-camino', {'chofer_id': choferId, 'repartidor': repartidor, 'seguimiento': seguimiento});

  @override
  Future<String?> entregado(String token, int saleId, DespachoEntrega entrega) =>
      _post(token, saleId, '/entregado', despachoEntregaToJson(entrega));

  @override
  Future<Uint8List> getComprobante(String token, int saleId) => sendApiBytes(
    () => client.get(_uri(saleId, '/comprobante'), headers: ApiConstants.authHeaders(token)),
  );

  @override
  Future<String?> cambiarComprobante(String token, int saleId, String comprobante) =>
      _post(token, saleId, '/comprobante', {'comprobante': comprobante});

  @override
  Future<Uint8List> getConstancia(String token, int saleId) => sendApiBytes(
    () => client.get(_uri(saleId, '/constancia'), headers: ApiConstants.authHeaders(token)),
  );

  @override
  Future<DocumentEntity> getVenta(String token, int saleId) async {
    final body = await sendApiRequest(
      () => client.get(Uri.parse('${ApiConstants.baseUrl}/ventas/$saleId'), headers: ApiConstants.authHeaders(token)),
      retry: true,
    );
    // Como en Gestión y Reportes: la venta suelta o dentro de `data`.
    final venta = body is Map && body['data'] is Map ? body['data'] as Map : body;
    return documentFromJson(venta is Map ? venta.cast<String, dynamic>() : const {}, DocumentKind.venta);
  }

  @override
  Future<Uint8List> getGuiaPdf(String token, int guiaId) => sendApiBytes(
    () => client.get(
      Uri.parse('${ApiConstants.baseUrl}/guia-remision/$guiaId/pdf'),
      headers: ApiConstants.authHeaders(token),
    ),
  );

  @override
  Future<String?> consultarDocumento(String token, String numero) async {
    final body = await sendApiRequest(
      () => client.get(
        Uri.parse('${ApiConstants.baseUrl}/consulta/reniec')
            .replace(queryParameters: {'tipo': numero.length == 11 ? 'e' : 'p', 'search': numero}),
        headers: ApiConstants.authHeaders(token),
      ),
    );
    return despachoNombreConsultaFromJson(body);
  }
}
