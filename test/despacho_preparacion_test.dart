import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/despacho_almacen_model.dart';
import 'package:app_novik/domain/entities/despacho_almacen_entity.dart';
import 'package:app_novik/domain/repositories/despacho_almacen_repository.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_almacen_comun.dart' show oracionDespacho;
import 'package:app_novik/presentation/pages/despachos/despacho_preparacion_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/screen_look.dart';

// La cabecera de la preparación (diseño del cliente, 07/12): cliente, estado y modalidad; el avance con porcentaje,
// quién prepara y los minutos; "Productos" con su buscador.

class _Repo implements DespachoAlmacenRepository {
  final String estado;
  final String? indicaciones;
  int paso;
  int retrocesos = 0;
  bool anulado = false;
  bool salio = false;
  _Repo(this.estado, {this.indicaciones, this.paso = 1});

  @override
  Future<Either<Failure, DespachoEmbalaje>> getEmbalaje(int saleId) async => Either.right(
    despachoEmbalajeFromJson({
      'documento': 'V001-7675',
      'estado': estado,
      'paso': 2,
      'pesoCalculado': 0,
      'puedeRepartir': true,
      'choferes': [
        {'id': 5, 'name': 'GUSTAVO MARTINEZ'},
      ],
      'puedePreparar': true,
      'historial': [],
    }, saleId: saleId),
  );

  @override
  Future<Either<Failure, String?>> enCamino(int saleId, {int? choferId, String? repartidor, String? seguimiento}) async {
    salio = true;
    return Either.right('Pedido en camino');
  }

  @override
  Future<Either<Failure, String?>> retrocederPreparacion(int saleId) async {
    retrocesos++;
    paso = 1;
    return Either.right('Volviste a la preparación');
  }

