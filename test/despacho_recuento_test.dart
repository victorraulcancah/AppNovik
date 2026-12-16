import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/despacho_almacen_model.dart';
import 'package:app_novik/domain/entities/despacho_almacen_entity.dart';
import 'package:app_novik/domain/repositories/despacho_almacen_repository.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_preparacion_page.dart';
import 'package:app_novik/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Repo implements DespachoAlmacenRepository {
  /// Como las manda el servidor; `null`, un servidor que todavía no las tiene.
  List<Map<String, dynamic>>? verificaciones;
  final guardadas = <({int numero, List<int> productos, bool finalizar})>[];
  _Repo({this.verificaciones = const []});

  @override
  Future<Either<Failure, DespachoPreparacion>> getPreparacion(int saleId) async => Either.right(
    despachoPreparacionFromJson({
      'venta': {'id': saleId, 'documento': 'V001-7793'},
      'cliente': 'YONNY CESAR HUACRE',
      'estado': 'listo',
      'paso': 2,
      'puedePreparar': true,
      'verificaciones': ?verificaciones,
      'productos': [
        {'product_sale_id': 11, 'codigo': 'X2D+', 'nombre': 'FUSIBLE', 'cantidad': 2, 'verificado': true},
        {'product_sale_id': 12, 'codigo': 'TRS-12X.2', 'nombre': 'SUBWOOFER', 'cantidad': 4, 'verificado': true},
      ],
    }, saleId: saleId),
  );

  @override
  Future<Either<Failure, DespachoEmbalaje>> getEmbalaje(int saleId) async => Either.right(
    despachoEmbalajeFromJson({'documento': 'V001-7793', 'estado': 'listo', 'paso': 2}, saleId: saleId),
  );

  @override
  Future<Either<Failure, String?>> guardarVerificacion(
    int saleId, {
    required int numero,
    required List<int> productos,
    required bool finalizar,
  }) async {
    guardadas.add((numero: numero, productos: productos, finalizar: finalizar));
    verificaciones = [
      ...?verificaciones?.where((v) => v['numero'] != numero),
      {'numero': numero, 'productos': productos, 'por': 'Ricardo S.', 'finalizada': finalizar},
    ];
    return Either.right(null);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _abrir(WidgetTester tester, _Repo repo, {bool verificar = true}) async {
  tester.view.physicalSize = const Size(390, 1000);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 0.6;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(
    Provider<DespachoAlmacenRepository>.value(
      value: repo,
      child: MaterialApp(
        theme: AppTheme.light,
        home: DespachoPreparacionPage(saleId: 1, documento: 'V001-7793', verificar: verificar, onCambio: () {}),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _desmontar(WidgetTester tester) => tester.pumpWidget(const SizedBox());

void main() {
  testWidgets('se cuentan los productos y solo con todos se puede finalizar', (tester) async {
    final repo = _Repo();
    await _abrir(tester, repo);

    expect(find.text('Segunda verificación'), findsOneWidget);
    FilledButton finalizar() => tester.widget(find.widgetWithText(FilledButton, 'Finalizar verificación'));
    expect(finalizar().onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('recuento-producto-11')));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(finalizar().onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('recuento-producto-12')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizar verificación'));
    await tester.pumpAndSettle();

    expect(repo.guardadas.map((g) => g.finalizar), [false, false, true]);
    expect(repo.guardadas.last.numero, 2);
    expect(repo.guardadas.last.productos, [11, 12]);
    // Vuelve al detalle del pedido.
    expect(find.text('Detalle de despacho'), findsOneWidget);
    await _desmontar(tester);
  });

  testWidgets('a medias se guarda solo, sin botón, y al volver sigue donde quedó', (tester) async {
    final repo = _Repo(verificaciones: [
      {'numero': 2, 'productos': [11], 'por': 'Ricardo S.', 'finalizada': false},
    ]);
    await _abrir(tester, repo);

    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('Guardar'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('recuento-producto-11')));
    await tester.pumpAndSettle();
    expect(repo.guardadas.single.numero, 2);
    expect(repo.guardadas.single.productos, isEmpty);
    expect(repo.guardadas.single.finalizar, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Detalle de despacho'), findsOneWidget);
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verificación adicional'));
    await tester.pumpAndSettle();
    expect(find.text('0/2'), findsOneWidget);
    await _desmontar(tester);
  });

  testWidgets('con la segunda hecha, la que sigue es la tercera y se entra por el ⋮', (tester) async {
    final repo = _Repo(verificaciones: [
      {'numero': 2, 'productos': [11, 12], 'por': 'Ricardo S.', 'finalizada': true},
    ]);
    await _abrir(tester, repo, verificar: false);

    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verificación adicional'));
    await tester.pumpAndSettle();
    expect(find.text('Tercera verificación'), findsOneWidget);
    expect(find.text('0/2'), findsOneWidget);
    await _desmontar(tester);
  });

  testWidgets('en los productos, al check verde se suma el de cada verificación terminada', (tester) async {
    final repo = _Repo(verificaciones: [
      {'numero': 2, 'productos': [11, 12], 'por': 'Ricardo S.', 'finalizada': true},
      {'numero': 3, 'productos': [11], 'por': 'Ricardo S.', 'finalizada': false},
    ]);
    await _abrir(tester, repo, verificar: false);

    await tester.tap(find.text('Productos y series'));
    await tester.pumpAndSettle();
    Finder check(String de) => find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == de);
    expect(check('Confirmado'), findsNWidgets(2));
    expect(check('Segunda verificación'), findsNWidgets(2));
    expect(check('Tercera verificación'), findsNothing);
    await _desmontar(tester);
  });

  testWidgets('con la tercera hecha ya no se ofrece otra: el máximo son 3', (tester) async {
    final repo = _Repo(verificaciones: [
      {'numero': 2, 'productos': [11, 12], 'por': 'Ricardo S.', 'finalizada': true},
      {'numero': 3, 'productos': [11, 12], 'por': 'Ricardo S.', 'finalizada': true},
    ]);
    await _abrir(tester, repo, verificar: false);

    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar incidencia'), findsOneWidget);
    expect(find.text('Verificación adicional'), findsNothing);
    await _desmontar(tester);
  });

  testWidgets('con un servidor que todavía no la tiene, no se ofrece', (tester) async {
    await _abrir(tester, _Repo(verificaciones: null), verificar: false);

    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar incidencia'), findsOneWidget);
    expect(find.text('Verificación adicional'), findsNothing);
    await _desmontar(tester);
  });
}
