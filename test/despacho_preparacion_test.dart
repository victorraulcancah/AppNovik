import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/despacho_almacen_model.dart';
import 'package:app_novik/domain/entities/despacho_almacen_entity.dart';
import 'package:app_novik/domain/repositories/despacho_almacen_repository.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_preparacion_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/screen_look.dart';

// La cabecera de la preparación (diseño del cliente, 07/12): cliente, estado y modalidad; el avance con porcentaje,
// quién prepara y los minutos; "Productos" con su buscador.

class _Repo implements DespachoAlmacenRepository {
  final String estado;
  _Repo(this.estado);

  @override
  Future<Either<Failure, DespachoPreparacion>> getPreparacion(int saleId) async => Either.right(
    despachoPreparacionFromJson({
      'venta': {'id': 1, 'documento': 'V001-7675'},
      'cliente': 'MARIA DEL PILAR MOSQUETA QUISPE',
      'modalidad': 'delivery',
      'estado': estado,
      'paso': 1,
      'inicio': DateTime.now().subtract(const Duration(minutes: 20)).toIso8601String(),
      'preparadoPor': 'GUSTAVO MIRANDA PUN',
      'puedePreparar': true,
      'productos': [
        _producto(1, 'ST8.4', 'Medio rango', 4),
        _producto(2, 'TR8.4', 'Medio rango', 2),
        _producto(3, 'EVO.1XXL', 'Amplificador', 2),
      ],
    }, saleId: saleId),
  );

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Map<String, dynamic> _producto(int id, String codigo, String categoria, int cantidad) => {
  'product_sale_id': id,
  'codigo': codigo,
  'nombre': codigo,
  'categoria': categoria,
  'marca': '7POWER',
  'cantidad': cantidad,
};

Future<void> _pantalla(WidgetTester tester, ScreenLook look, {String estado = 'preparando'}) async {
  await prepareLook(tester, look);
  await tester.pumpWidget(
    Provider<DespachoAlmacenRepository>.value(
      value: _Repo(estado),
      child: lookApp(look, home: DespachoPreparacionPage(saleId: 1, documento: 'V001-7675', onCambio: () {})),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('cliente, avance, quién prepara y los minutos', (tester) async {
    await _pantalla(tester, const ScreenLook(scale: 1.0, size: Size(390, 1200)));
    for (final texto in [
      'Preparación de despacho',
      'V001-7675 · Paso 1 de 2',
      'Cliente',
      'Preparando',
      'Maria del Pilar Mosqueta Quispe',
      'Delivery',
      '0/8',
      '0%',
      'Gustavo Miranda Pun',
      '20 min',
      'Productos',
      'Confirma todos los productos',
    ]) {
      expect(find.text(texto), findsOneWidget, reason: texto);
    }
    // Ya en preparación, la categoría y la marca van en una línea y no se repite cuántos códigos son (PDF).
    expect(find.text('Medio rango · 7POWER'), findsNWidgets(2));
    expect(find.text('3 códigos'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la lupa filtra por código o categoría y ✕ vuelve a todos', (tester) async {
    await _pantalla(tester, const ScreenLook(scale: 1.0, size: Size(390, 1200)));
    final antes = tester.getTopLeft(find.text('ST8.4'));
    await tester.tap(find.byTooltip('Buscar producto'));
    await tester.pumpAndSettle();
    // El buscador ocupa el mismo sitio: la lista no se mueve.
    expect(tester.getTopLeft(find.text('ST8.4')), antes);

    await tester.enterText(find.byType(TextFormField), 'ampli');
    await tester.pumpAndSettle();
    expect(find.text('EVO.1XXL'), findsOneWidget);
    expect(find.text('ST8.4'), findsNothing);

    await tester.enterText(find.byType(TextFormField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Ningún producto coincide con la búsqueda.'), findsOneWidget);

    await tester.tap(find.byTooltip('Cerrar buscador'));
    await tester.pumpAndSettle();
    expect(find.text('ST8.4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('antes de comenzar, tocar "3 códigos" o la lupa abre el buscador', (tester) async {
    await _pantalla(tester, const ScreenLook(scale: 1.0, size: Size(390, 1200)), estado: 'por_preparar');
    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('3 códigos'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'ampli');
    await tester.pumpAndSettle();
    expect(find.text('EVO.1XXL'), findsOneWidget);
    expect(find.text('ST8.4'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('las indicaciones se abren en una ventana, con el estilo de despacho', (tester) async {
    await _pantalla(tester, const ScreenLook(scale: 1.0, size: Size(390, 1200)));
    await tester.tap(find.byTooltip('Indicaciones de despacho'));
    await tester.pumpAndSettle();
    expect(find.text('El vendedor no dejó indicaciones para este despacho.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('El vendedor no dejó indicaciones para este despacho.'), findsNothing);
  });

  for (final look in screenLooks) {
    testWidgets('se ve bien (${look.label})', (tester) async {
      await _pantalla(tester, look);
      // A 320 px los textos del pie se achican y el medidor solo ve el borde suavizado de la letra:
      // ahí se revisa solo que nada se desborde.
      await expectLooksRight(tester, look, contrast: look.size.width >= 360);
    });
  }
}
