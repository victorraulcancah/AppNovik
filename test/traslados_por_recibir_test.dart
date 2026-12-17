import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/traslado_por_recibir_model.dart';
import 'package:app_novik/domain/entities/traslado_por_recibir_entity.dart';
import 'package:app_novik/domain/repositories/traslado_por_recibir_repository.dart';
import 'package:app_novik/domain/usecases/traslado_por_recibir_usecases.dart';
import 'package:app_novik/presentation/pages/traslados_por_recibir_page.dart';
import 'package:app_novik/presentation/providers/traslados_por_recibir_provider.dart';
import 'package:app_novik/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Repo implements TrasladoPorRecibirRepository {
  List<TrasladoPorRecibir> lista;
  final recibidos = <int>[];
  final rechazados = <(int, String)>[];
  Failure? falla;

  _Repo(this.lista);

  @override
  Future<Either<Failure, List<TrasladoPorRecibir>>> getPorRecibir() async => Either.right(List.of(lista));

  @override
  Future<Either<Failure, void>> recibir(int id) async {
    if (falla != null) return Either.left(falla!);
    recibidos.add(id);
    lista = [for (final t in lista) if (t.id != id) t];
    return Either.right(null);
  }

  @override
  Future<Either<Failure, void>> rechazar(int id, String comentario) async {
    if (falla != null) return Either.left(falla!);
    rechazados.add((id, comentario));
    lista = [for (final t in lista) if (t.id != id) t];
    return Either.right(null);
  }
}

TrasladoPorRecibir _traslado(
  int id, {
  String origen = 'PRINCIPAL',
  String destino = 'TIENDA 1',
  int destinoId = 2,
  bool aceptado = false,
}) => TrasladoPorRecibir(
  id: id,
  documento: 'T001-000$id',
  origenId: 1,
  origen: origen,
  destinoId: destinoId,
  destino: destino,
  fecha: DateTime(2026, 12, 15, 10),
  registradoPor: 'GUSTAVO MIRANDA PUN',
  productos: [
    ProductoPorRecibir(
      id: id * 10,
      codigo: 'SUB-$id',
      descripcion: 'SUBWOOFER $id',
      marca: '7POWER',
      categoria: 'SUBWOOFERS',
      cantidad: 5,
      aceptado: aceptado,
    ),
    ProductoPorRecibir(id: id * 10 + 1, codigo: 'TW-$id', descripcion: 'TWEETER $id', cantidad: 3, aceptado: aceptado),
  ],
);

TrasladosPorRecibirProvider _provider(_Repo repo) => TrasladosPorRecibirProvider(
  getTrasladosUseCase: GetTrasladosPorRecibirUseCase(repository: repo),
  recibirTrasladoUseCase: RecibirTrasladoUseCase(repository: repo),
  rechazarTrasladoUseCase: RechazarTrasladoUseCase(repository: repo),
);

/// Una pantalla de inicio con un botón que abre "Traslados por recibir": así se ve a dónde vuelve al terminar.
Future<TrasladosPorRecibirProvider> _abrir(WidgetTester tester, _Repo repo) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  // Las pruebas dibujan con la fuente Ahem (casi el doble de ancha que una real).
  tester.platformDispatcher.textScaleFactorTestValue = 0.55;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  final provider = _provider(repo);
  await tester.pumpWidget(
    ChangeNotifierProvider<TrasladosPorRecibirProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => const TrasladosPorRecibirPage())),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return provider;
}

