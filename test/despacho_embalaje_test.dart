import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/despacho_almacen_model.dart';
import 'package:app_novik/domain/entities/despacho_almacen_entity.dart';
import 'package:app_novik/domain/repositories/despacho_almacen_repository.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_almacen_comun.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_embalaje_view.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_tema.dart';
import 'package:app_novik/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/screen_look.dart';

typedef _Guardado = ({int? bultos, double? peso, bool conGuia});

class _Repo implements DespachoAlmacenRepository {
  final double pesoCalculado;
  final Map<String, dynamic>? detalle;
  _Repo(this.pesoCalculado, {this.detalle});

  final guardados = <_Guardado>[];

  /// El despacho en cuyo paquete va, en cada guardado (0 bultos).
  final vinculos = <int?>[];

  @override
  Future<Either<Failure, DespachoEmbalaje>> getEmbalaje(int saleId) async => Either.right(
    despachoEmbalajeFromJson({
      'documento': 'V001-7676',
      'estado': 'preparando',
      'paso': 2,
      'pesoCalculado': pesoCalculado,
      'puedePreparar': true,
      'detalle': ?detalle,
      'vinculables': [
        {'id': 44, 'documento': 'V001-7775', 'despacho': 'D001-0058', 'bultos': 3, 'estado': 'listo'},
      ],
      'historial': [
        {'titulo': 'Despacho confirmado', 'estado': 'por_preparar', 'fecha': '2026-12-05 12:34:00', 'por': 'Gustavo M.'},
      ],
    }, saleId: saleId),
  );

