import 'dart:convert';
import 'dart:typed_data';

import 'package:app_novik/core/errors/failures.dart';
import 'package:app_novik/core/utils/either.dart';
import 'package:app_novik/data/models/despacho_almacen_model.dart';
import 'package:app_novik/domain/entities/despacho_almacen_entity.dart';
import 'package:app_novik/domain/repositories/despacho_almacen_repository.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_comprobante.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_embalaje_view.dart';
import 'package:app_novik/presentation/pages/despachos/despacho_incidencia_productos.dart';
import 'package:app_novik/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';

class _Repo implements DespachoAlmacenRepository {
  final String estado;
  final String modalidad;
  final bool tieneComprobante;
  final bool tieneConstancia;
  final bool puedeCambiarComprobante;
  _Repo({
    this.estado = 'en_camino',
    this.modalidad = 'agencia',
    this.tieneComprobante = false,
    this.tieneConstancia = false,
    this.puedeCambiarComprobante = false,
  });

  final cambiados = <String>[];

  @override
  Future<Either<Failure, String?>> cambiarComprobante(int saleId, String comprobante) async {
    cambiados.add(comprobante);
    return Either.right('Comprobante cambiado');
  }

  final entregas = <DespachoEntrega>[];
  final guardados = <({int? bultos, double? peso})>[];

  @override
  Future<Either<Failure, DespachoEmbalaje>> getEmbalaje(int saleId) async => Either.right(
    despachoEmbalajeFromJson({
      'documento': 'V001-7359',
      'codigo': 'D001-0010',
      'estado': estado,
      'paso': 2,
      'detalle': {
        'modalidad': modalidad,
        'receptor': 'CASTILLO GONZALES DANY DAVID',
        'documento': '10182228511',
        'telefono': '999 000 000',
        'agencia': 'FLORES SAC',
        'sucursal': 'SEDE PIURA',
        'destino': 'PIURA, PIURA, PIURA',
        'pagoFlete': 'destino',
        'entregaAgencia': 'recojo',
        'direccion': 'AV. LOS OLIVOS 123',
      },
      'unidades': 99,
      'verificadas': 99,
      'bultos': 2,
      'peso': 100,
      'pesoCalculado': 100,
      'responsable': 'Gustavo M.',
      'enCaminoAt': '2026-12-07 01:24:00',
      'tieneComprobante': tieneComprobante,
      'tieneConstancia': tieneConstancia,
      'puedeCambiarComprobante': puedeCambiarComprobante,
      'cambiarComprobanteHasta': puedeCambiarComprobante ? '2026-12-17T17:04:00.000000Z' : null,
      'puedePreparar': estado == 'listo',
      'puedeRepartir': true,
      'historial': [
        {'titulo': 'Despacho confirmado', 'estado': 'por_preparar', 'fecha': '2026-12-03 12:23:00'},
      ],
    }, saleId: saleId),
  );

  @override
  Future<Either<Failure, String?>> entregado(int saleId, DespachoEntrega entrega) async {
    entregas.add(entrega);
    return Either.right('Pedido entregado');
  }

