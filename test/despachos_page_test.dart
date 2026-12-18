import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/despacho_info_model.dart';
import 'package:app_novik/data/datasources/theme_local_datasource.dart';
import 'package:app_novik/data/models/despacho_model.dart';
import 'package:app_novik/domain/entities/client_form_entity.dart';
import 'package:app_novik/presentation/providers/clients_provider.dart';
import 'package:app_novik/domain/entities/company_entity.dart';
import 'package:app_novik/domain/entities/despacho_agencia_entity.dart';
import 'package:app_novik/domain/entities/despacho_entity.dart';
import 'package:app_novik/domain/entities/despacho_info_entity.dart';
import 'package:app_novik/domain/entities/document_entity.dart';
import 'package:app_novik/domain/entities/despacho_reporte_entity.dart';
import 'package:app_novik/domain/repositories/despacho_reporte_repository.dart';
import 'package:app_novik/domain/entities/session_context_entity.dart';
import 'package:app_novik/domain/entities/user_entity.dart';
import 'package:app_novik/domain/repositories/auth_repository.dart';
import 'package:app_novik/domain/repositories/despacho_agencia_repository.dart';
import 'package:app_novik/domain/repositories/despacho_info_repository.dart';
import 'package:app_novik/domain/repositories/despacho_repository.dart';
import 'package:app_novik/domain/usecases/auth_usecases.dart';
import 'package:app_novik/domain/usecases/despacho_usecases.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_info_sheet.dart';
import 'package:app_novik/presentation/pages/despachos/despachos_page.dart';
import 'package:app_novik/presentation/providers/auth_provider.dart';
import 'package:app_novik/presentation/providers/despachos_provider.dart';
import 'package:app_novik/presentation/providers/theme_provider.dart';
import 'package:app_novik/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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

  /// Las ventas cuyo documento se pidió.
  final pedidos = <int>[];

  /// Lo que se buscó cada vez que se pidió la lista.
  final consultas = <String>[];
  @override
  Future<Either<Failure, DocumentEntity>> getDocumento({required int saleId}) async {
    pedidos.add(saleId);
    return Either.left(const ServerFailure('Tu rol no puede abrir el documento de venta'));
  }

  @override
  Future<Either<Failure, ListaDespachos>> getLista({required String buscar, DateTime? desde, DateTime? hasta}) async {
    consultas.add(buscar);
    return Either.right(lista);
  }
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Agencias implements DespachoAgenciaRepository {
  @override
  Future<Either<Failure, List<DespachoAgencia>>> getAgencias() async => Either.right(const []);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Reportes implements DespachoReporteRepository {
  @override
  Future<Either<Failure, ResumenDespachos>> getResumen({required PeriodoMeses periodo, int? personaId}) async =>
      Either.left(const ServerFailure('Sin conexión'));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Sin departamentos: para las pantallas con ubicación basta con que respondan.
class _Clients extends ChangeNotifier implements ClientsProvider {
  @override
  Future<Either<Failure, List<UbigeoItemEntity>>> departments() async => Either.right(const []);
  @override
  Future<Either<Failure, List<UbigeoItemEntity>>> provincesOf(String departmentId) async => Either.right(const []);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Info implements DespachoInfoRepository {
  final InformacionDespacho info;
  _Info(this.info);
  @override
  Future<Either<Failure, InformacionDespacho>> getInformacion(int saleId) async => Either.right(info);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Como [_Info], y guarda lo que se confirma.
class _InfoConfirma extends _Info {
  ConfirmacionDespacho? enviado;
  _InfoConfirma(super.info);
  @override
  Future<Either<Failure, String>> confirmar(int saleId, ConfirmacionDespacho datos) async {
    enviado = datos;
    return Either.right('ok');
  }
}

AuthProvider _auth(String rol) {
  final repo = _Auth();
  return AuthProvider(
    loginUseCase: LoginUseCase(repository: repo),
    logoutUseCase: LogoutUseCase(repository: repo),
    getSessionContextUseCase: GetSessionContextUseCase(repository: repo),
    getSavedCredentialsUseCase: GetSavedCredentialsUseCase(repository: repo),
    saveCredentialsUseCase: SaveCredentialsUseCase(repository: repo),
    clearSavedCredentialsUseCase: ClearSavedCredentialsUseCase(repository: repo),
  )..session = SessionContextEntity(
      user: const UserEntity(id: 9, name: 'Ana', usuario: 'ana'),
      company: const CompanyEntity(id: 7, razonSocial: 'ACME'),
      modules: const [],
      permissions: const {},
      roles: [rol],
      warehouses: const [],
    );
}

ListaDespachos _lista(int pedidos, {bool puedeAbrir = true, List<Map<String, dynamic>>? filas}) => listaDespachosFromJson({
  'puedeAbrir': puedeAbrir,
  'puedePreparar': true,
  'filas': filas ?? [
    for (var i = 0; i < pedidos; i++)
      {'sale_id': i + 1, 'documento': 'V001-${100 + i}', 'cliente': 'CLIENTE $i', 'estado': 'por_preparar', 'ejecutivo': 'ANA RUIZ', 'modalidad': 'delivery', 'destino': 'LIMA'},
  ],
});

Future<_Repo> _pantalla(
  WidgetTester tester, {
  String rol = 'Admin Empresa',
  int pedidos = 6,
  bool puedeAbrir = true,
  List<Map<String, dynamic>>? filas,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo(_lista(pedidos, puedeAbrir: puedeAbrir, filas: filas));
  final provider = DespachosProvider(
    getDespachosUseCase: GetDespachosUseCase(repository: repo),
    exportDespachosUseCase: ExportDespachosUseCase(repository: repo),
  );
  final auth = _auth(rol);
  provider.syncSession(auth.session);
  await provider.refresh();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider(storage: _Theme())),
        ChangeNotifierProvider<DespachosProvider>.value(value: provider),
        Provider<DespachoAgenciaRepository>.value(value: _Agencias()),
        Provider<DespachoReporteRepository>.value(value: _Reportes()),
        Provider<DespachoRepository>.value(value: repo),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const Scaffold(body: DespachosPage())),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('al entrar se vuelve a pedir la lista aunque ya estuviera cargada', (tester) async {
    // La ayuda del test ya la carga una vez antes de abrir la pantalla.
    final repo = await _pantalla(tester);
    expect(repo.consultas, ['', '']);
  });

  testWidgets('al encontrar resultados el teclado se baja, cuando ya se dejó de escribir', (tester) async {
    final repo = await _pantalla(tester);
    final campo = find.byType(TextField);
    await tester.tap(campo);
    await tester.enterText(campo, 'clie');
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.consultas.last, 'clie');
    expect(tester.testTextInput.isVisible, isTrue);

    // Sigue escribiendo: todavía no se cierra.
    await tester.enterText(campo, 'clien');
    await tester.pump(const Duration(milliseconds: 900));
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin resultados el teclado se queda', (tester) async {
    await _pantalla(tester, pedidos: 0);
    final campo = find.byType(TextField);
    await tester.tap(campo);
    await tester.enterText(campo, 'zzz');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('el ⋮ abre el mismo panel en los demás estados, con lo que toca en cada uno', (tester) async {
    await _pantalla(
      tester,
      filas: [
        {'sale_id': 1, 'documento': 'V001-200', 'cliente': 'ANA', 'estado': 'listo', 'modalidad': 'tienda'},
        {'sale_id': 2, 'documento': 'V001-201', 'cliente': 'LUIS', 'estado': 'por_preparar', 'modalidad': 'delivery'},
      ],
    );
    Future<void> abrir(int i) async {
      await tester.tap(find.byTooltip('Más acciones').at(i));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
    }

    await abrir(0);
    expect(find.text('Registrar incidencia'), findsOneWidget);
    expect(find.text('Devolver para corrección'), findsNothing);
    expect(find.text('Navegación'), findsNothing);
    await tester.tap(find.byTooltip('Cerrar panel'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);

    await abrir(1);
    expect(find.text('Devolver para corrección'), findsOneWidget);
    expect(find.text('Registrar incidencia'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un documento anulado se ve con su aviso, sin botón y sin contar', (tester) async {
    Map<String, dynamic> pedido(int id, String estado, {bool anulado = false}) => {
      'sale_id': id,
      'documento': 'V001-$id',
      'cliente': 'CLIENTE $id',
      'estado': estado,
      'modalidad': 'delivery',
      'destino': 'LIMA',
      if (anulado) 'anulado': {'fecha': '2026-12-14T11:12:00', 'por': 'Naomi R.'},
    };
    await _pantalla(tester, filas: [pedido(1, 'por_preparar'), pedido(2, 'por_preparar', anulado: true)]);

    expect(find.text('Anulado'), findsOneWidget);
    expect(find.text('No iniciar preparación'), findsOneWidget);
    expect(find.text('14/12 · 11:12 a. m.'), findsOneWidget);
    // Solo el vigente tiene botón, ⋮ y cuenta.
    expect(find.byTooltip('Más acciones'), findsOneWidget);
    expect(find.text('Todos (1)'), findsOneWidget);

    await tester.ensureVisible(find.text('No iniciar preparación'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No iniciar preparación'));
    await tester.pumpAndSettle();
    expect(find.text('Documento anulado'), findsOneWidget);
    expect(find.text('14/12/26 · 11:12 a. m.'), findsOneWidget);
    expect(find.text('Naomi R.'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.text('Documento anulado'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el anulado también se ve al tocar la tarjeta de su etapa, aunque diga "—"', (tester) async {
    await _pantalla(
      tester,
      filas: [
        {
          'sale_id': 1,
          'documento': 'V001-1',
          'cliente': 'CLIENTE 1',
          'estado': 'preparando',
          'anulado': {'fecha': '2026-12-14T13:32:00', 'por': 'Gustavo M.'},
        },
        {'sale_id': 2, 'documento': 'V001-2', 'cliente': 'CLIENTE 2', 'estado': 'entregado'},
      ],
    );
    expect(find.text('Todos (1)'), findsOneWidget);

    await tester.tap(find.text('Preparando').first);
    await tester.pumpAndSettle();

    expect(find.text('Preparando (0)'), findsOneWidget);
    expect(find.text('Anulado'), findsOneWidget);
    expect(find.text('Detener preparación'), findsOneWidget);
    expect(find.text('V001-2'), findsNothing);
  });

  testWidgets('con el filtro Anulados solo se ven los anulados y las tarjetas dicen en qué etapa quedaron', (
    tester,
  ) async {
    await _pantalla(
      tester,
      filas: [
        {
          'sale_id': 1,
          'documento': 'V001-1',
          'cliente': 'CLIENTE 1',
          'estado': 'preparando',
          'anulado': {'fecha': '2026-12-14T13:32:00', 'por': 'Gustavo M.'},
        },
        {'sale_id': 2, 'documento': 'V001-2', 'cliente': 'CLIENTE 2', 'estado': 'entregado'},
      ],
    );

    await tester.tap(find.byTooltip('Filtros'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anulados'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aplicar Filtros'));
    await tester.pumpAndSettle();

    expect(find.text('Solo anulados'), findsOneWidget);
    expect(find.text('Todos (1)'), findsOneWidget);
    expect(find.text('V001-1'), findsOneWidget);
    expect(find.text('V001-2'), findsNothing);
    // Los "1": el del botón de filtros y el de la tarjeta Preparando; las demás tarjetas, "—".
    expect(find.text('1'), findsNWidgets(2));
    expect(find.text('—'), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('el anulado que estaba en Incidencias avisa según su etapa y tampoco cuenta', (tester) async {
    await _pantalla(
      tester,
      filas: [
        {
          'sale_id': 1,
          'documento': 'V001-1',
          'cliente': 'CLIENTE 1',
          'estado': 'incidencia',
          'etapa': 'en_camino',
          'incidencias': 1,
          'anulado': {'fecha': '2026-12-14T11:12:00', 'por': 'Naomi R.'},
        },
      ],
    );

    expect(find.text('Anulado'), findsOneWidget);
    expect(find.text('No entregar. Retornar a almacén.'), findsOneWidget);
    expect(find.text('Incidencias (0)'), findsOneWidget);
    expect(find.text('Todos (0)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin pestañas arriba: Reportes y Ajustes van en Acciones y el buscador dice solo "Buscar"', (
    tester,
  ) async {
    await _pantalla(tester);
    expect(find.text('Reportes'), findsNothing);
    expect(find.text('Ajustes'), findsNothing);
    expect(find.text('Buscar'), findsOneWidget);

    await tester.tap(find.text('Acciones'));
    await tester.pumpAndSettle();
    expect(find.text('Reportes'), findsOneWidget);
    expect(find.text('Ajustes'), findsOneWidget);

    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    expect(find.text('Agencias de transporte'), findsOneWidget);
    expect(find.text('Nueva agencia'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reportes se abre en su pantalla y se vuelve a la lista', (tester) async {
    await _pantalla(tester);
    await tester.tap(find.text('Acciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reportes'));
    await tester.pumpAndSettle();
    expect(find.text('Reportes de despacho'), findsOneWidget);
    expect(find.text('Productividad'), findsOneWidget);

    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('V001-100'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el chofer no tiene Reportes ni Ajustes en Acciones', (tester) async {
    await _pantalla(tester, rol: 'CHOFER');
    await tester.tap(find.text('Acciones'));
    await tester.pumpAndSettle();
    expect(find.text('Actualizar'), findsOneWidget);
    expect(find.text('Reportes'), findsNothing);
    expect(find.text('Ajustes'), findsNothing);
  });

  testWidgets('las tarjetas de estado suben con la lista y el buscador queda fijo', (tester) async {
    await _pantalla(tester);
    final buscador = tester.getTopLeft(find.text('Buscar'));
    final tarjeta = tester.getTopLeft(find.text('Por confirmar')).dy;

    await tester.drag(find.text('V001-101'), const Offset(0, -150));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('Buscar')), buscador);
    final despues = find.text('Por confirmar');
    expect(despues.evaluate().isEmpty || tester.getTopLeft(despues).dy < tarjeta, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el número del documento abre la venta por Despachos y muestra lo que responda el servidor', (
    tester,
  ) async {
    final repo = await _pantalla(tester);
    await tester.tap(find.text('V001-100'));
    await tester.pumpAndSettle();
    expect(repo.pedidos, [1]);
    expect(find.text('Tu rol no puede abrir el documento de venta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin permiso (chofer y almacén) el documento no es un enlace', (tester) async {
    await _pantalla(tester, rol: 'auxiliar almacen', puedeAbrir: false);
    expect(find.text('V001-100'), findsOneWidget);
    expect(find.byTooltip('Ver documento'), findsNothing);
  });

  testWidgets('el carrito y la modalidad van pegados al borde derecho, alineados con el botón', (tester) async {
    await _pantalla(tester, pedidos: 1);
    final modalidad = tester.getRect(find.text('Delivery')).right;
    final boton = tester.getRect(find.widgetWithText(FilledButton, 'Preparar')).right;
    expect(modalidad, moreOrLessEquals(boton, epsilon: 0.5));
    // Los nombres no van en mayúsculas.
    expect(find.text('Ana R.'), findsOneWidget);
    expect(find.text('Cliente 0'), findsOneWidget);
  });

  testWidgets('por preparar: la agencia y a dónde llega van debajo del vendedor; en Delivery, el distrito', (
    tester,
  ) async {
    await _pantalla(
      tester,
      filas: [
        {
          'sale_id': 1, 'documento': 'V001-7667', 'cliente': 'NELSON BOLIVAR', 'estado': 'por_preparar', 'ejecutivo': 'NAOMI RAMOS',
          'modalidad': 'agencia', 'destino': 'FLORES',
          'agencia_nombre': 'TRANSPORTES FLORES HERMANOS S.R.L.',
          'agencia_destino': 'AREQUIPA · JOSÉ LUIS BUSTAMANTE Y RIVERO',
        },
        {
          'sale_id': 2, 'documento': 'V001-7666', 'cliente': 'JOHNNY ORTIZ', 'estado': 'por_preparar', 'ejecutivo': 'YOSELIN ROJAS',
          'modalidad': 'delivery', 'destino': 'SAN JUAN DE LURIGANCHO',
        },
      ],
    );
    // En agencia, a la derecha solo "Agencia"; el nombre de la agencia y el destino, debajo del vendedor.
    expect(find.text('Agencia'), findsOneWidget);
    expect(find.text('Transportes Flores Hermanos S.R.L.'), findsOneWidget);
    expect(find.text('Arequipa · José Luis Bustamante y Rivero'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Transportes Flores Hermanos S.R.L.')).dy,
        greaterThan(tester.getTopLeft(find.text('Naomi R.')).dy));
    expect(tester.getTopLeft(find.text('Arequipa · José Luis Bustamante y Rivero')).dy,
        greaterThan(tester.getTopLeft(find.text('Transportes Flores Hermanos S.R.L.')).dy));
    // En Delivery, el distrito abajo.
    expect(find.text('Delivery'), findsOneWidget);
    expect(find.text('San Juan de Lurigancho'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('los nombres en mayúsculas se escriben como nombre propio, sin tocar las siglas', () {
    expect(nombrePropio('MARIA DEL PILAR MOSQUETA QUISPE'), 'Maria del Pilar Mosqueta Quispe');
    expect(nombrePropio('BATERIAS MIRENE SAC'), 'Baterias Mirene SAC');
    expect(nombrePropio('MULTISERVICIOS ÑAHUI E.I.R.L.'), 'Multiservicios Ñahui E.I.R.L.');
    expect(nombrePropio('Car Audio McLaren'), 'Car Audio McLaren');
  });

  testWidgets('sin pedidos se ven las tarjetas y el aviso', (tester) async {
    await _pantalla(tester, pedidos: 0);
    expect(find.text('Por confirmar'), findsOneWidget);
    expect(find.text('No hay pedidos por despachar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la Información de despacho viene en "No cobrar" y por agencia no hay cobro', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final info = informacionDespachoFromJson({
      'venta': {'id': 1, 'documento': 'V001-1', 'moneda': 'PEN', 'total': 100},
      'habitual': {
        'preferencia': {'modalidad': 'tienda'},
      },
      'estado': 'por_confirmar',
      'editable': true,
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: _auth('Admin Empresa')),
          Provider<DespachoInfoRepository>.value(value: _Info(info)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDespachoInfo(context, saleId: 1, documento: 'V001-1'),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    // Viene en retiro (lo habitual de este cliente): interruptor apagado, con el lugar y la fecha de retiro.
    expect(find.text('Cobrar al retirar'), findsOneWidget);
    expect(find.text('No cobrar'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(find.text('Importe por cobrar'), findsNothing);
    expect(find.text('Lugar de retiro'), findsOneWidget);
    expect(find.text('Fecha de retiro (opcional)'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Cobro requerido'), findsOneWidget);
    expect(find.text('Importe por cobrar'), findsOneWidget);
    expect(find.text('Medio de cobro'), findsOneWidget);

    await tester.tap(find.text('Envío a agencia'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Importe por cobrar'), findsNothing);
    expect(find.text('Tipo de entrega en destino'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('por agencia va primero el tipo de entrega y la sucursal solo sale en recojo', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final info = informacionDespachoFromJson({
      'venta': {'id': 1, 'documento': 'V001-1', 'moneda': 'PEN', 'total': 100},
      'habitual': {
        'preferencia': {'modalidad': 'agencia', 'agencia_id': 5, 'agencia_sucursal_id': 8},
      },
      'agencias': [
        {
          'id': 5,
          'nombre': 'SHALOM',
          'activo': true,
          'sucursales': [
            {'id': 8, 'nombre': 'SEDE PIURA', 'tipo': 'destino'},
          ],
        },
      ],
      'estado': 'por_confirmar',
      'editable': true,
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: _auth('Admin Empresa')),
          ChangeNotifierProvider<ClientsProvider>(create: (_) => _Clients()),
          Provider<DespachoInfoRepository>.value(value: _Info(info)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDespachoInfo(context, saleId: 1, documento: 'V001-1'),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    double alto(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(alto('Tipo de entrega en destino'), lessThan(alto('Agencia de transporte')));
    expect(alto('Agencia de transporte'), lessThan(alto('Sucursal de destino')));
    expect(find.text('SEDE PIURA'), findsOneWidget);

    await tester.tap(find.text('Entrega a domicilio'));
    await tester.pumpAndSettle();
    expect(find.text('Agencia de transporte'), findsOneWidget);
    expect(find.text('Sucursal de destino'), findsNothing);
    expect(find.text('Dirección de entrega'), findsWidgets);

    // Al volver a recojo, la sucursal elegida sigue ahí.
    await tester.tap(find.text('Recojo en agencia'));
    await tester.pumpAndSettle();
    expect(find.text('SEDE PIURA'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en retiro en tienda se elige el lugar y la fecha, y la de la web no se pierde', (tester) async {
    tester.view.physicalSize = const Size(360, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _InfoConfirma(
      informacionDespachoFromJson({
        'venta': {'id': 1, 'documento': 'V001-1', 'moneda': 'PEN', 'total': 100, 'warehouse_id': 1},
        'cliente': {'nombre': 'ANA RUIZ', 'telefono': '999000000', 'documento': '75415663'},
        'despacho': {
          'modalidad': 'tienda',
          'receptor_documento': '75415663',
          'receptor_nombre': 'ANA RUIZ',
          'receptor_telefono': '999000000',
          'warehouse_id': 1,
          'fecha_entrega': '2026-12-20',
        },
        'almacenes': [
          {'id': 1, 'name': 'PRINCIPAL', 'direccion': 'AV ARGENTINA 980'},
          {'id': 2, 'name': 'MALVINAS', 'direccion': 'CAL. PACASMAYO NRO. 255 INT. 202 URB. LIMA INDUSTRIAL LIMA LIMA LIMA'},
        ],
        'estado': 'por_confirmar',
        'editable': true,
      }),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: _auth('Admin Empresa')),
          ChangeNotifierProvider<ClientsProvider>(create: (_) => _Clients()),
          Provider<DespachoInfoRepository>.value(value: repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDespachoInfo(context, saleId: 1, documento: 'V001-1'),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Datos de retiro'), findsOneWidget);
    expect(find.text('AV ARGENTINA 980'), findsOneWidget);
    expect(find.text('20/12/2026'), findsOneWidget);
    double separacion() =>
        tester.getTopLeft(find.text('Fecha de retiro (opcional)')).dy - tester.getTopLeft(find.text('Lugar de retiro')).dy;
    final antes = separacion();

    await tester.ensureVisible(find.text('PRINCIPAL'));
    await tester.tap(find.text('PRINCIPAL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MALVINAS').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('CAL. PACASMAYO'), findsOneWidget);
    // La dirección ocupa dos líneas y la fecha no se mueve.
    expect(separacion(), antes);

    await tester.tap(find.text('Confirmar despacho'));
    await tester.pumpAndSettle();
    expect(repo.enviado?.warehouseId, 2);
    expect(repo.enviado?.fechaEntrega, DateTime(2026, 12, 20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('la lupa del documento va dentro del campo y el tipo entra completo', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final info = informacionDespachoFromJson({
      'venta': {'id': 1, 'documento': 'V001-1', 'moneda': 'PEN', 'total': 100},
      'cliente': {'nombre': 'ANA RUIZ', 'telefono': '999000000', 'documento': '20601234567'},
      'estado': 'por_confirmar',
      'editable': true,
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: _auth('Admin Empresa')),
          ChangeNotifierProvider<ClientsProvider>(create: (_) => _Clients()),
          Provider<DespachoInfoRepository>.value(value: _Info(info)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDespachoInfo(context, saleId: 1, documento: 'V001-1'),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    final lupa = find.byTooltip('Buscar en RENIEC / SUNAT');
    final campo = tester.getRect(find.byKey(const Key('documento')));
    expect(find.descendant(of: find.byKey(const Key('documento')), matching: lupa), findsOneWidget);
    expect(campo.right, moreOrLessEquals(tester.getRect(find.byKey(const Key('nombre'))).right));
    expect(campo.height, tester.getSize(find.byKey(const Key('nombre'))).height);

    // Con pasaporte no hay qué buscar: la lupa sale y el campo no se mueve.
    await tester.tap(find.byKey(const ValueKey('tipo-documento-ruc')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pasaporte').last);
    await tester.pumpAndSettle();
    expect(lupa, findsNothing);
    expect(tester.getRect(find.byKey(const Key('documento'))), campo);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delivery sin distrito ni dirección no se confirma', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // _Info no sabe confirmar: si algo llegara a mandarse, la prueba falla.
    final info = informacionDespachoFromJson({
      'venta': {'id': 1, 'documento': 'V001-1', 'moneda': 'PEN', 'total': 100},
      'cliente': {'nombre': 'ANA RUIZ', 'telefono': '999000000'},
      'estado': 'por_confirmar',
      'editable': true,
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: _auth('Admin Empresa')),
          ChangeNotifierProvider<ClientsProvider>(create: (_) => _Clients()),
          Provider<DespachoInfoRepository>.value(value: _Info(info)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDespachoInfo(context, saleId: 1, documento: 'V001-1'),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar despacho'));
    await tester.pumpAndSettle();
    expect(find.text('Revisa los campos marcados.'), findsOneWidget);
    // Distrito y dirección marcados.
    expect(find.text('Requerido'), findsAtLeastNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('la Información de despacho no se desborda en un teléfono angosto con letra grande', (tester) async {
    tester.view.physicalSize = const Size(320, 2400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final info = informacionDespachoFromJson({
      'venta': {'id': 1, 'documento': 'V001-1', 'moneda': 'PEN', 'total': 100},
      'mediosCobro': [
        {'id': 1, 'nombre': 'TRANSFERENCIA INTERBANCARIA'},
      ],
      'estado': 'por_confirmar',
      'editable': true,
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: _auth('Admin Empresa')),
          ChangeNotifierProvider<ClientsProvider>(create: (_) => _Clients()),
          Provider<DespachoInfoRepository>.value(value: _Info(info)),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDespachoInfo(context, saleId: 1, documento: 'V001-1'),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    for (final modalidad in ['Retiro en tienda', 'Envío a agencia']) {
      await tester.tap(find.text(modalidad));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: modalidad);
    }
    await tester.tap(find.text('Entrega a domicilio'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