void main() {
  test('el JSON del servidor se lee con sus productos y lo recibido', () {
    final lista = trasladosPorRecibirFromJson([
      {
        'id': 4,
        'documento': 'T001-0004',
        'origen': {'id': 1, 'name': 'PRINCIPAL'},
        'destino': {'id': 2, 'name': 'TIENDA 1'},
        'fecha': '2026-12-15T15:00:00.000000Z',
        'registrado_por': 'Gustavo Miranda',
        'productos': [
          {'id': 9, 'codigo': 'SUB-1', 'descripcion': 'SUBWOOFER', 'marca': null, 'cantidad': 5, 'aceptado': false},
          {'id': 10, 'codigo': 'TW-1', 'descripcion': 'TWEETER', 'marca': '7POWER', 'cantidad': '2.5', 'aceptado': true},
        ],
      },
    ]);

    final t = lista.single;
    expect(t.documento, 'T001-0004');
    expect(t.destino, 'TIENDA 1');
    expect(t.productos.length, 2);
    expect(t.unidades, 5);
    expect(t.conRecibidos, isTrue);
    expect(t.productos.first.marca, isNull);
  });

  test('rechazar pide el motivo y no deja si ya se recibió algo', () async {
    final repo = _Repo([_traslado(1)]);
    final rechazar = RechazarTrasladoUseCase(repository: repo);

    expect((await rechazar(_traslado(1), '   ')).isLeft, isTrue);
    expect((await rechazar(_traslado(1, aceptado: true), 'Faltan cajas')).isLeft, isTrue);
    expect(repo.rechazados, isEmpty);

    expect((await rechazar(_traslado(1), '  Faltan cajas ')).isLeft, isFalse);
    expect(repo.rechazados.single, (1, 'Faltan cajas'));
  });

  testWidgets('se ven los pendientes, con el primero abierto, y se filtran por almacén de destino', (tester) async {
    await _abrir(
      tester,
      _Repo([
        _traslado(1),
        _traslado(2, destino: 'TIENDA 2', destinoId: 3),
      ]),
    );

    expect(find.text('Pendientes de recepción'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('T001-0001'), findsOneWidget);
    expect(find.text('T001-0002'), findsOneWidget);
    // El primero se ve abierto: sus productos y de quién es; el segundo, cerrado.
    expect(find.text('SUB-1'), findsOneWidget);
    expect(find.text('SUBWOOFERS · 7POWER'), findsOneWidget);
    // Sin categoría, en su lugar va el nombre del producto.
    expect(find.text('TWEETER 1'), findsOneWidget);
    expect(find.text('Gustavo M.'), findsOneWidget);
    expect(find.text('SUB-2'), findsNothing);
    expect(find.text('Productos: 2'), findsNWidgets(2));
    expect(find.text('Total unidades: 8'), findsNWidgets(2));

    await tester.tap(find.text('T001-0002'));
    await tester.pumpAndSettle();
    expect(find.text('SUB-2'), findsOneWidget);
    expect(find.text('SUB-1'), findsNothing);

    await tester.tap(find.text('Todos los almacenes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TIENDA 2').last);
    await tester.pumpAndSettle();
    expect(find.text('T001-0001'), findsNothing);
    expect(find.text('T001-0002'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('recibir pide confirmar, lo recibe completo y vuelve al terminar el último', (tester) async {
    final repo = _Repo([_traslado(1), _traslado(2)]);
    await _abrir(tester, repo);

    await tester.tap(find.widgetWithText(FilledButton, 'Recibir traslado').first);
    await tester.pumpAndSettle();
    expect(find.text('Recibir T001-0001'), findsOneWidget);
    expect(find.text('Se recibe completo en TIENDA 1: 2 productos, 8 unidades.'), findsOneWidget);
    expect(repo.recibidos, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, 'Recibir').last);
    await tester.pumpAndSettle();
    expect(repo.recibidos, [1]);
    expect(find.text('T001-0001'), findsNothing);
    expect(find.text('T001-0002'), findsOneWidget);
    expect(find.text('Traslados por recibir'), findsOneWidget);

    // El último: la lista se vacía y se regresa a la pantalla anterior.
    await tester.tap(find.widgetWithText(FilledButton, 'Recibir traslado').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Recibir').last);
    await tester.pumpAndSettle();
    expect(repo.recibidos, [1, 2]);
    expect(find.text('abrir'), findsOneWidget);
    expect(find.text('Traslados por recibir'), findsNothing);
  });

  testWidgets('rechazar pide el motivo y el stock vuelve al origen', (tester) async {
    final repo = _Repo([_traslado(1), _traslado(2)]);
    await _abrir(tester, repo);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Rechazar').first);
    await tester.pumpAndSettle();
    expect(find.text('Rechazar T001-0001'), findsOneWidget);
    expect(find.textContaining('El stock vuelve a PRINCIPAL'), findsOneWidget);

    // Sin motivo no se rechaza.
    await tester.tap(find.widgetWithText(FilledButton, 'Rechazar'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe por qué se rechaza'), findsOneWidget);
    expect(repo.rechazados, isEmpty);

    await tester.enterText(find.byKey(const ValueKey('comentario-rechazo')), 'Llegó incompleto');
    await tester.tap(find.widgetWithText(FilledButton, 'Rechazar'));
    await tester.pumpAndSettle();

    expect(repo.rechazados.single, (1, 'Llegó incompleto'));
    expect(find.text('T001-0001'), findsNothing);
    expect(find.text('T001-0002'), findsOneWidget);
  });

  testWidgets('con productos ya recibidos no se puede rechazar', (tester) async {
    await _abrir(tester, _Repo([_traslado(1, aceptado: true)]));

    final boton = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Rechazar'));
    expect(boton.onPressed, isNull);
  });

  testWidgets('si el servidor no deja recibir, se dice por qué y el traslado sigue ahí', (tester) async {
    final repo = _Repo([_traslado(1)])..falla = const ValidationFailure('El traslado ya fue recibido');
    await _abrir(tester, repo);

    await tester.tap(find.widgetWithText(FilledButton, 'Recibir traslado').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Recibir').last);
    await tester.pumpAndSettle();

    expect(find.text('El traslado ya fue recibido'), findsOneWidget);
    expect(find.text('T001-0001'), findsOneWidget);
  });
}
