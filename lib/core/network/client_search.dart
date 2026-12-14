import 'package:http/http.dart' as http;

import '../constants/api_constants.dart';
import 'api_request.dart';

/// Cuántos clientes se traen, como mucho, al buscar por una parte del número.
const _porNumero = 30;

/// Busca clientes por nombre, documento o código.
///
/// `/clientes/search` entiende los nombres, pero el DNI/RUC y el código solo completos: "7083" decía "Sin resultados"
/// (captura del cliente del 14/12). Cuando se escriben solo números se pide además `/clientes/list`, que encuentra una
/// parte del documento, y se juntan: primero lo exacto.
Future<dynamic> searchClientsJson({
  required http.Client client,
  required String token,
  required int companyId,
  required String search,
  bool onlyMine = false,
}) async {
  Future<dynamic> pedir(String ruta, [Map<String, String> extra = const {}]) => sendApiRequest(
        () => client.get(
          Uri.parse('${ApiConstants.baseUrl}$ruta').replace(queryParameters: {
            'company_id': '$companyId',
            'search': search,
            if (onlyMine) 'validar_vendedor': 'true',
            ...extra,
          }),
          headers: ApiConstants.authHeaders(token),
        ),
      );

  if (!RegExp(r'^\d+$').hasMatch(search)) return pedir('/clientes/search');

  final respuestas = await Future.wait([
    pedir('/clientes/search'),
    pedir('/clientes/list', {'limit': '$_porNumero'}),
  ]);

  final vistos = <Object?>{};
  return [
    for (final respuesta in respuestas)
      if (respuesta is List)
        for (final cliente in respuesta.whereType<Map<String, dynamic>>())
          if (vistos.add(cliente['id'])) cliente,
  ];
}
