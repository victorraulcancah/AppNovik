import 'dart:convert';

import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/datasources/despacho_reporte_remote_datasource.dart';
import 'package:app_novik/data/models/despacho_reporte_model.dart';
import 'package:app_novik/domain/entities/despacho_inicio_entity.dart';
import 'package:app_novik/domain/entities/despacho_entity.dart' show EstadoIncidencia;
import 'package:app_novik/domain/entities/despacho_reporte_entity.dart';
import 'package:app_novik/domain/repositories/despacho_reporte_repository.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_inicio_view.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_inicio_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'support/screen_look.dart';

/// Forma de `GET /gestion-despachos/inicio`.
Map<String, dynamic> _json({
  String tipo = 'almacen',
  List<String> puestos = const ['almacen'],
  bool jefe = false,
  bool persona = false,
}) {
  Map<String, dynamic> trabajador(int id, String nombre, int pedidos) => {
    'id': id,
    'nombre': nombre,
    'pedidos': pedidos,
    'unidades': pedidos * 10,
    'bultos': pedidos * 2,
    'porDia': pedidos / 10,
    'minutos': 11,
    'rutas': 4,
  };
  return {
    'tipo': tipo,
    'puestos': puestos,
    'esJefe': jefe,
    'totales': {
      'pedidos': 1286,
      'unidades': 3420,
      'bultos': 612,
      'porDia': '19.1',
      'minutos': 11,
      'rutas': 38,
      if (tipo == 'reparto') 'exitosas': 98.8,
    },
    'incidencias': jefe
        ? {
            'total': 18,
            'motivos': [
              {'nombre': 'Error de preparación', 'cantidad': 8},
              {'nombre': 'Producto faltante', 'cantidad': 6},
              {'nombre': 'Producto dañado', 'cantidad': 4},
            ],
          }
        : null,
    'equipo': jefe && !persona
        ? [
            trabajador(1, 'Gustavo M.', 31),
            trabajador(2, 'Bruno M.', 24),
            trabajador(3, 'Luis R.', 18),
            trabajador(4, 'Ana P.', 0),
          ]
        : null,
    'actividad': [
      for (var i = 29; i >= 0; i--)
        {
          'fecha': DateTime(2026, 12, 17 - i).toIso8601String().substring(0, 10),
          'pedidos': (i * 7) % 23 + 3,
        },
    ],
  };
}

typedef _Consulta = ({DateTime desde, DateTime hasta, ParteDespacho? parte, int? personaId});

class _Repo implements DespachoReporteRepository {
  final bool jefe;
  final List<String> puestos;
  final consultas = <_Consulta>[];
  Failure? falla;

  _Repo({this.jefe = false, this.puestos = const ['almacen']});

  final incidencias = <({PeriodoMeses periodo, TipoProductividad? tipo, String? motivo})>[];

  @override
  Future<Either<Failure, IncidenciasReporte>> getIncidencias({
    required PeriodoMeses periodo,
    EstadoIncidencia? estado,
    String? motivo,
    TipoProductividad? tipo,
  }) async {
    incidencias.add((periodo: periodo, tipo: tipo, motivo: motivo));
    return Either.right(
      incidenciasReporteFromJson({
        'totales': {'total': 2, 'pendiente': 1, 'en_revision': 0, 'resuelta': 1},
        'motivos': [
          if (tipo != TipoProductividad.choferes) {'value': 'faltante', 'label': 'Faltante de mercadería', 'total': 2},
          if (tipo != TipoProductividad.auxiliares) {'value': 'cliente_ausente', 'label': 'Cliente ausente', 'total': 2},
        ],
        'listado': const [],
        'puedeResolver': true,
      }),
    );
  }

