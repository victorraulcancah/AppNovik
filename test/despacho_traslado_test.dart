import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/despacho_almacen_model.dart';
import 'package:app_novik/domain/repositories/despacho_almacen_repository.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_traslado_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/screen_look.dart';

// "Iniciar traslado" (diseño del cliente, 07/12): chofer registrado u otra persona.

class _Repo implements DespachoAlmacenRepository {
  String? falla;
  final salidas = <({int? chofer, String? repartidor, String? seguimiento})>[];

  @override
  Future<Either<Failure, String?>> enCamino(int saleId, {int? choferId, String? repartidor, String? seguimiento}) async {
    if (falla != null) return Either.left(ServerFailure(falla!));
    salidas.add((chofer: choferId, repartidor: repartidor, seguimiento: seguimiento));
    return Either.right('Pedido en camino');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _gustavo = {'id': 5, 'name': 'GUSTAVO MARTINEZ'};

Future<_Repo> _abrir(
  WidgetTester tester, {
  ScreenLook look = const ScreenLook(scale: 1.0, size: Size(390, 800)),
  List<Map<String, dynamic>> choferes = const [_gustavo],
  bool esChofer = false,
  String modalidad = 'delivery',
}) async {
  await prepareLook(tester, look);
  final repo = _Repo();
  final embalaje = despachoEmbalajeFromJson({
    'documento': 'V001-7636',
    'codigo': 'D001-0009',
    'estado': 'listo',
    'detalle': {'modalidad': modalidad, 'agencia': 'FLORES SAC'},
    'choferes': choferes,
    'esChofer': esChofer,
  }, saleId: 1);
  await tester.pumpWidget(
    Provider<DespachoAlmacenRepository>.value(
      value: repo,
      child: lookApp(
        look,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDespachoEnCamino(context, embalaje: embalaje),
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

Future<void> _marcar(WidgetTester tester) async {
  await tester.tap(find.text('Marcar en camino'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('con un solo chofer ya viene elegido y sale con él', (tester) async {
    final repo = await _abrir(tester);
    for (final texto in ['Iniciar traslado', 'D001-0009', 'Responsable del traslado', 'Gustavo Martinez']) {
      expect(find.text(texto), findsOneWidget, reason: texto);
    }
    expect(find.byIcon(Icons.check), findsOneWidget);
    await _marcar(tester);
    expect(repo.salidas.single, (chofer: 5, repartidor: null, seguimiento: null));
    expect(find.text('Iniciar traslado'), findsNothing);
  });

  testWidgets('otra persona: se manda su nombre y la hoja no cambia de alto', (tester) async {
    final repo = await _abrir(tester, modalidad: 'agencia');
    final antes = tester.getTopLeft(find.text('Iniciar traslado'));
    await tester.tap(find.text('Otra persona'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Iniciar traslado')), antes);
    await tester.enterText(find.byType(TextField).first, 'JUAN PEREZ');
    await tester.enterText(find.byType(TextField).last, 'F-123');
    await _marcar(tester);
    expect(repo.salidas.single, (chofer: null, repartidor: 'JUAN PEREZ', seguimiento: 'F-123'));
  });

  testWidgets('con varios choferes no se elige ninguno solo; tocarlo lo elige', (tester) async {
    final repo = await _abrir(tester, choferes: const [_gustavo, {'id': 8, 'name': 'LUIS ROJAS'}]);
    expect(find.byIcon(Icons.check), findsNothing);
    // Sin responsable no sale: el botón está apagado.
    await _marcar(tester);
    expect(repo.salidas, isEmpty);
    await tester.tap(find.text('Luis Rojas'));
    await tester.pumpAndSettle();
    await _marcar(tester);
    expect(repo.salidas.single.chofer, 8);
  });

  testWidgets('otra persona sin nombre no deja marcar en camino', (tester) async {
    await _abrir(tester, choferes: const []);
    final boton = find.widgetWithText(FilledButton, 'Marcar en camino');
    expect(tester.widget<FilledButton>(boton).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, 'JUAN PEREZ');
    await tester.pump();
    expect(tester.widget<FilledButton>(boton).onPressed, isNotNull);
  });

  testWidgets('el chofer se lo lleva él, sin pestañas', (tester) async {
    final repo = await _abrir(tester, esChofer: true);
    expect(find.text('Tú llevas este pedido'), findsOneWidget);
    expect(find.text('Otra persona'), findsNothing);
    await _marcar(tester);
    expect(repo.salidas.single, (chofer: null, repartidor: null, seguimiento: null));
  });

  testWidgets('si el servidor lo rechaza, la hoja sigue abierta con el motivo', (tester) async {
    final repo = await _abrir(tester);
    repo.falla = 'El pedido no está listo para salir';
    await _marcar(tester);
    expect(find.text('El pedido no está listo para salir'), findsOneWidget);
    expect(find.text('Iniciar traslado'), findsOneWidget);
  });

  for (final look in screenLooks) {
    testWidgets('se ve bien (${look.label})', (tester) async {
      await _abrir(tester, look: look, modalidad: 'agencia');
      // A 320 px las pestañas se achican y el medidor solo ve el borde suavizado de la letra.
      await expectLooksRight(tester, look, contrast: look.size.width >= 360);
    });
  }
}
