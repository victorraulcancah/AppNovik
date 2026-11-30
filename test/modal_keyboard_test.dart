import 'package:app_novik/presentation/components/components.dart';
import 'package:app_novik/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('en una ventana de alto fijo, el campo en el que se escribe no queda bajo el teclado', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppModal(
                context,
                title: 'Realizar Pago de Cuota',
                fixedHeight: true,
                child: Column(
                  children: [
                    for (var i = 0; i < 6; i++) const Padding(padding: EdgeInsets.only(bottom: 16), child: TextField()),
                    const TextField(
                      key: Key('descripcion'),
                      maxLines: 2,
                      decoration: InputDecoration(labelText: 'Descripción adicional'),
                    ),
                  ],
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    final cabecera = tester.getTopLeft(find.text('Realizar Pago de Cuota'));

    final campo = find.byKey(const Key('descripcion'));
    await tester.ensureVisible(campo);
    await tester.pumpAndSettle();
    await tester.tap(campo);
    await tester.pump();
    // Sube el teclado (tapa 350 de los 800 de alto).
    tester.view.viewInsets = const FakeViewPadding(bottom: 350);
    await tester.pumpAndSettle();
    await tester.enterText(campo, 'adelanto');
    await tester.pumpAndSettle();

    final texto = tester.getRect(find.descendant(of: campo, matching: find.byType(EditableText)));
    expect(texto.bottom, lessThanOrEqualTo(800 - 350));
    // La ventana no salta: la cabecera sigue donde estaba.
    expect(tester.getTopLeft(find.text('Realizar Pago de Cuota')), cabecera);

    // Al bajar el teclado el cuerpo vuelve a su alto.
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
