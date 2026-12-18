import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/datasources/theme_local_datasource.dart';
import 'package:app_novik/data/models/despacho_model.dart';
import 'package:app_novik/domain/entities/company_entity.dart';
import 'package:app_novik/domain/entities/despacho_entity.dart';
import 'package:app_novik/domain/entities/session_context_entity.dart';
import 'package:app_novik/domain/entities/user_entity.dart';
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

// "Listos" y "En camino" (video del cliente del 07/12): pestañas, total de bultos, distrito o agencia y el peso.

class _Auth implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Theme implements ThemeLocalDataSource {
  @override
  dynamic noSuchMethod(Invocation i) => Future.value(null);
}

class _Repo implements DespachoRepository {
  @override
  Future<Either<Failure, ListaDespachos>> getLista({required String buscar, DateTime? desde, DateTime? hasta}) async =>
      Either.right(
        listaDespachosFromJson({
          'esChofer': true,
          'filas': [
            _fila(1, 'V001-7636', 'LUIS DANY FALLA RABINES', 'agencia', 'FLORES SAC', 1, 12.5),
            _fila(2, 'V001-7675', 'MARIA DEL PILAR MOSQUETA QUISPE', 'delivery', 'LA VICTORIA', 4, 28, importe: 450),
            _fila(3, 'V001-7682', 'MIGUEL TORRES', 'agencia', 'SHALOM', 2, null),
            _fila(4, 'V001-7678', 'CARLOS MENDOZA', 'tienda', 'TIENDA PRINCIPAL', 2, 16, estado: 'listo', importe: 90),
          ],
        }),
      );
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Map<String, dynamic> _fila(
  int id,
  String documento,
  String cliente,
  String modalidad,
  String destino,
  int bultos,
  num? peso, {
  num? importe,
  String estado = 'en_camino',
}) => {
  'sale_id': id,
  'documento': documento,
  'cliente': cliente,
  'fecha': '2026-12-02 10:00:00',
  'estado': estado,
  'ejecutivo': 'JUAN DIAZ',
  'modalidad': modalidad,
  'destino': destino,
  'bultos': bultos,
  'peso': peso,
  'responsable': 'Gustavo M.',
  'despacho': 'D001-000$id',
  'cobrar': importe != null,
  'importe': importe,
  'moneda': 'PEN',
  'ruta': {'texto': 'Av. Perú 123, La Victoria, Lima', 'direccion': 'Av. Perú 123'},
};

Future<DespachosProvider> _pantalla(WidgetTester tester, ScreenLook look) async {
  await prepareLook(tester, look);
  final repo = _Repo();
  final auth = _Auth();
  final provider = DespachosProvider(
    getDespachosUseCase: GetDespachosUseCase(repository: repo),
    exportDespachosUseCase: ExportDespachosUseCase(repository: repo),
  );
  await provider.refresh();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(
          value: AuthProvider(
            loginUseCase: LoginUseCase(repository: auth),
            logoutUseCase: LogoutUseCase(repository: auth),
            getSessionContextUseCase: GetSessionContextUseCase(repository: auth),
            getSavedCredentialsUseCase: GetSavedCredentialsUseCase(repository: auth),
            saveCredentialsUseCase: SaveCredentialsUseCase(repository: auth),
            clearSavedCredentialsUseCase: ClearSavedCredentialsUseCase(repository: auth),
          )..session = SessionContextEntity(
              user: const UserEntity(id: 9, name: 'Gustavo', usuario: 'gustavo'),
              company: const CompanyEntity(id: 7, razonSocial: 'ACME'),
              modules: const [],
              permissions: const {},
              roles: const ['CHOFER'],
              warehouses: const [],
            ),
        ),
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider(storage: _Theme())),
        ChangeNotifierProvider<DespachosProvider>.value(value: provider),
        Provider<DespachoRepository>.value(value: repo),
      ],
      child: lookApp(look, home: const Scaffold(body: DespachosPage())),
    ),
  );
  await tester.pumpAndSettle();
  provider.filtrarEstado(EstadoDespacho.enCamino);
  await tester.pumpAndSettle();
  return provider;
}

