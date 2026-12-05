import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../../core/network/api_request.dart';
import '../../domain/entities/despacho_agencia_entity.dart';
import '../models/despacho_agencia_model.dart';

abstract class DespachoAgenciaRemoteDataSource {
  Future<List<DespachoAgencia>> getAgencias(String token);

  /// Crea o edita los datos generales; devuelve la agencia guardada (sin sus sedes).
  Future<DespachoAgencia> guardarAgencia(String token, DespachoAgenciaForm form);

  /// Solo activa o desactiva (las agencias antiguas no tienen los datos generales que pide el formulario).
  Future<void> cambiarEstadoAgencia(String token, {required int id, required bool activo});

  Future<String> eliminarAgencia(String token, int id);

  Future<void> guardarSucursal(String token, DespachoSucursalForm form);

  Future<String> eliminarSucursal(String token, int id);
}

class DespachoAgenciaRemoteDataSourceImpl implements DespachoAgenciaRemoteDataSource {
  final http.Client client;

  DespachoAgenciaRemoteDataSourceImpl({http.Client? client}) : client = client ?? http.Client();

  Uri _uri(String path) => Uri.parse('${ApiConstants.baseUrl}/gestion-despachos$path');

  String _message(dynamic body, String fallback) {
    final message = body is Map ? body['message'] : null;
    return message is String ? message : fallback;
  }

  @override
  Future<List<DespachoAgencia>> getAgencias(String token) async => despachoAgenciasFromJson(
    await sendApiRequest(() => client.get(_uri('/agencias'), headers: ApiConstants.authHeaders(token)), retry: true),
  );

  @override
  Future<DespachoAgencia> guardarAgencia(String token, DespachoAgenciaForm form) async {
    final body = await sendApiRequest(
      () => client.post(
        _uri('/agencias'),
        headers: ApiConstants.authHeaders(token),
        body: json.encode(despachoAgenciaFormToJson(form)),
      ),
    );
    return despachoAgenciaFromJson(body is Map ? body.cast<String, dynamic>() : const {});
  }

  @override
  Future<void> cambiarEstadoAgencia(String token, {required int id, required bool activo}) => sendApiRequest(
    // Sin `nombre`: el servidor solo cambia el estado.
    () => client.post(
      _uri('/agencias'),
      headers: ApiConstants.authHeaders(token),
      body: json.encode({'id': id, 'activo': activo}),
    ),
  );

  @override
  Future<String> eliminarAgencia(String token, int id) async => _message(
    await sendApiRequest(() => client.delete(_uri('/agencias/$id'), headers: ApiConstants.authHeaders(token))),
    'Agencia eliminada',
  );

  @override
  Future<void> guardarSucursal(String token, DespachoSucursalForm form) => sendApiRequest(
    () => client.post(
      _uri('/sucursales'),
      headers: ApiConstants.authHeaders(token),
      body: json.encode(despachoSucursalFormToJson(form)),
    ),
  );

  @override
  Future<String> eliminarSucursal(String token, int id) async => _message(
    await sendApiRequest(() => client.delete(_uri('/sucursales/$id'), headers: ApiConstants.authHeaders(token))),
    'Punto eliminado',
  );
}