  @override
  Future<Either<Failure, DespachoPreparacion>> getPreparacion(int saleId) async => Either.right(
    despachoPreparacionFromJson({
      'venta': {'id': 1, 'documento': 'V001-7675'},
      'cliente': 'MARIA DEL PILAR MOSQUETA QUISPE',
      'modalidad': 'delivery',
      'indicaciones': indicaciones,
      'vendedor': 'GEORGE BELTRAN',
      'estado': estado,
      'paso': paso,
      if (anulado) 'anulado': {'fecha': '2026-12-14T11:12:00', 'por': 'Naomi R.'},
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

Future<_Repo> _pantalla(
  WidgetTester tester,
  ScreenLook look, {
  String estado = 'preparando',
  String? indicaciones,
  int paso = 1,
}) async {
  await prepareLook(tester, look);
  final repo = _Repo(estado, indicaciones: indicaciones, paso: paso);
  await tester.pumpWidget(
    Provider<DespachoAlmacenRepository>.value(
      value: repo,
      child: lookApp(look, home: DespachoPreparacionPage(saleId: 1, documento: 'V001-7675', onCambio: () {})),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('en el embalaje, "Volver a preparación" regresa al paso 1 sin cancelar todo', (tester) async {
    final repo = await _pantalla(tester, const ScreenLook(scale: 1.0, size: Size(390, 1200)), paso: 2);
    expect(find.text('V001-7675 · Paso 2 de 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    // Además de cancelar (que borra todo), se puede retroceder.
    expect(find.text('Cancelar'), findsOneWidget);
    await tester.tap(find.text('Volver a preparación'));
    await tester.pumpAndSettle();
    expect(find.text('¿Volver a la preparación?'), findsOneWidget);
    await tester.tap(find.text('Sí, volver'));
    await tester.pumpAndSettle();

    expect(repo.retrocesos, 1);
    // De vuelta en el paso 1, con sus productos para corregir.
    expect(find.text('Preparación de despacho'), findsOneWidget);
    expect(find.text('V001-7675 · Paso 1 de 2'), findsOneWidget);
    expect(find.text('ST8.4'), findsOneWidget);
    // Y ya no ofrece volver: está en el paso 1.
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Volver a preparación'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('si anulan el documento mientras se prepara, avisa y vuelve a la lista', (tester) async {
    const look = ScreenLook(scale: 1.0, size: Size(390, 1200));
    await prepareLook(tester, look);
    final repo = _Repo('preparando');
    var cambios = 0;
    await tester.pumpWidget(
      Provider<DespachoAlmacenRepository>.value(
        value: repo,
        child: lookApp(
          look,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DespachoPreparacionPage(saleId: 1, documento: 'V001-7675', onCambio: () => cambios++),
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Documento anulado'), findsNothing);

    repo.anulado = true;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Documento anulado'), findsOneWidget);
    expect(find.text('No es posible continuar con la preparación de este documento.'), findsOneWidget);
    // Ni tocando fuera ni con "atrás" se sigue con el pedido.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Documento anulado'), findsOneWidget);

    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.byType(DespachoPreparacionPage), findsNothing);
    expect(find.text('Abrir'), findsOneWidget);
    expect(cambios, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uno que volvió del vendedor con el paso 2 guardado abre la preparación, no el embalaje', (tester) async {
    await _pantalla(tester, const ScreenLook(scale: 1.0, size: Size(390, 1200)), estado: 'por_preparar', paso: 2);
    expect(find.text('Comenzar preparación'), findsOneWidget);
    expect(find.text('Finalizar preparación'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('al marcar en camino se cierra y se vuelve a la lista', (tester) async {
    const look = ScreenLook(scale: 1.0, size: Size(390, 1200));
    await prepareLook(tester, look);
    final repo = _Repo('listo', paso: 2);
    var cambios = 0;
    await tester.pumpWidget(
      Provider<DespachoAlmacenRepository>.value(
        value: repo,
        child: lookApp(
          look,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DespachoPreparacionPage(saleId: 1, documento: 'V001-7675', onCambio: () => cambios++),
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcar en camino'));
    await tester.pumpAndSettle();
    // El botón de la hoja "Iniciar traslado".
    await tester.tap(find.text('Marcar en camino').last);
    await tester.pumpAndSettle();

    expect(repo.salio, isTrue);
    expect(find.byType(DespachoPreparacionPage), findsNothing);
    expect(find.text('Abrir'), findsOneWidget);
    expect(cambios, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('en el paso 1 no se ofrece "Volver a preparación"', (tester) async {
    await _pantalla(tester, const ScreenLook(scale: 1.0, size: Size(390, 1200)));
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Volver a preparación'), findsNothing);
    expect(find.text('Cancelar'), findsOneWidget);
  });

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

  testWidgets('el buscador sube al borde con el teclado abierto y el teclado baja solo al haber resultado', (
    tester,
  ) async {
    await _pantalla(tester, const ScreenLook(scale: 1.0, size: Size(360, 640)));
    final antes = tester.getTopLeft(find.text('Productos')).dy;
    await tester.tap(find.byTooltip('Buscar producto'));
    await tester.pump();
    // Se abre el teclado (300 px).
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    final campo = find.byType(TextFormField);
    // El buscador quedó arriba, con los productos debajo a la vista (sobre el teclado), sin correrse de más.
    expect(tester.getTopLeft(campo).dy, lessThan(antes));
    expect(tester.getTopLeft(campo).dy - tester.getBottomLeft(find.text('V001-7675 · Paso 1 de 2')).dy, lessThan(60));
    expect(tester.getTopLeft(find.text('ST8.4')).dy, lessThan(640 - 300));
    EditableText texto() => tester.widget<EditableText>(find.descendant(of: campo, matching: find.byType(EditableText)));

    // Sin resultado el teclado sigue; con resultado baja solo.
    await tester.enterText(campo, 'zzz');
    await tester.pump(const Duration(seconds: 2));
    expect(texto().focusNode.hasFocus, isTrue);
    await tester.enterText(campo, 'ampli');
    await tester.pump(const Duration(milliseconds: 300));
    expect(texto().focusNode.hasFocus, isTrue, reason: 'espera a que se deje de escribir');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('EVO.1XXL'), findsOneWidget);
    expect(texto().focusNode.hasFocus, isFalse);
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
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.text('El vendedor no dejó indicaciones para este despacho.'), findsNothing);
  });

  testWidgets('las indicaciones salen como oración, con quién las dejó, y se cierran con ✕', (tester) async {
    await _pantalla(
      tester,
      const ScreenLook(scale: 1.0, size: Size(390, 1200)),
      indicaciones: 'COORDINAR CON EL CLIENTE ANTES DE ENTREGAR PARA EVITAR INCONVENIENTES.',
    );
    await tester.tap(find.byTooltip('Indicaciones de despacho'));
    await tester.pumpAndSettle();
    expect(find.text('Mensaje del vendedor'), findsOneWidget);
    expect(find.text('Coordinar con el cliente antes de entregar para evitar inconvenientes.'), findsOneWidget);
    expect(find.text('George B.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Cerrar indicaciones'));
    await tester.pumpAndSettle();
    expect(find.text('Mensaje del vendedor'), findsNothing);
  });

  test('las indicaciones en mayúsculas pasan a oración; si ya traen minúsculas, no se tocan', () {
    expect(oracionDespacho('LLAMAR ANTES. NO DEJAR CON EL PORTERO'), 'Llamar antes. No dejar con el portero');
    expect(oracionDespacho('Dejar en recepción'), 'Dejar en recepción');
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