  @override
  Future<Either<Failure, String?>> guardarEmbalaje(int saleId, {int? bultos, int? incluidoEnId, double? peso, required bool conGuia}) async {
    guardados.add((bultos: bultos, peso: peso));
    return Either.right(null);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<_Repo> _pantalla(WidgetTester tester, _Repo repo, {Size size = const Size(390, 1200)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Provider<DespachoAlmacenRepository>.value(
      value: repo,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: DespachoEmbalajeView(saleId: 1, onCambio: () {}, onGuardado: () {}, onVerProductos: () {}, onCerrar: () {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('en camino por agencia: el detalle del diseño del cliente', (tester) async {
    await _pantalla(tester, _Repo());
    for (final texto in [
      'Envío a agencia',
      'En camino',
      'CASTILLO GONZALES DANY DAVID',
      '10182228511',
      '999 000 000',
      'FLORES SAC',
      'SEDE PIURA',
      'Pago en destino',
      'Recojo en agencia',
      'Dirección de la agencia en Lima',
      'Pendiente de registrar',
      'Información de embalaje',
      '100 kg',
      'Gustavo M.',
      '07/12/26 · 1:24 am',
      '99/99 und.',
      'Sin guía',
      '2 etiquetas',
      'Marcar entregado',
    ]) {
      expect(find.text(texto), findsOneWidget, reason: texto);
    }
    // Ya salió: el embalaje no se edita.
    expect(find.text('Editar'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en un teléfono angosto no se desborda', (tester) async {
    await _pantalla(tester, _Repo(), size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('por agencia no se entrega sin el comprobante escaneado', (tester) async {
    final antesFoto = elegirFotoEvidencia;
    final antesPdf = convertirComprobante;
    final antesGiro = girarComprobante;
    final giros = <int>[];
    elegirFotoEvidencia = (_) async => Uint8List.fromList([1, 2, 3]);
    convertirComprobante = (_) async => Uint8List.fromList(utf8.encode('%PDF-1.4'));
    girarComprobante = (_, giro) async {
      giros.add(giro);
      return img.encodePng(img.Image(width: 4, height: 8));
    };
    addTearDown(() {
      elegirFotoEvidencia = antesFoto;
      convertirComprobante = antesPdf;
      girarComprobante = antesGiro;
    });

    final repo = await _pantalla(tester, _Repo());
    await tester.tap(find.text('Marcar entregado'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar entrega'), findsOneWidget);
    expect(find.text('2 bultos · 100 kg'), findsOneWidget);
    expect(find.text('Conversión automática a PDF'), findsOneWidget);
    expect(find.text('Recibido por'), findsNothing);

    final boton = find.widgetWithText(FilledButton, 'Marcar entregado').last;
    expect(tester.widget<FilledButton>(boton).onPressed, isNull);

    await tester.tap(find.text('Escanear comprobante'));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante listo'), findsOneWidget);
    // Se ve la foto antes de guardar y se puede girar (pedido del cliente, 17/12).
    expect(find.byKey(const Key('comprobante-vista')), findsOneWidget);
    await tester.tap(find.byKey(const Key('girar-comprobante')));
    await tester.pumpAndSettle();
    expect(giros, [0, 1]);

    await tester.tap(boton);
    await tester.pumpAndSettle();
    expect(repo.entregas.single.comprobante, 'data:application/pdf;base64,${base64Encode(utf8.encode('%PDF-1.4'))}');
    expect(despachoEntregaToJson(repo.entregas.single)['recibido_por'], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('entregado por agencia: el comprobante está dentro del seguimiento, sin recuadro de firma', (tester) async {
    await _pantalla(tester, _Repo(estado: 'entregado', tieneComprobante: true));
    expect(find.text('Comprobante de agencia'), findsNothing);
    expect(find.text('Firma de quien recibió'), findsNothing);
    expect(find.text('Marcar entregado'), findsNothing);

    await tester.tap(find.text('Seguimiento'));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante de agencia'), findsOneWidget);
    expect(find.text('Ver PDF'), findsOneWidget);
  });

  testWidgets('entregado por agencia hace poco: el comprobante se puede cambiar', (tester) async {
    final antesFoto = elegirFotoEvidencia;
    final antesPdf = convertirComprobante;
    final antesGiro = girarComprobante;
    elegirFotoEvidencia = (_) async => Uint8List.fromList([1, 2, 3]);
    convertirComprobante = (_) async => Uint8List.fromList(utf8.encode('%PDF-1.4'));
    girarComprobante = (_, _) async => img.encodePng(img.Image(width: 4, height: 8));
    addTearDown(() {
      elegirFotoEvidencia = antesFoto;
      convertirComprobante = antesPdf;
      girarComprobante = antesGiro;
    });

    final repo = await _pantalla(
      tester,
      _Repo(estado: 'entregado', tieneComprobante: true, puedeCambiarComprobante: true),
    );
    await tester.tap(find.text('Seguimiento'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar comprobante'), findsOneWidget);
    await tester.ensureVisible(find.text('Cambiar'));
    await tester.tap(find.text('Cambiar'));
    await tester.pumpAndSettle();

    final guardar = find.widgetWithText(FilledButton, 'Guardar').last;
    expect(tester.widget<FilledButton>(guardar).onPressed, isNull);
    await tester.tap(find.text('Escanear comprobante'));
    await tester.pumpAndSettle();
    await tester.tap(guardar);
    await tester.pumpAndSettle();
    expect(repo.cambiados.single, 'data:application/pdf;base64,${base64Encode(utf8.encode('%PDF-1.4'))}');
    expect(tester.takeException(), isNull);
  });

  testWidgets('pasados los 5 minutos ya no se cambia el comprobante', (tester) async {
    await _pantalla(tester, _Repo(estado: 'entregado', tieneComprobante: true));
    await tester.tap(find.text('Seguimiento'));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante de agencia'), findsOneWidget);
    expect(find.text('Cambiar comprobante'), findsNothing);
  });

  testWidgets('delivery entregado: la constancia de entrega está dentro del seguimiento', (tester) async {
    await _pantalla(tester, _Repo(estado: 'entregado', modalidad: 'delivery', tieneConstancia: true));
    expect(find.text('Constancia de entrega'), findsNothing);

    await tester.tap(find.text('Seguimiento'));
    await tester.pumpAndSettle();
    expect(find.text('Constancia de entrega'), findsOneWidget);
    expect(find.text('Comprobante de agencia'), findsNothing);
    expect(find.text('Ver PDF'), findsOneWidget);
  });

  testWidgets('delivery entrega como antes: quién recibe y la firma', (tester) async {
    await _pantalla(tester, _Repo(modalidad: 'delivery'));
    await tester.tap(find.text('Marcar entregado'));
    await tester.pumpAndSettle();
    expect(find.text('Recibido por'), findsOneWidget);
    expect(find.text('Firma de quien recibe (opcional)'), findsOneWidget);
    expect(find.text('Escanear comprobante'), findsNothing);
  });

  testWidgets('listo: mismo formato, sin chofer todavía y con el embalaje editable', (tester) async {
    final repo = await _pantalla(tester, _Repo(estado: 'listo'));
    expect(find.text('Marcar en camino'), findsOneWidget);
    expect(find.text('Chofer responsable'), findsNothing);

    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bultos')), '5');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    // El peso calculado sin tocar sigue siendo el calculado.
    expect(repo.guardados.single, (bultos: 5, peso: null));
    expect(tester.takeException(), isNull);
  });

  // Confirmado por el cliente (10/12): todos van primero En camino, también el retiro en tienda.
  testWidgets('retiro listo sale primero En camino: no se entrega directo', (tester) async {
    await _pantalla(tester, _Repo(estado: 'listo', modalidad: 'tienda'));
    expect(find.text('Marcar en camino'), findsOneWidget);
    expect(find.text('Marcar entregado'), findsNothing);
  });

  testWidgets('retiro en camino: se puede entregar y se ve quién lo lleva', (tester) async {
    await _pantalla(tester, _Repo(modalidad: 'tienda'));
    expect(find.text('Marcar entregado'), findsOneWidget);
    expect(find.text('Chofer responsable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('el comprobante queda como un PDF liviano y en sus colores', () async {
    final foto = img.Image(width: 3000, height: 2000);
    img.fill(foto, color: img.ColorRgb8(220, 40, 40));
    final pdf = await comprobanteAPdf(img.encodeJpg(foto, quality: 90));
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(pdf.length, lessThan(150 * 1024));

    // La foto que quedó dentro del PDF sigue siendo roja (antes salía en grises).
    final inicio = List.generate(pdf.length - 1, (i) => i).firstWhere((i) => pdf[i] == 0xFF && pdf[i + 1] == 0xD8);
    final punto = img.decodeJpg(pdf.sublist(inicio))!.getPixel(10, 10);
    expect(punto.r, greaterThan(180));
    expect(punto.g, lessThan(90));
  });
}
