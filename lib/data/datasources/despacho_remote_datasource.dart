import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../../core/constants/api_constants.dart';
import '../../core/network/api_request.dart';
import '../../domain/entities/despacho_entity.dart';
import '../../domain/entities/document_entity.dart';
import '../models/despacho_model.dart';
import '../models/document_model.dart';

/// La lista de la Gestión de despachos y las acciones del ⋮ de cada pedido (incidencias, regresar a Listo, devolver
/// para corrección) y la orden de despacho. Ver `GestionDespachosController` e `IncidenciasDespachoController`.
abstract class DespachoRemoteDataSource {
  Future<ListaDespachos> getLista(String token, {required String buscar, DateTime? desde, DateTime? hasta});

  /// Excel con lo que se ve en la lista (las filas ya armadas, como la web).
  Future<Uint8List> exportar(String token, {required List<Map<String, dynamic>> filas});

  Future<IncidenciasPedido> getIncidencias(String token, {required int saleId});

  Future<void> registrarIncidencia(
    String token, {
    required int saleId,
    required String motivo,
    String? comentario,
    List<ProductoReportado> productos,
    String? evidencia,
  });

  /// La foto de evidencia de una incidencia, como data URL.
  Future<String> getEvidencia(String token, {required int id});

  Future<void> resolverIncidencia(
    String token, {
    required int id,
    required String solucionTipo,
    required String observacion,
    String? nuevoDocumento,
    bool? verificado,
    DateTime? fecha,
  });

  Future<void> regresarListo(String token, {required int saleId, required String motivo});

  Future<void> devolverParaCorreccion(String token, {required int saleId, required String comentario});

  /// PDF de la orden de despacho (D001-0001).
  Future<Uint8List> ordenPdf(String token, {required int saleId});

  /// La venta del pedido (los datos de `GET /ventas/{id}`, validando el rol).
  Future<DocumentEntity> getDocumento(String token, {required int saleId});
}

class DespachoRemoteDataSourceImpl implements DespachoRemoteDataSource {
  final http.Client client;

  DespachoRemoteDataSourceImpl({http.Client? client}) : client = client ?? http.Client();

  static const _base = '/gestion-despachos';

  Uri _uri(String path, [Map<String, String> params = const {}]) {
    final uri = Uri.parse('${ApiConstants.baseUrl}$path');
    return params.isEmpty ? uri : uri.replace(queryParameters: params);
  }

  static String _dia(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _post(String token, String path, Map<String, dynamic> body) => sendApiRequest(
        () => client.post(_uri(path), headers: ApiConstants.authHeaders(token), body: json.encode(body)),
      );

  @override
  Future<ListaDespachos> getLista(String token, {required String buscar, DateTime? desde, DateTime? hasta}) async {
    final body = await sendApiRequest(
      () => client.get(
        // Todos los estados: el estado se filtra en la app, así las tarjetas cuentan con los filtros puestos. Las
        // fechas las aplica el servidor (sin fechas: lo que está en curso y los entregados de hoy).
        _uri(_base, {
          'buscar': buscar,
          // También los anulados hoy, para avisar que no se despachen.
          'con_anulados': '1',
          if (desde != null && hasta != null) ...{'desde': _dia(desde), 'hasta': _dia(hasta)},
        }),
        headers: ApiConstants.authHeaders(token),
      ),
      retry: true,
    );
    return listaDespachosFromJson((body as Map).cast<String, dynamic>());
  }

  @override
  Future<Uint8List> exportar(String token, {required List<Map<String, dynamic>> filas}) => sendApiBytes(
        () => client.post(
          _uri('$_base/export'),
          headers: ApiConstants.authHeaders(token),
          body: json.encode({'filas': filas}),
        ),
      );

  @override
  Future<IncidenciasPedido> getIncidencias(String token, {required int saleId}) async {
    final body = await sendApiRequest(
      () => client.get(_uri('$_base/$saleId/incidencias'), headers: ApiConstants.authHeaders(token)),
      retry: true,
    );
    return incidenciasPedidoFromJson((body as Map).cast<String, dynamic>());
  }

  @override
  Future<void> registrarIncidencia(
    String token, {
    required int saleId,
    required String motivo,
    String? comentario,
    List<ProductoReportado> productos = const [],
    String? evidencia,
  }) => _post(token, '$_base/$saleId/incidencias', {
    'motivo': motivo,
    if (comentario != null && comentario.trim().isNotEmpty) 'comentario': comentario.trim(),
    if (productos.isNotEmpty)
      'productos': [
        for (final p in productos)
          {'product_sale_id': p.productSaleId, 'cantidad': p.cantidad, 'serie': ?p.serie},
      ],
    'evidencia': ?evidencia,
  });

  @override
  Future<String> getEvidencia(String token, {required int id}) async {
    final body = await sendApiRequest(
      () => client.get(_uri('$_base/incidencias/$id/evidencia'), headers: ApiConstants.authHeaders(token)),
      retry: true,
    );
    return '${(body as Map)['imagen']}';
  }

  @override
  Future<void> resolverIncidencia(
    String token, {
    required int id,
    required String solucionTipo,
    required String observacion,
    String? nuevoDocumento,
    bool? verificado,
    DateTime? fecha,
  }) =>
      _post(token, '$_base/incidencias/$id/resolver', {
        'solucion_tipo': solucionTipo,
        'observacion': observacion.trim(),
        if (nuevoDocumento != null && nuevoDocumento.trim().isNotEmpty) 'nuevo_documento': nuevoDocumento.trim(),
        'verificado': ?verificado,
        if (fecha != null)
          'fecha': '${fecha.year}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}',
      });

  @override
  Future<void> regresarListo(String token, {required int saleId, required String motivo}) =>
      _post(token, '$_base/$saleId/regresar-listo', {'motivo': motivo.trim()});

  @override
  Future<void> devolverParaCorreccion(String token, {required int saleId, required String comentario}) =>
      _post(token, '$_base/$saleId/devolver', {'comentario': comentario.trim()});

  @override
  Future<Uint8List> ordenPdf(String token, {required int saleId}) => sendApiBytes(
        () => client.get(_uri('$_base/$saleId/orden-pdf'), headers: ApiConstants.authHeaders(token)),
      );

  @override
  Future<DocumentEntity> getDocumento(String token, {required int saleId}) async {
    final body = await sendApiRequest(
      () => client.get(_uri('$_base/$saleId/documento'), headers: ApiConstants.authHeaders(token)),
      retry: true,
    );
    final json = (body as Map).cast<String, dynamic>();
    // Como `GET /ventas/{id}`: la venta suelta o dentro de `data`.
    final data = json['data'];
    return documentFromJson(data is Map ? data.cast<String, dynamic>() : json, DocumentKind.venta);
  }
}
