import 'package:app_novik/domain/entities/despacho_almacen_entity.dart';
import 'package:app_novik/presentation/components/components.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_verificacion_view.dart';
import 'package:app_novik/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Guardado = ({bool codigoOk, List<String> series, bool confirmar});

Future<List<_Guardado>> _pantalla(WidgetTester tester, {bool confirmado = false}) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final guardados = <_Guardado>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: DespachoVerificacionView(
          producto: DespachoProductoPreparacion(
            productSaleId: 1,
            codigo: 'J-ST450',
            nombre: 'TWEETER',
            descripcion: null,
            categoria: 'Tweeter',
            marca: '7POWER',
            img: null,
            codBarra: '123456',
            cantidad: 2,
            codigoOk: false,
            series: const [],
            verificado: confirmado,
          ),
          editable: !confirmado,
          onGuardar: ({required codigoOk, required series, required confirmar}) async {
            guardados.add((codigoOk: codigoOk, series: series, confirmar: confirmar));
            return true;
          },
          onVolver: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return guardados;
}

void main() {
  testWidgets('se ve el resumen, los dos campos y una fila pendiente por unidad', (tester) async {
    await _pantalla(tester);
    // El código, la categoría y la marca, sin la descripción.
    expect(find.text('J-ST450 · Tweeter · 7POWER'), findsOneWidget);
    expect(find.text('Escanear o ingresar código'), findsOneWidget);
    expect(find.text('Escanear o ingresar serie'), findsOneWidget);
    expect(find.text('0 de 2 registrados'), findsOneWidget);
    expect(find.text('Unidad 01'), findsOneWidget);
    expect(find.text('Unidad 02'), findsOneWidget);
    // Una "Pendiente" del resumen y una por unidad.
    expect(find.text('Pendiente'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('el código y las series se marcan sin que los campos se muevan, y se confirma', (tester) async {
    final guardados = await _pantalla(tester);
    final codigo = find.byKey(const Key('codigo-barras'));
    final serie = find.byKey(const Key('numero-serie'));
    final lugar = tester.getRect(serie);

    await tester.enterText(codigo, '999');
    await tester.pump();
    expect(find.text('No coincide'), findsOneWidget);
    expect(tester.getRect(serie), lugar);

    await tester.enterText(codigo, '123456');
    await tester.pump();
    expect(find.text('Coincide'), findsOneWidget);

    for (final s in ['SN-1', 'SN-1']) {
      await tester.enterText(serie, s);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }
    expect(find.text('Serie ya registrada'), findsOneWidget);
    expect(find.text('SN-1'), findsOneWidget);
    expect(tester.getRect(serie), lugar);

    await tester.tap(find.text('Confirmar producto'));
    await tester.pump();
    expect(guardados.single.codigoOk, isTrue);
    expect(guardados.single.series, ['SN-1']);
    expect(guardados.single.confirmar, isTrue);
  });

  testWidgets('el código de barras o el del producto no entran como serie', (tester) async {
    await _pantalla(tester);
    final serie = find.byKey(const Key('numero-serie'));

    for (final (leido, aviso) in [
      ('123456', 'Es el código de barras, no la serie'),
      ('j-st450', 'Es el código, no la serie'),
    ]) {
      await tester.enterText(serie, leido);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text(aviso), findsOneWidget);
      expect(find.text('Pendiente'), findsNWidgets(3));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('lo escrito en "Código de barras", aunque no coincida, tampoco entra como serie', (tester) async {
    await _pantalla(tester);
    await tester.enterText(find.byKey(const Key('codigo-barras')), '884938509343');
    await tester.pump();
    expect(find.text('No coincide'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('numero-serie')), '884938509343');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Es el código de barras, no la serie'), findsOneWidget);
    expect(find.text('Pendiente'), findsNWidgets(3));

    // Una serie distinta sí entra.
    await tester.enterText(find.byKey(const Key('numero-serie')), 'SN-1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('SN-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ya confirmado, la misma pantalla con los campos y botones apagados', (tester) async {
    await _pantalla(tester, confirmado: true);
    expect(find.text('Sin código escaneado'), findsOneWidget);
    expect(find.text('Escanear o ingresar código'), findsNothing);
    expect(find.byTooltip('Escanear código de barras'), findsNWidgets(2));
    // "Confirmar producto" también está, apagado.
    final confirmar = find.ancestor(of: find.text('Confirmar producto'), matching: find.bySubtype<ButtonStyleButton>());
    expect(tester.widget<ButtonStyleButton>(confirmar).onPressed, isNull);
    for (final boton in tester.widgetList<IconButton>(find.byType(IconButton))) {
      if (boton.tooltip == 'Escanear código de barras' || boton.tooltip == 'Agregar serie') {
        expect(boton.onPressed, isNull);
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('lo leído con la cámara no abre el teclado; escrito a mano, el cursor sigue', (tester) async {
    await _pantalla(tester);
    final serie = find.byKey(const Key('numero-serie'));
    final camaras = find.byType(BarcodeScanButton);

    // El cursor estaba en la serie al abrir la cámara.
    await tester.tap(serie);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    tester.widget<BarcodeScanButton>(camaras.last).onScanned('SH0820261548');
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.text('SH0820261548'), findsOneWidget);

    // El código del producto leído con la cámara tampoco lo abre.
    tester.widget<BarcodeScanButton>(camaras.first).onScanned('123456');
    await tester.pump();
    expect(find.text('Coincide'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);

    // A mano (o con pistola lectora) queda listo para la siguiente.
    await tester.enterText(serie, 'SN-2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('SN-2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('también vale el código del sistema, sin importar mayúsculas', (tester) async {
    await _pantalla(tester);
    await tester.enterText(find.byKey(const Key('codigo-barras')), 'j-st450');
    await tester.pump();
    expect(find.text('Coincide'), findsOneWidget);
  });
}
