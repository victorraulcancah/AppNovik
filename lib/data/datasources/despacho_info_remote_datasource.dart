import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../../core/errors/exceptions.dart';
import '../../core/network/api_request.dart';
import '../../core/network/connection_monitor.dart';
import '../../domain/entities/despacho_info_entity.dart';
import '../models/despacho_info_model.dart';

/// Información de despacho de un pedido (`GestionDespachosController::show` / `confirmar` en 7power).
abstract class DespachoInfoRemoteDataSource {
  Future<InformacionDespacho> getInformacion(String token, int saleId);

  /// Devuelve el mensaje del servidor.
  Future<String> confirmar(String token, int saleId, ConfirmacionDespacho datos);

  Future<List<AgenciaDespacho>> getAgencias(String token);
}

/// Los mensajes de un error de validación de Laravel (`errors{campo: [mensaje]}`), uno por línea; si no hay, el
/// `message` / `error` de siempre. En el formulario conviene verlos todos de una vez (un teléfono vacío y una
/// sucursal sin elegir), no solo "(y 1 error más)".
String? despachoInfoErrorMessage(String body) {
  try {
    final data = json.decode(body);
    if (data is Map) {
      final errors = data['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final mensajes = <String>{
          for (final v in errors.values)
            for (final m in (v is List ? v : [v]))
              if (m is String && m.trim().isNotEmpty) m.trim(),
        };
        if (mensajes.isNotEmpty) return mensajes.join('\n');
      }
    }
  } catch (_) {}
  return apiErrorMessage(body);
}

class DespachoInfoRemoteDataSourceImpl implements DespachoInfoRemoteDataSource {
  final http.Client client;

  DespachoInfoRemoteDataSourceImpl({http.Client? client}) : client = client ?? http.Client();

  static const _base = '/gestion-despachos';

  Uri _uri(String path) => Uri.parse('${ApiConstants.baseUrl}$_base$path');

  /// Como `sendApiRequest`, pero con el motivo que da el servidor en los 403 ("Ese pedido no es tuyo"), los 404 y
  /// los 422 (validación o "El pedido ya está en preparación"): el vendedor necesita leerlos.
  Future<dynamic> _send(Future<http.Response> Function() request, {bool retry = false}) {
    return sendApiRequest(() async {
      final response = await request();
      final status = response.statusCode;
      if (status == 403 || status == 404 || status == 422) {
        // Hubo respuesta: el servidor es alcanzable.
        ConnectionMonitor.reachedServer();
        final message = despachoInfoErrorMessage(response.body);
        if (status == 422) throw ValidationException(message ?? 'Datos inválidos');
        throw ServerException(
          message ?? (status == 403 ? 'No tienes permiso para esta acción' : 'No se encontró el pedido'),
        );
      }
      return response;
    }, retry: retry);
  }

  @override
  Future<InformacionDespacho> getInformacion(String token, int saleId) async {
    final body = await _send(() => client.get(_uri('/$saleId'), headers: ApiConstants.authHeaders(token)), retry: true);
    if (body is! Map) throw const ServerException('Respuesta inválida del servidor');
    return informacionDespachoFromJson(body.cast<String, dynamic>());
  }

  @override
  Future<String> confirmar(String token, int saleId, ConfirmacionDespacho datos) async => confirmacionMensajeFromJson(
    await _send(
      () => client.post(
        _uri('/$saleId/confirmar'),
        headers: ApiConstants.authHeaders(token),
        body: json.encode(confirmacionDespachoToJson(datos)),
      ),
    ),
  );

  @override
  Future<List<AgenciaDespacho>> getAgencias(String token) async => agenciasDespachoFromJson(
    await _send(() => client.get(_uri('/agencias'), headers: ApiConstants.authHeaders(token)), retry: true),
  );
}
