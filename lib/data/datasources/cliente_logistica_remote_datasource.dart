import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../../core/network/api_request.dart';
import '../../domain/entities/cambio_cliente.dart';
import '../../domain/entities/cliente_logistica_entity.dart';
import '../../domain/entities/despacho_info_entity.dart';
import '../models/despacho_info_model.dart';

/// `GET /clientes/{id}/historial`. La fecha llega en la hora del servidor, sin zona (como la muestra la web).
List<CambioCliente> cambiosClienteFromJson(dynamic body) {
  String? texto(dynamic v) {
    final t = v?.toString().trim() ?? '';
    return t.isEmpty ? null : t;
  }

  return [
    for (final h in (body is List ? body : const []))
      if (h is Map)
        CambioCliente(
          fecha: DateTime.tryParse(texto(h['fecha']) ?? ''),
          usuario: texto(h['usuario']),
          campo: texto(h['campo']) ?? '',
          anterior: texto(h['valor_anterior']),
          nuevo: texto(h['valor_nuevo']),
          creacion: h['creacion'] == true,
        ),
  ];
}

abstract class ClienteLogisticaRemoteDataSource {
  Future<LogisticaCliente> get(String token, int clientId);
  Future<void> guardar(String token, int clientId, Map<String, dynamic> datos);
  Future<List<ReceptorCliente>> quitarReceptor(String token, int clientId, int receptorId);
  Future<List<CambioCliente>> historial(String token, int clientId);
}

class ClienteLogisticaRemoteDataSourceImpl implements ClienteLogisticaRemoteDataSource {
  final http.Client client;

  ClienteLogisticaRemoteDataSourceImpl({http.Client? client}) : client = client ?? http.Client();

  Uri _uri(int clientId, [String path = '']) => Uri.parse('${ApiConstants.baseUrl}/clientes/$clientId/despacho$path');

  @override
  Future<LogisticaCliente> get(String token, int clientId) async {
    final body = await sendApiRequest(
      () => client.get(_uri(clientId), headers: ApiConstants.authHeaders(token)),
      retry: true,
    );
    return logisticaClienteFromJson(body);
  }

  @override
  Future<void> guardar(String token, int clientId, Map<String, dynamic> datos) async {
    await sendApiRequest(
      () => client.put(_uri(clientId), headers: ApiConstants.authHeaders(token), body: json.encode(datos)),
    );
  }

  @override
  Future<List<CambioCliente>> historial(String token, int clientId) async {
    final body = await sendApiRequest(
      () => client.get(
        Uri.parse('${ApiConstants.baseUrl}/clientes/$clientId/historial'),
        headers: ApiConstants.authHeaders(token),
      ),
      retry: true,
    );
    return cambiosClienteFromJson(body);
  }

  @override
  Future<List<ReceptorCliente>> quitarReceptor(String token, int clientId, int receptorId) async {
    final body = await sendApiRequest(
      () => client.delete(_uri(clientId, '/receptores/$receptorId'), headers: ApiConstants.authHeaders(token)),
    );
    return receptoresClienteFromJson(body);
  }
}
