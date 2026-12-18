import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../../core/network/api_request.dart';
import '../../domain/entities/despacho_entity.dart';
import '../../domain/entities/despacho_inicio_entity.dart';
import '../../domain/entities/despacho_reporte_entity.dart';
import '../models/despacho_reporte_model.dart';

abstract class DespachoReporteRemoteDataSource {
  Future<ResumenDespachos> getResumen(String token, {required PeriodoMeses periodo, int? personaId});

  Future<ProductividadDespachos> getProductividad(
    String token, {
    required PeriodoMeses periodo,
    required TipoProductividad tipo,
    int? personaId,
  });

  Future<IncidenciasReporte> getIncidencias(
    String token, {
    required PeriodoMeses periodo,
    EstadoIncidencia? estado,
    String? motivo,
    TipoProductividad? tipo,
  });

  Future<InicioDespacho> getInicio(
    String token, {
    required DateTime desde,
    required DateTime hasta,
    ParteDespacho? parte,
    int? personaId,
  });
}

class DespachoReporteRemoteDataSourceImpl implements DespachoReporteRemoteDataSource {
  final http.Client client;

  DespachoReporteRemoteDataSourceImpl({http.Client? client}) : client = client ?? http.Client();

  static const _base = '/gestion-despachos';

  Uri _uri(String path, Map<String, String> query) =>
      Uri.parse('${ApiConstants.baseUrl}$_base$path').replace(queryParameters: query.isEmpty ? null : query);

  /// `desde` y `hasta` en `YYYY-MM` (el reporte va por meses) y, si se eligió, la persona.
  Map<String, String> _periodo(PeriodoMeses periodo, int? personaId) => {
    'desde': periodo.desdeParam,
    'hasta': periodo.hastaParam,
    if (personaId != null) 'persona_id': '$personaId',
  };

  Future<Map<String, dynamic>> _get(Uri uri, String token) async {
    final body = await sendApiRequest(() => client.get(uri, headers: ApiConstants.authHeaders(token)), retry: true);
    return body is Map ? body.cast<String, dynamic>() : const {};
  }

  @override
  Future<ResumenDespachos> getResumen(String token, {required PeriodoMeses periodo, int? personaId}) async =>
      resumenDespachosFromJson(await _get(_uri('/reporte/resumen', _periodo(periodo, personaId)), token));

  @override
  Future<ProductividadDespachos> getProductividad(
    String token, {
    required PeriodoMeses periodo,
    required TipoProductividad tipo,
    int? personaId,
  }) async => productividadDespachosFromJson(
    await _get(_uri('/reporte/productividad', {..._periodo(periodo, personaId), 'tipo': tipo.key}), token),
  );

  @override
  Future<IncidenciasReporte> getIncidencias(
    String token, {
    required PeriodoMeses periodo,
    EstadoIncidencia? estado,
    String? motivo,
    TipoProductividad? tipo,
  }) async => incidenciasReporteFromJson(
    await _get(
      _uri('/reporte/incidencias', {
        // Las incidencias no se filtran por persona (como la web).
        ..._periodo(periodo, null),
        if (estado != null) 'estado': estado.key,
        'motivo': ?motivo,
        'tipo': ?tipo?.key,
      }),
      token,
    ),
  );

  static String _dia(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<InicioDespacho> getInicio(
    String token, {
    required DateTime desde,
    required DateTime hasta,
    ParteDespacho? parte,
    int? personaId,
  }) async => inicioDespachoFromJson(
    await _get(
      _uri('/inicio', {
        'desde': _dia(desde),
        'hasta': _dia(hasta),
        'tipo': ?parte?.key,
        if (personaId != null) 'persona_id': '$personaId',
      }),
      token,
    ),
  );
}
