import 'package:app_novik/presentation/components/components.dart';
import 'package:app_novik/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// La barra de botones del teléfono no debe tapar el final de las pantallas ni de las hojas (reporte del cliente).

const _alto = 800.0;
const _barra = 48.0;

Future<void> _pantalla(WidgetTester tester, Widget home) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, _alto);
  tester.view.padding = const FakeViewPadding(bottom: _barra);
  tester.view.viewPadding = const FakeViewPadding(bottom: _barra);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.light, builder: (context, child) => AppSystemBarSpace(child: child!), home: home),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('el final de una pantalla que se desplaza queda sobre la barra', (tester) async {
    await _pantalla(
      tester,
      // Con su propio `padding`, como las pantallas de la app: así la lista no guarda sola el sitio de la barra.
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [for (var i = 0; i < 40; i++) SizedBox(height: 40, child: Text('Fila $i'))],
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Fila 39'), 300);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('Fila 39')).dy, lessThanOrEqualTo(_alto - _barra));
  });

  testWidgets('la última opción de una hoja de abajo queda sobre la barra', (tester) async {
    await _pantalla(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 8),
                children: const [ListTile(title: Text('Todos los distritos')), ListTile(title: Text('Lima'))],
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.widgetWithText(ListTile, 'Lima')).dy, lessThanOrEqualTo(_alto - _barra));
  });

  testWidgets('con el teclado abierto no deja una franja de más', (tester) async {
    await _pantalla(tester, const Scaffold(body: SizedBox.expand(key: Key('cuerpo'))));
    expect(tester.getBottomLeft(find.byKey(const Key('cuerpo'))).dy, _alto - _barra);
    // Android: con el teclado arriba, el padding de la barra pasa a 0 y manda el teclado.
    tester.view.padding = FakeViewPadding.zero;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.byKey(const Key('cuerpo'))).dy, _alto - 300);
  });
}
