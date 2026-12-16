import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../../core/network/api_request.dart';
import '../../domain/entities/traslado_por_recibir_entity.dart';
import '../models/traslado_por_recibir_model.dart';

abstract class TrasladoPorRecibirRemoteDataSource {
  Future<List<TrasladoPorRecibir>> getPorRecibir(String token);
  Future<void> recibir(String token, int id);
  Future<void> rechazar(String token, int id, String comentario);
}

class TrasladoPorRecibirRemoteDataSourceImpl implements TrasladoPorRecibirRemoteDataSource {
  final http.Client client;

  TrasladoPorRecibirRemoteDataSourceImpl({http.Client? client}) : client = client ?? http.Client();

  Uri _uri(String path) => Uri.parse('${ApiConstants.baseUrl}/stock-transfer$path');

  @override
  Future<List<TrasladoPorRecibir>> getPorRecibir(String token) async {
    final body = await sendApiRequest(
      () => client.get(_uri('/por-recibir'), headers: ApiConstants.authHeaders(token)),
      retry: true,
    );
    return trasladosPorRecibirFromJson(body);
  }

  @override
  Future<void> recibir(String token, int id) async {
    await sendApiRequest(() => client.post(_uri('/$id/recibir'), headers: ApiConstants.authHeaders(token)));
  }

  @override
  Future<void> rechazar(String token, int id, String comentario) async {
    await sendApiRequest(
      () => client.post(
        _uri('/$id/rechazar'),
        headers: ApiConstants.authHeaders(token),
        body: json.encode({'comentario': comentario}),
      ),
    );
  }
}
