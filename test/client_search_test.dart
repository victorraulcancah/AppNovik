import 'dart:convert';

import 'package:app_novik/data/datasources/sale_remote_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  Map<String, dynamic> cliente(int id, String dni) => {'id': id, 'name': 'CLIENTE $id', 'dni_ruc': dni};

  SaleRemoteDataSourceImpl datos(List<Uri> pedidos, {List<Object> exactos = const [], List<Object> parciales = const []}) =>
      SaleRemoteDataSourceImpl(
        client: MockClient((request) async {
          pedidos.add(request.url);
          return http.Response(jsonEncode(request.url.path.endsWith('/clientes/search') ? exactos : parciales), 200);
        }),
      );

  test('con una parte del documento también salen clientes, sin repetir y con lo exacto primero', () async {
    final pedidos = <Uri>[];
    final clientes = await datos(
      pedidos,
      exactos: [cliente(5, '11111111')],
      parciales: [cliente(9, '70830096'), cliente(5, '11111111')],
    ).searchClients('t', 1, '7083');

    expect(clientes.map((c) => c.id), [5, 9]);
    final lista = pedidos.firstWhere((u) => u.path.endsWith('/clientes/list'));
    expect(lista.queryParameters, {'company_id': '1', 'search': '7083', 'limit': '30'});
  });

  test('con nombres se busca como siempre, en un solo pedido', () async {
    final pedidos = <Uri>[];
    await datos(pedidos).searchClients('t', 1, 'gustavo m');
    expect(pedidos.single.path, endsWith('/clientes/search'));
  });
}
