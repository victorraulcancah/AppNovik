import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';
import '../errors/exceptions.dart';
import 'connection_monitor.dart';

/// Hace una petición a la API de 7power y devuelve el JSON de la respuesta.
/// Traduce los errores del backend y de la red a las excepciones de la app.
///
/// [timeout] reemplaza el tiempo de espera de siempre en las peticiones que tardan más (por
/// ejemplo, emitir un documento ante la SUNAT).
///
/// Con [retry], si la conexión se corta antes de que llegue la respuesta ("Connection closed before
/// full header was received", común en el celular), se repite UNA vez. Solo para consultas (GET):
/// nunca para crear algo, porque podría duplicarse.
Future<dynamic> sendApiRequest(
  Future<http.Response> Function() request, {
  Duration? timeout,
  bool retry = false,
}) async {
  final response = await _send(request, timeout: timeout, retry: retry);
  try {
    return json.decode(response.body);
  } on FormatException catch (e) {
    throw ServerException('Respuesta inválida del servidor: ${e.message}');
  }
}

/// Igual que [sendApiRequest], para respuestas que son un archivo (Excel, ZIP, imagen).
Future<Uint8List> sendApiBytes(Future<http.Response> Function() request) async {
  final response = await _send(request);
  return response.bodyBytes;
}

bool _connectionDropped(Object e) =>
    e is http.ClientException && (e.message.contains('Connection closed') || e.message.contains('Connection reset'));

Future<http.Response> _send(
  Future<http.Response> Function() request, {
  Duration? timeout,
  bool retry = false,
}) async {
  try {
    http.Response response;
    try {
      response = await request().timeout(timeout ?? ApiConstants.connectionTimeout);
    } catch (e) {
      if (!retry || !_connectionDropped(e)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 400));
      response = await request().timeout(timeout ?? ApiConstants.connectionTimeout);
    }
    // Hubo respuesta (buena o mala): el servidor es alcanzable.
    ConnectionMonitor.reachedServer();

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    } else if (response.statusCode == 401) {
      throw AuthException(apiErrorMessage(response.body) ?? 'Sesión expirada');
    } else if (response.statusCode == 403) {
      // El motivo del servidor si lo da ("Ese pedido lo lleva otro chofer"); el genérico de Laravel ("This action is
      // unauthorized.") viene en inglés y se cambia por el nuestro.
      final motivo = apiErrorMessage(response.body);
      throw ServerException(
        motivo == null || RegExp(r'unauthori[sz]ed|forbidden', caseSensitive: false).hasMatch(motivo)
            ? 'No tienes permiso para esta acción'
            : motivo,
      );
    } else if (response.statusCode == 422 || response.statusCode == 400) {
      throw ValidationException(apiErrorMessage(response.body) ?? 'Datos inválidos');
    } else if (response.statusCode >= 500) {
      throw const ServerException('Error del servidor');
    } else {
      throw ServerException('Error de la solicitud: ${response.statusCode}');
    }
  } on AppException {
    rethrow;
  } on SocketException {
    ConnectionMonitor.lostConnection();
    throw const NetworkException('Sin conexión a internet');
  } on TimeoutException {
    ConnectionMonitor.lostConnection();
    throw const NetworkException('Tiempo de espera agotado');
  } on http.ClientException catch (e) {
    if (_connectionDropped(e)) {
      ConnectionMonitor.lostConnection();
      throw const NetworkException('Se cortó la conexión con el servidor. Intenta de nuevo.');
    }
    throw ServerException('Error de conexión: $e');
  } catch (e) {
    throw ServerException('Error de conexión: $e');
  }
}

/// Mensaje de error del backend: `{"error": {"codigo": ["..."]}}`,
/// `{"error": "texto"}` o `{"message": "texto"}`.
String? apiErrorMessage(String body) {
  try {
    final data = json.decode(body);
    if (data is! Map) return null;
    final error = data['error'];
    if (error is String) return error;
    if (error is Map && error.isNotEmpty) {
      final field = error.keys.first.toString();
      final first = error.values.first;
      final text = first is List && first.isNotEmpty ? first.first.toString() : '$first';
      return switch (field) {
        'codigo' => 'El código ya existe',
        'sku' => 'El SKU ya existe',
        'cod_barra' => 'El código de barras ya existe',
        // Un documento repetido en la empresa (la web dice "El Cliente ya existe").
        'dni_ruc' when RegExp(r'taken|en uso|ya (ha sido|está)|already', caseSensitive: false).hasMatch(text) =>
          'El Cliente ya existe',
        _ => text,
      };
    }
    final message = data['message'];
    if (message is String) return message;
  } catch (_) {}
  return null;
}