  @override
  Future<Either<Failure, InicioDespacho>> getInicio({
    required DateTime desde,
    required DateTime hasta,
    ParteDespacho? parte,
    int? personaId,
  }) async {
    consultas.add((desde: desde, hasta: hasta, parte: parte, personaId: personaId));
    if (falla case final f?) return Either.left(f);
    return Either.right(
      inicioDespachoFromJson(
        _json(tipo: parte?.key ?? puestos.first, puestos: puestos, jefe: jefe, persona: personaId != null),
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _alta = ScreenLook(scale: 1, size: Size(390, 1500));

Future<void> _abrir(WidgetTester tester, _Repo repo, {ScreenLook look = _alta}) async {
  await prepareLook(tester, look);
  await tester.pumpWidget(
    Provider<DespachoReporteRepository>.value(
      value: repo,
      child: lookApp(
        look,
        home: Scaffold(
          body: DespachoInicioView(jefe: repo.jefe, nombre: 'BRUNO MEZA'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final hoy = DateUtils.dateOnly(DateTime.now());
  final inicioMes = DateTime(hoy.year, hoy.month);

  group('datos', () {
    test('GET /gestion-despachos/inicio con los días, la parte y la persona', () async {
      late Uri pedida;
      final source = DespachoReporteRemoteDataSourceImpl(
        client: MockClient((r) async {
          pedida = r.url;
          return http.Response.bytes(
            utf8.encode(json.encode(_json(tipo: 'reparto', jefe: true, puestos: ['almacen', 'reparto']))),
            200,
          );
        }),
      );

      final d = await source.getInicio(
        'tok',
        desde: DateTime(2026, 12, 1),
        hasta: DateTime(2026, 12, 9),
        parte: ParteDespacho.reparto,
        personaId: 5,
      );

      expect(pedida.path, endsWith('/gestion-despachos/inicio'));
      expect(pedida.queryParameters, {
        'desde': '2026-12-01',
        'hasta': '2026-12-09',
        'tipo': 'reparto',
        'persona_id': '5',
      });
      expect(d.partes, ParteDespacho.values);
      expect(d.totales.porDia, 19.1);
      expect(d.totales.exitosas, 98.8);
      expect(d.totalIncidencias, 18);
      expect(d.equipo, hasLength(4));
      expect(d.actividad, hasLength(30));
      expect(d.actividad.last.fecha, DateTime(2026, 12, 17));
    });

    test('hoy, la semana desde el lunes y el mes; un mes pasado va entero', () {
      final jueves = DateTime(2026, 12, 17, 15);
      DateTimeRange r(PeriodoDespacho p) => p.rango(jueves);

      expect(r(const PeriodoDespacho(TramoDespacho.hoy)).start, DateTime(2026, 12, 17));
      expect(r(const PeriodoDespacho(TramoDespacho.semana)).start, DateTime(2026, 12, 14));
      expect(r(const PeriodoDespacho()).start, DateTime(2026, 12, 1));
      expect(r(const PeriodoDespacho()).end, DateTime(2026, 12, 17));
      final nov = r(PeriodoDespacho(TramoDespacho.mes, DateTime(2026, 11)));
      expect((nov.start, nov.end), (DateTime(2026, 11, 1), DateTime(2026, 11, 30)));
    });
  });

  testWidgets('el auxiliar ve lo que preparó, sin selector, incidencias ni equipo', (tester) async {
    final repo = _Repo();
    await _abrir(tester, repo);

    expect(repo.consultas.single, (desde: inicioMes, hasta: hoy, parte: null, personaId: null));
    expect(find.textContaining('Bruno!'), findsNWidgets(2));
    expect(find.text('Pedidos preparados'), findsOneWidget);
    expect(find.text('1,286'), findsOneWidget);
    for (final t in ['Unidades preparadas', 'Bultos embalados', 'Promedio diario', 'Tiempo promedio', '11 min']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.text('Reparto'), findsNothing);
    expect(find.text('Incidencias'), findsNothing);
    expect(find.text('Mi equipo'), findsNothing);
    expect(find.text('Pedidos preparados por día'), findsOneWidget);
  });

  testWidgets('con los dos puestos cambia entre Almacén y Reparto', (tester) async {
    final repo = _Repo(puestos: const ['almacen', 'reparto']);
    await _abrir(tester, repo);

    await tester.tap(find.text('Reparto'));
    await tester.pumpAndSettle();

    expect(repo.consultas.last.parte, ParteDespacho.reparto);
    for (final t in ['Pedidos entregados', 'Rutas completadas', 'Entregas exitosas', '98.8%']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.textContaining('compromiso y seguridad'), findsOneWidget);
  });

  testWidgets('Hoy y Semana piden sus días; si falla, se queda lo que se veía', (tester) async {
    final repo = _Repo();
    await _abrir(tester, repo);

    await tester.tap(find.text('Hoy'));
    await tester.pumpAndSettle();
    expect((repo.consultas.last.desde, repo.consultas.last.hasta), (hoy, hoy));

    repo.falla = const ServerFailure('Sin conexión');
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();
    expect(repo.consultas.last.desde.weekday, DateTime.monday);
    expect(find.text('1,286'), findsOneWidget);
    expect(find.text('Sin conexión'), findsOneWidget);
    expect(tester.widget<PeriodoDespachoBarra>(find.byType(PeriodoDespachoBarra)).periodo.tramo, TramoDespacho.hoy);
  });

  testWidgets('si la primera carga falla se puede reintentar', (tester) async {
    final repo = _Repo()..falla = const ServerFailure('Sin conexión');
    await _abrir(tester, repo);
    expect(find.text('Sin conexión'), findsOneWidget);

    repo.falla = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('1,286'), findsOneWidget);
  });

  testWidgets('la actividad muestra 7, 15 o 30 días', (tester) async {
    final semantica = tester.ensureSemantics();
    await _abrir(tester, _Repo());
    expect(find.text('17'), findsWidgets);

    await tester.tap(find.text('Últimos 7 días'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Últimos 30 días').last);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r'^\d+: \d+ pedidos$')), findsNWidgets(30));
    semantica.dispose();
  });

  testWidgets('el jefe ve el equipo, "Ver todos", busca y abre el detalle de un trabajador', (tester) async {
    final repo = _Repo(jefe: true, puestos: const ['almacen', 'reparto']);
    await _abrir(tester, repo);

    expect(find.text('Total de pedidos preparados'), findsOneWidget);
    expect(find.text('18 registradas'), findsOneWidget);
    expect(find.text('Top 3 · Auxiliares'), findsOneWidget);
    expect(find.text('3.1 pedidos/día'), findsOneWidget);
    expect(find.text('Ana P.'), findsNothing);
    expect(find.textContaining('Sigamos avanzando'), findsNothing);

    await tester.tap(find.text('Ver todos'));
    await tester.pumpAndSettle();
    expect(find.text('Productividad del personal'), findsOneWidget);
    expect(find.text('4 integrantes'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'bru');
    await tester.pumpAndSettle();
    expect(find.text('1 integrante'), findsOneWidget);

    await tester.tap(find.text('Bruno M.'));
    await tester.pumpAndSettle();
    expect(repo.consultas.last.personaId, 2);
    expect(find.text('Pedidos preparados'), findsOneWidget);
    expect(find.text('Incidencias'), findsOneWidget);
    expect(find.textContaining('individual'), findsNothing);
  });

  testWidgets('las incidencias llevan al reporte, con las de la parte que se está viendo', (tester) async {
    final repo = _Repo(jefe: true, puestos: const ['almacen', 'reparto']);
    await _abrir(tester, repo);

    await tester.tap(find.text('Producto faltante'));
    await tester.pumpAndSettle();
    expect(find.text('Reportes de despacho'), findsOneWidget);
    expect(repo.incidencias.single, (periodo: PeriodoMeses.esteMes(), tipo: TipoProductividad.auxiliares, motivo: null));

    // Al cambiar de parte se quita el motivo, que es de la otra.
    await tester.tap(find.text('Faltante de mercadería'));
    await tester.pumpAndSettle();
    expect(repo.incidencias.last.motivo, 'faltante');
    await tester.tap(find.text('Choferes'));
    await tester.pumpAndSettle();
    expect(repo.incidencias.last, (periodo: PeriodoMeses.esteMes(), tipo: TipoProductividad.choferes, motivo: null));
    expect(find.text('Cliente ausente'), findsOneWidget);
    await tester.tap(find.text('Todas'));
    await tester.pumpAndSettle();
    expect(repo.incidencias.last.tipo, isNull);

    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reparto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('18 registradas'));
    await tester.pumpAndSettle();
    expect(repo.incidencias.last.tipo, TipoProductividad.choferes);
    expect(tester.takeException(), isNull);
  });

  for (final look in screenLooks) {
    for (final jefe in [false, true]) {
      testWidgets('${jefe ? 'jefe' : 'auxiliar y chofer'} se ve bien: ${look.label}', (tester) async {
        final repo = _Repo(jefe: jefe, puestos: const ['almacen', 'reparto']);
        await _abrir(tester, repo, look: look.tall(2600));
        await expectLooksRight(tester, look);

        await tester.tap(find.text('Reparto').first);
        await tester.pumpAndSettle();
        await expectLooksRight(tester, look);

        if (!jefe) return;
        await tester.tap(find.text('18 registradas'));
        await tester.pumpAndSettle();
        await expectLooksRight(tester, look);
        await tester.tap(find.byTooltip('Volver'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ver todos'));
        await tester.pumpAndSettle();
        await expectLooksRight(tester, look);
        await tester.tap(find.text('Bruno M.'));
        await tester.pumpAndSettle();
        await expectLooksRight(tester, look);
      });
    }
  }
}
