import 'dart:async';

import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/despacho_model.dart';
import 'package:app_novik/domain/entities/despacho_entity.dart';
import 'package:app_novik/domain/repositories/despacho_repository.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_incidencia_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/screen_look.dart';

// Tocar un pedido en "Incidencia" dejaba la pantalla oscurecida y sin ventana: el esqueleto de carga (una lista) iba
// dentro del scroll del modal.

class _Repo implements DespachoRepository {
  final respuesta = Completer<Either<Failure, IncidenciasPedido>>();
  @override
  Future<Either<Failure, IncidenciasPedido>> getIncidencias({required int saleId}) => respuesta.future;
  final resueltas = <({int id, String solucion, String observacion})>[];
  @override
  Future<Either<Failure, String>> resolverIncidencia({
    required int id,
    required String solucionTipo,
    required String observacion,
    String? nuevoDocumento,
    bool? verificado,
    DateTime? fecha,
  }) async {
    resueltas.add((id: id, solucion: solucionTipo, observacion: observacion));
    return Either.right('Incidencia resuelta');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  testWidgets('las incidencias del pedido se abren con el esqueleto mientras cargan', (tester) async {
    const look = ScreenLook();
    prepareLook(tester, look);
    final repo = _Repo();
    await tester.pumpWidget(
      Provider<DespachoRepository>.value(
        value: repo,
        child: lookApp(
          look,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showIncidenciasPedido(context, saleId: 1, documento: 'V001-7676', puedeResolver: true),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.text('V001-7676'), findsOneWidget);

    repo.respuesta.complete(
      Either.right(
        incidenciasPedidoFromJson({
          'estado': 'incidencia',
          'incidencias': [
            {
              'id': 7,
              'codigo': 'INC-0007',
              'motivo': 'faltante',
              'motivo_texto': 'Faltante de mercadería',
              'etapa': 'preparando',
              'estado': 'pendiente',
              'despacho_estado': 'incidencia',
              'registrado_por': 'Gustavo M.',
              'fecha': '2026-12-05 15:05:00',
              'soluciones': [
                {'value': 'repuesto', 'label': 'Se completó el faltante', 'accion': 'continuar', 'accion_texto': 'Continúa'},
              ],
            },
          ],
        }),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Faltante de mercadería', findRichText: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Se completó el faltante'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Ya está completo');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Resolver incidencia'));
    await tester.pumpAndSettle();
    expect(repo.resueltas, [(id: 7, solucion: 'repuesto', observacion: 'Ya está completo')]);
    expect(tester.takeException(), isNull);
  });
}