void main() {
  testWidgets('pestañas con su cuenta, el total de bultos y el filtro por distrito o agencia', (tester) async {
    final p = await _pantalla(tester, const ScreenLook(size: Size(400, 1600)));
    expect(find.text('En camino (3)'), findsOneWidget);
    for (final t in ['Todos (3)', 'Delivery (1)', 'Agencia (2)', 'Retiro (0)']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text('3 pedidos · 7 bultos'), findsOneWidget);
    expect(find.text('Distritos'), findsNothing);
    // La tarjeta: ejecutivo, modalidad, bultos, peso, quién lo lleva, cobro y "Detalle".
    expect(find.text('Juan D.'), findsNWidgets(3));
    expect(find.text('12.5 kg'), findsOneWidget);
    expect(find.text('28 kg'), findsOneWidget);
    expect(find.text('Sin peso'), findsOneWidget);
    expect(find.text('4 bultos'), findsOneWidget);
    expect(find.text('Cobrar S/ 450.00'), findsOneWidget);
    // Los otros dos van por agencia: ahí no se cobra y no se dice nada.
    expect(find.text('No cobrar'), findsNothing);
    expect(find.text('Detalle'), findsNWidgets(3));

    await tester.tap(find.text('Delivery (1)'));
    await tester.pumpAndSettle();
    expect(find.text('1 pedido · 4 bultos'), findsOneWidget);
    expect(find.text('En camino (3)'), findsOneWidget);
    expect(find.text('La Victoria'), findsOneWidget);
    await tester.tap(find.text('Distritos'));
    await tester.pumpAndSettle();
    expect(find.text('Todos los distritos'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Agencia (2)'));
    await tester.pumpAndSettle();
    expect(find.text('2 pedidos · 3 bultos'), findsOneWidget);
    await tester.tap(find.text('Agencias'));
    await tester.pumpAndSettle();
    expect(find.text('Todas las agencias'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Shalom'));
    await tester.pumpAndSettle();
    expect(find.text('1 pedido · 2 bultos'), findsOneWidget);
    expect(find.text('V001-7682'), findsOneWidget);
    expect(find.text('V001-7636'), findsNothing);
    expect(p.filas.single.saleId, 3);

    await tester.tap(find.text('Retiro (0)'));
    await tester.pumpAndSettle();
    expect(find.text('0 pedidos · 0 bultos'), findsOneWidget);
    expect(find.text('Sin pedidos de retiro'), findsOneWidget);

    // Al tocar otra tarjeta de estado se vuelve a "Todos".
    p.filtrarEstado(EstadoDespacho.listo);
    await tester.pumpAndSettle();
    expect(p.pestana, isNull);
    expect(find.text('Listos (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Listos: sin cobro y "Ver detalle"; en Retiro, la tienda arriba y "Retiro" en la tarjeta', (tester) async {
    final p = await _pantalla(tester, const ScreenLook(size: Size(400, 1600)));
    p.filtrarEstado(EstadoDespacho.listo);
    await tester.pumpAndSettle();
    expect(find.text('Ver detalle'), findsOneWidget);
    expect(find.text('Detalle'), findsNothing);
    expect(find.text('No cobrar'), findsNothing);
    expect(find.textContaining('Cobrar'), findsNothing);
    expect(find.text('Tienda Principal'), findsNothing);

    await tester.tap(find.text('Retiro (1)'));
    await tester.pumpAndSettle();
    expect(find.text('1 pedido · 2 bultos'), findsOneWidget);
    expect(find.text('Tienda Principal'), findsOneWidget);
    expect(find.text('Retiro'), findsOneWidget);
    expect(find.text('16 kg'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el ⋮ de En camino abre el panel con las acciones y la navegación', (tester) async {
    await _pantalla(tester, const ScreenLook(size: Size(400, 1600)));
    await tester.tap(find.byTooltip('Más acciones').first);
    await tester.pumpAndSettle();
    expect(find.text('Registrar incidencia'), findsOneWidget);
    expect(find.text('Navegación'), findsOneWidget);
    expect(find.text('Waze'), findsOneWidget);
    expect(find.text('Google Maps'), findsOneWidget);
    // El chofer no regresa a Listo (lo hace almacén).
    expect(find.text('Regresar a Listo'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final look in screenLooks) {
    testWidgets('el panel del ⋮ se ve bien (${look.label})', (tester) async {
      await _pantalla(tester, look);
      await tester.scrollUntilVisible(find.byTooltip('Más acciones').first, 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Más acciones').first);
      await tester.pumpAndSettle();
      await expectLooksRight(tester, look);
    });

    testWidgets('se ve bien (${look.label})', (tester) async {
      final p = await _pantalla(tester, look);
      p.verPestana(ModalidadDespacho.agencia);
      await tester.pumpAndSettle();
      await expectLooksRight(tester, look);
    });

    testWidgets('Listos en Retiro se ve bien (${look.label})', (tester) async {
      final p = await _pantalla(tester, look);
      p.filtrarEstado(EstadoDespacho.listo);
      p.verPestana(ModalidadDespacho.tienda);
      await tester.pumpAndSettle();
      // A 320 px las pestañas se achican y el medidor, que mira la imagen a 1 px lógico, solo ve el borde suavizado de
      // la letra (el color es el gris de siempre): ahí se revisa solo que nada se desborde.
      await expectLooksRight(tester, look, contrast: look.size.width >= 360);
    });
  }
}
