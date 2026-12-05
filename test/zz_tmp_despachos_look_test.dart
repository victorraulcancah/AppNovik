import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/datasources/theme_local_datasource.dart';
import 'package:app_novik/data/models/despacho_model.dart';
import 'package:app_novik/domain/entities/despacho_entity.dart';
import 'package:app_novik/domain/repositories/auth_repository.dart';
import 'package:app_novik/domain/repositories/despacho_repository.dart';
import 'package:app_novik/domain/usecases/auth_usecases.dart';
import 'package:app_novik/domain/usecases/despacho_usecases.dart';
import 'package:app_novik/presentation/pages/despachos/despachos_page.dart';
import 'package:app_novik/presentation/providers/auth_provider.dart';
import 'package:app_novik/presentation/providers/despachos_provider.dart';
import 'package:app_novik/presentation/providers/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/screen_look.dart';

class _Auth implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Theme implements ThemeLocalDataSource {
  @override
  dynamic noSuchMethod(Invocation i) => Future.value(null);
}

class _Repo implements DespachoRepository {
  final ListaDespachos lista;
  _Repo(this.lista);
  @override
  Future<Either<Failure, ListaDespachos>> getLista({required String buscar, DateTime? desde, DateTime? hasta}) async =>
      Either.right(lista);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Map<String, dynamic> fila(String doc, String estado, {String? despacho, int inc = 0, Map? avance, String? resp, int? bultos, String mod = 'delivery', String destino = 'LA VICTORIA', bool cobrar = false}) => {
  'sale_id': doc.hashCode, 'documento': doc, 'fecha': '2026-12-05 10:00:00',
  'cliente': 'BATERIAS MIRENE SOCIEDAD ANONIMA CERRADA', 'ejecutivo': 'GEORGE BECERRA', 'modalidad': mod,
  'estado': estado, 'destino': destino, 'despacho': despacho, 'incidencias': inc, 'avance': avance,
  'responsable': resp, 'bultos': bultos, 'cobrar': cobrar, 'importe': cobrar ? 350.5 : null, 'moneda': 'PEN',
};

void main() {
  for (final caso in [
    ('todos', null),
    ('confirmar', EstadoDespacho.porConfirmar),
    ('encamino', EstadoDespacho.enCamino),
  ]) {
    for (final look in [const ScreenLook(size: Size(360, 1000)), const ScreenLook(dark: true, size: Size(320, 1000))]) {
      testWidgets('look ${caso.$1} ${look.label}', (tester) async {
        await prepareLook(tester, look);
        final lista = listaDespachosFromJson({
          'puedeAbrir': true, 'puedePreparar': true, 'puedeResolver': true,
          'filas': [
            fila('V001-7674', 'por_confirmar'),
            fila('V001-7664', 'preparando', despacho: 'D001-0013', inc: 1, avance: {'verificadas': 13, 'unidades': 13}, resp: 'Gustavo M.'),
            fila('V001-7589', 'por_preparar', despacho: 'D001-0005', inc: 2, mod: 'agencia', destino: 'FLORES SAC'),
            fila('V001-7636', 'en_camino', despacho: 'D001-0009', bultos: 1, resp: 'Juan P.', cobrar: true),
            fila('V001-7600', 'incidencia', despacho: 'D001-0002', inc: 1),
          ],
        });
        final p = DespachosProvider(
          getDespachosUseCase: GetDespachosUseCase(repository: _Repo(lista)),
          exportDespachosUseCase: ExportDespachosUseCase(repository: _Repo(lista)),
        );
        await p.refresh();
        if (caso.$2 != null) p.filtrarEstado(caso.$2!);
        final repo = _Auth();
        final auth = AuthProvider(
          loginUseCase: LoginUseCase(repository: repo),
          logoutUseCase: LogoutUseCase(repository: repo),
          getSessionContextUseCase: GetSessionContextUseCase(repository: repo),
          getSavedCredentialsUseCase: GetSavedCredentialsUseCase(repository: repo),
          saveCredentialsUseCase: SaveCredentialsUseCase(repository: repo),
          clearSavedCredentialsUseCase: ClearSavedCredentialsUseCase(repository: repo),
        );
        await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider(storage: _Theme())),
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<DespachosProvider>.value(value: p),
          ],
          child: lookApp(look, home: const Scaffold(body: SafeArea(child: DespachosPage()))),
        ));
        await tester.pumpAndSettle();
        tester.takeException();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('tmp_goldens/${caso.$1}_${look.dark ? 'd' : 'l'}.png'));
      });
    }
  }
}
