import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../../core/network/api_request.dart';
import '../../domain/entities/cliente_logistica_entity.dart';
import '../../domain/entities/despacho_info_entity.dart';
import '../models/despacho_info_model.dart';

abstract class ClienteLogisticaRemoteDataSource {
  Future<LogisticaCliente> get(String token, int clientId);
  Future<void> guardar(String token, int clientId, Map<String, dynamic> datos);
  Future<List<ReceptorCliente>> quitarReceptor(String token, int clientId, int receptorId);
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
  Future<List<ReceptorCliente>> quitarReceptor(String token, int clientId, int receptorId) async {
    final body = await sendApiRequest(
      () => client.delete(_uri(clientId, '/receptores/$receptorId'), headers: ApiConstants.authHeaders(token)),
    );
    return receptoresClienteFromJson(body);
  }
}