  @override
  Future<Either<Failure, String?>> guardarEmbalaje(int saleId, {int? bultos, int? incluidoEnId, double? peso, required bool conGuia}) async {
    guardados.add((bultos: bultos, peso: peso, conGuia: conGuia));
    vinculos.add(incluidoEnId);
    return Either.right(null);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<_Repo> _pantalla(WidgetTester tester, {double pesoCalculado = 0}) async {
  tester.view.physicalSize = const Size(400, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo(pesoCalculado);
  await tester.pumpWidget(
    Provider<DespachoAlmacenRepository>.value(
      value: repo,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: DespachoEmbalajeView(
            saleId: 1,
            onCambio: () {},
            onGuardado: () {},
            onVerProductos: () {},
            onCerrar: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

String _texto(WidgetTester tester, String key) => tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

void main() {
  // La tarjeta del vendedor, la guía y las etiquetas en un teléfono angosto, con letra grande y en modo oscuro.
  for (final look in screenLooks) {
    testWidgets('el paso 2 se ve bien (${look.label})', (tester) async {
      await prepareLook(tester, look);
      final repo = _Repo(
        0,
        detalle: const {
          'modalidad': 'agencia',
          'receptor': 'BATERIAS MIRENE SOCIEDAD ANONIMA CERRADA',
          'documento': '20615725561',
          'telefono': '+51 984 881 550',
          'agencia': 'TRANSPORTES SHALOM EMPRESARIAL',
          'sucursal': 'SEDE PIURA CENTRO',
          'entregaAgencia': 'domicilio',
          'pagoFlete': 'destino',
          'direccion': 'Av. Grau 1250 interior 3, urbanización San Eduardo',
          'ubicacion': 'Piura, Piura, Piura',
          'referencia': 'Frente al parque principal.',
          'indicaciones': 'Coordinar con el cliente antes de la entrega.',
        },
      );
      await tester.pumpWidget(
        Provider<DespachoAlmacenRepository>.value(
          value: repo,
          child: lookApp(
            look,
            home: Scaffold(
              body: DespachoTema(
                child: DespachoEmbalajeView(
                  saleId: 1,
                  onCambio: () {},
                  onGuardado: () {},
                  onVerProductos: () {},
                  onCerrar: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('bultos y peso van lado a lado y se guardan solos, igual que la guía', (tester) async {
    final repo = await _pantalla(tester);
    expect(find.text('Peso no registrado. Ingresar manualmente.'), findsOneWidget);
    final bultos = find.byKey(const Key('bultos'));
    final peso = find.byKey(const Key('peso'));
    expect(tester.getTopLeft(bultos).dy, tester.getTopLeft(peso).dy);

    await tester.enterText(bultos, '4');
    await tester.enterText(peso, '12.5');
    await tester.pump(const Duration(seconds: 1));
    expect(repo.guardados.last, (bultos: 4, peso: 12.5, conGuia: false));
    expect(find.text('4 etiquetas'), findsOneWidget);

    final etiquetas = tester.getTopLeft(find.text('Etiquetas de despacho'));
    expect(find.text('Sin guía'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump(const Duration(seconds: 1));
    expect(repo.guardados.last.conGuia, isTrue);
    expect(find.text('Registrar guía'), findsOneWidget);
    // Elegir la guía no mueve lo de abajo.
    expect(tester.getTopLeft(find.text('Etiquetas de despacho')), etiquetas);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el seguimiento viene cerrado y se abre con la flecha', (tester) async {
    await _pantalla(tester);
    expect(find.text('Guardado automático'), findsOneWidget);
    expect(find.text('Finalizar preparación'), findsOneWidget);
    expect(find.text('Despacho confirmado'), findsNothing);

    await tester.tap(find.text('Seguimiento'));
    await tester.pump();
    expect(find.text('Despacho confirmado'), findsOneWidget);
    expect(find.text('05/12/26 · 12:34 pm · Gustavo M.'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pump();
    expect(find.text('Despacho confirmado'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('con peso calculado se ve en el campo y se puede volver a él', (tester) async {
    final repo = await _pantalla(tester, pesoCalculado: 3.5);
    expect(_texto(tester, 'peso'), '3.5');

    await tester.enterText(find.byKey(const Key('peso')), '9');
    await tester.pump(const Duration(seconds: 1));
    expect(repo.guardados.last.peso, 9);

    await tester.tap(find.text('Usar calculado'));
    await tester.pump(const Duration(seconds: 1));
    expect(_texto(tester, 'peso'), '3.5');
    expect(repo.guardados.last.peso, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el teclado se baja solo al rato de escribir los bultos, sin cortar un número de dos cifras', (
    tester,
  ) async {
    await _pantalla(tester);
    final bultos = find.byKey(const Key('bultos'));
    bool conTeclado() => tester.widget<TextField>(bultos).focusNode!.hasFocus;

    await tester.enterText(bultos, '1');
    await tester.pump(const Duration(milliseconds: 500));
    expect(conTeclado(), isTrue);
    await tester.enterText(bultos, '12');
    await tester.pump(const Duration(milliseconds: 500));
    expect(conTeclado(), isTrue);

    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(conTeclado(), isFalse);
    expect(tester.widget<TextField>(bultos).controller!.text, '12');

    // Con 0 también, y queda a la vista "Vincular despacho".
    await tester.enterText(bultos, '0');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(conTeclado(), isFalse);
    expect(find.text('Vincular despacho'), findsOneWidget);

    // Si se borra todo, se queda para escribir.
    await tester.enterText(bultos, '');
    await tester.pump(const Duration(seconds: 2));
    expect(conTeclado(), isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('con 0 bultos se vincula a un despacho listo del cliente y no hay etiquetas', (tester) async {
    final repo = await _pantalla(tester);
    expect(find.byKey(const Key('vincular-despacho')), findsNothing);

    await tester.enterText(find.byKey(const Key('bultos')), '0');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Vincular despacho'), findsOneWidget);
    expect(find.text('Etiquetas de despacho'), findsNothing);
    expect(find.text('Peso no registrado. Ingresar manualmente.'), findsNothing);
    // Sin elegir el despacho no se finaliza.
    VoidCallback? finalizar() => tester.widget<DespachoPie>(find.byType(DespachoPie)).onPrincipal;
    expect(finalizar(), isNull);

    await tester.tap(find.byKey(const Key('despacho-vinculado')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('V001-7775 · D001-0058 · 3 bultos · Listo').last);
    await tester.pump(const Duration(seconds: 1));
    expect(repo.guardados.last.bultos, 0);
    expect(repo.vinculos.last, 44);
    expect(finalizar(), isNotNull);

    // Con bultos propios el vínculo se suelta.
    await tester.enterText(find.byKey(const Key('bultos')), '2');
    await tester.pump(const Duration(seconds: 1));
    expect(repo.vinculos.last, isNull);
    expect(find.text('2 etiquetas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
