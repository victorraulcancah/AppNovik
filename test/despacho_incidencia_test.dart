import 'dart:convert';
import 'dart:typed_data';

import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/despacho_model.dart';
import 'package:app_novik/domain/entities/despacho_entity.dart';
import 'package:app_novik/domain/repositories/despacho_repository.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_incidencia_productos.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_incidencia_sheet.dart';
import 'package:app_novik/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Una imagen PNG de 1x1.
final _foto = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

typedef _Enviado = ({String motivo, List<ProductoReportado> productos, String? evidencia});

class _Repo implements DespachoRepository {
  final enviados = <_Enviado>[];

  @override
  Future<Either<Failure, IncidenciasPedido>> getIncidencias({required int saleId}) async => Either.right(
    incidenciasPedidoFromJson({
      'estado': 'preparando',
      'motivos': [
        {'value': 'producto_danado', 'label': 'Producto dañado'},
        {'value': 'faltante', 'label': 'Faltante de mercadería'},
        {'value': 'cambio_informacion', 'label': 'Cambiar información de despacho'},
      ],
      'productos': [
        {'product_sale_id': 100, 'codigo': 'TRS45', 'nombre': 'Tweeter', 'cantidad': 4},
        {'product_sale_id': 101, 'codigo': 'TRS-12X', 'nombre': 'Parlante', 'cantidad': 2},
      ],
    }),
  );

  @override
  Future<Either<Failure, void>> registrarIncidencia({
    required int saleId,
    required String motivo,
    String? comentario,
    List<ProductoReportado> productos = const [],
    String? evidencia,
  }) async {
    enviados.add((motivo: motivo, productos: productos, evidencia: evidencia));
    return Either.right(null);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<_Repo> _abrir(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo();
  await tester.pumpWidget(
    Provider<DespachoRepository>.value(
      value: repo,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showRegistrarIncidencia(context, saleId: 1, documento: 'V001-7676'),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return repo;
}

Finder get _registrar => find.widgetWithText(FilledButton, 'Registrar incidencia');

String _cantidad(WidgetTester tester, int n) =>
    tester.widget<TextField>(find.byKey(Key('cantidad-$n'))).controller!.text;

void main() {
  testWidgets('faltante: no deja poner más de lo solicitado y se pueden agregar varios códigos', (tester) async {
    final repo = await _abrir(tester);
    expect(find.text('Productos afectados'), findsNothing);

    await tester.tap(find.text('Faltante de mercadería'));
    await tester.pumpAndSettle();
    expect(find.text('Productos afectados'), findsOneWidget);
    expect(find.text('4 und.'), findsOneWidget);
    expect(find.text('Cantidad faltante'), findsOneWidget);
    // La serie y la foto son solo del producto dañado.
    expect(find.text('Número de serie (si corresponde)'), findsNothing);
    expect(find.text('Adjuntar evidencia fotográfica'), findsNothing);

    // Pidió 4: el 6 no se llega a escribir.
    await tester.enterText(find.byKey(const Key('cantidad-1')), '6');
    await tester.pump();
    expect(_cantidad(tester, 1), '1');
    expect(find.text('Máximo 4'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('cantidad-1')), '3');
    await tester.pump();
    expect(find.text('Máximo 4'), findsNothing);

    await tester.tap(find.text('Agregar producto'));
    await tester.pumpAndSettle();
    // Con la segunda fila sin producto todavía no se puede registrar.
    expect(tester.widget<FilledButton>(_registrar).onPressed, isNull);
    // El toque lo recibe el campo que envuelve a la pista.
    await tester.tap(find.text('Seleccionar producto'), warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('TRS-12X').last);
    await tester.pumpAndSettle();
    expect(find.text('2 und.'), findsOneWidget);
    // Ya están los dos códigos del pedido.
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Agregar producto')).onPressed, isNull);

    await tester.tap(_registrar);
    await tester.pumpAndSettle();
    final e = repo.enviados.single;
    expect(e.motivo, 'faltante');
    expect([for (final p in e.productos) (p.productSaleId, p.cantidad, p.serie)], [(100, 3.0, null), (101, 1.0, null)]);
    expect(e.evidencia, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('producto dañado: va con su serie y la foto; se puede quitar una fila', (tester) async {
    final anterior = elegirFotoEvidencia;
    elegirFotoEvidencia = (_) async => Uint8List.fromList(_foto);
    addTearDown(() => elegirFotoEvidencia = anterior);
    final repo = await _abrir(tester);

    await tester.tap(find.text('Producto dañado'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('serie-1')), 'SN-9');
    await tester.tap(find.text('Agregar producto'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quitar producto').last);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Quitar producto'), findsNothing);

    await tester.tap(find.text('Adjuntar evidencia fotográfica'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Foto adjunta'), findsOneWidget);

    await tester.tap(_registrar);
    await tester.pumpAndSettle();
    final e = repo.enviados.single;
    expect([for (final p in e.productos) (p.productSaleId, p.cantidad, p.serie)], [(100, 1.0, 'SN-9')]);
    expect(e.evidencia, startsWith('data:image/png;base64,iVBOR'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('cambiar información no pide productos', (tester) async {
    final repo = await _abrir(tester);
    await tester.tap(find.text('Cambiar información de despacho'));
    await tester.pumpAndSettle();
    expect(find.text('Productos afectados'), findsNothing);
    await tester.tap(_registrar);
    await tester.pumpAndSettle();
    expect(repo.enviados.single.productos, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
