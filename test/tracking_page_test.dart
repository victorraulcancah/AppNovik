import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/tracking_model.dart';
import 'package:app_novik/domain/entities/company_entity.dart';
import 'package:app_novik/domain/entities/session_context_entity.dart';
import 'package:app_novik/domain/entities/tracking_entity.dart';
import 'package:app_novik/domain/entities/user_entity.dart';
import 'package:app_novik/domain/repositories/report_repository.dart';
import 'package:app_novik/domain/usecases/report_usecases.dart';
import 'package:app_novik/presentation/pages/tracking_page.dart';
import 'package:app_novik/presentation/providers/reports_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/screen_look.dart';

/// Lo que devuelve `/ventas/reporte-tracking`: los meses llegan como objeto `{"1": .., "12": ..}`.
Map<String, dynamic> _json(int anio) => {
      'anio': anio,
      'mes': 12,
      'anios_disponibles': [anio, anio - 1],
      'totales': {
        'meses': {
          for (var m = 1; m <= 12; m++) '$m': [823895, 767084, 519454, 1068247, 817563, 1124129, 944133,
              783347, 1049033, 869760, 1009015, 236001][m - 1],
        },
      },
      'filas': [
        {
          'vendedor_id': 3,
          'vendedor': 'FRANCIS BULNES',
          'meses': {for (var m = 1; m <= 12; m++) '$m': m * 1000.5},
        },
        {
          'vendedor_id': 5,
          'vendedor': 'YOSELIN MIRANDA',
          'documento': '10774829950',
          'meses': {for (var m = 1; m <= 12; m++) '$m': 500},
        },
      ],
    };

class _Repo implements ReportRepository {
  final List<({int anio, TrackingDimension dimension})> calls = [];

  @override
  Future<Either<Failure, TrackingReport>> getTracking({
    required int anio,
    required TrackingDimension dimension,
  }) async {
    calls.add((anio: anio, dimension: dimension));
    return Either.right(trackingFromJson(_json(anio), dimension));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ReportsProvider _provider(_Repo repo, {List<String> roles = const ['Ceo Empresa']}) => ReportsProvider(
      getSalesReportUseCase: GetSalesReportUseCase(repository: repo),
      exportSalesReportUseCase: ExportSalesReportUseCase(repository: repo),
      getCatalogsUseCase: GetReportCatalogsUseCase(repository: repo),
      getSaleUseCase: GetReportSaleUseCase(repository: repo),
      getTrackingUseCase: GetTrackingUseCase(repository: repo),
    )..syncSession(
        SessionContextEntity(
          user: const UserEntity(id: 9, name: 'Ana', usuario: 'ana'),
          company: CompanyEntity(id: 7, razonSocial: 'ACME', igv: 0.18, renta: 0.015),
          modules: const [],
          permissions: const {'reportes.index', 'reportes.ventas.index'},
          roles: roles,
          warehouses: const [],
        ),
      );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('trackingFromJson lee los 12 meses del total y de cada fila', () {
    final r = trackingFromJson(_json(2026), TrackingDimension.vendedor);
    expect(r.anio, 2026);
    expect(r.aniosDisponibles, [2026, 2025]);
    expect(r.meses.length, 12);
    expect(r.meses.first, 823895);
    expect(r.meses.last, 236001);
    expect(r.filas.map((f) => f.name), ['FRANCIS BULNES', 'YOSELIN MIRANDA']);
    expect(r.filas.first.id, '3');
    expect(r.filas.last.total, 6000);
  });

  test('el Jefe de Almacén no ve Tracking (es de importes)', () {
    expect(_provider(_Repo()).canSeeTracking, isTrue);
    expect(_provider(_Repo(), roles: const ['Jefe de almacén']).canSeeTracking, isFalse);
  });

  for (final look in screenLooks) {
    testWidgets('Tracking se dibuja completo: ${look.label}', (tester) async {
      await prepareLook(tester, look.tall(2000));
      final repo = _Repo();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: _provider(repo),
          child: lookApp(look, home: const TrackingPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(repo.calls.single.dimension, TrackingDimension.vendedor);
      expect(find.textContaining('VENTA ACUMULADA'), findsOneWidget);
      expect(find.text('Resultados por mes'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);
      // La tercera columna es lo acumulado mes a mes (enero + febrero en la segunda fila).
      expect(find.text('1,590,979'), findsOneWidget);
      // Las opciones de la gráfica en una sola línea, aun con letra grande.
      final alto = tester.getSize(find.text('Mensual')).height;
      expect(tester.getSize(find.text('Vs. promedio')).height, alto);

      // Las tres vistas de la gráfica.
      for (final vista in ['Mensual', 'Acumulado', 'Vs. promedio']) {
        // "Acumulado" también es el título de una columna de la tabla, que va más abajo.
        await tester.tap(find.text(vista).first);
        await tester.pumpAndSettle();
      }
      await expectLooksRight(tester, look, contrast: false);
    });
  }

  testWidgets('el filtro deja ver un solo ejecutivo y la X vuelve a todos', (tester) async {
    await prepareLook(tester, const ScreenLook().tall(2000));
    final repo = _Repo();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: _provider(repo),
        child: lookApp(const ScreenLook(), home: const TrackingPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Elegir ejecutivo'));
    await tester.pumpAndSettle();
    // También se busca por el RUC/DNI (los clientes lo traen).
    await tester.enterText(find.byType(TextField), '10774829950');
    await tester.pumpAndSettle();
    expect(find.text('FRANCIS BULNES'), findsNothing);
    expect(find.text('10774829950'), findsWidgets);
    await tester.tap(find.text('YOSELIN MIRANDA'));
    await tester.pumpAndSettle();

    // El chip con el nombre, y la tabla con los meses de ella (500 cada uno).
    expect(find.widgetWithText(InputChip, 'YOSELIN MIRANDA'), findsOneWidget);
    expect(find.text('500'), findsWidgets);

    await tester.tap(find.byTooltip('Ver todos'));
    await tester.pumpAndSettle();
    expect(find.byType(InputChip), findsNothing);
    // Elegir o quitar el filtro no vuelve a pedir el reporte: las filas ya vinieron.
    expect(repo.calls.length, 1);
  });
}
