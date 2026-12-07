import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/failures.dart';
import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/repositories/despacho_repository.dart';
import '../../components/components.dart';
import '../../providers/auth_provider.dart';
import '../../utils/success_snack.dart';
import '../receipt_page.dart';
import 'despacho_incidencia_sheet.dart' show DespachoCampoTexto;

/// Abre el documento de la venta (nota de venta, factura o boleta) como en Documentos. El servidor decide quién puede:
/// no el chofer, el auxiliar ni el jefe de almacén.
Future<void> abrirDocumentoDespacho(BuildContext context, {required int saleId}) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final auth = context.read<AuthProvider>();
  final result = await context.read<DespachoRepository>().getDocumento(saleId: saleId);
  if (!context.mounted) return;
  if (result.isLeft) {
    if (result.left is AuthenticationFailure) auth.checkAuthStatus();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(result.left.message)));
    return;
  }
  await navigator.push(MaterialPageRoute<void>(builder: (_) => ReceiptPage(document: result.right)));
}

/// Un pedido en camino que no se pudo entregar vuelve a Listo para salir de nuevo, con otro chofer o el mismo. Lo
/// verificado y el embalaje se mantienen. Devuelve `true` si regresó.
Future<bool> showRegresarListo(BuildContext context, {required int saleId, required String documento}) async {
  final repo = context.read<DespachoRepository>();
  final motivo = TextEditingController();
  final error = ValueNotifier<String?>(null);
  final formKey = GlobalKey<FormState>();
  final result = await showAppModal(
    context,
    title: 'Regresar a Listo',
    subtitle: documento,
    icon: Icons.undo,
    tone: AppModalTone.warning,
    primaryLabel: 'Regresar a Listo',
    formKey: formKey,
    error: error,
    onPrimary: () async {
      error.value = null;
      final r = await repo.regresarListo(saleId: saleId, motivo: motivo.text);
      if (r.isLeft) {
        error.value = r.left.message;
        throw Exception(r.left.message);
      }
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'El pedido vuelve a Listo para salir de nuevo, con otro chofer o el mismo. Lo verificado y el embalaje se '
          'mantienen.',
        ),
        const SizedBox(height: 16),
        DespachoCampoTexto(
          controller: motivo,
          label: 'Motivo',
          hint: 'Ej.: el cliente no estaba, dirección errada',
          maxLines: 3,
          maxLength: 200,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el motivo' : null,
        ),
      ],
    ),
  );
  motivo.dispose();
  error.dispose();
  if (result == true && context.mounted) showSuccessSnack(context, 'El pedido regresó a Listo');
  return result == true;
}

/// Almacén devuelve un pedido por preparar al vendedor para que corrija la Información de despacho y lo confirme de
/// nuevo; queda registrado como incidencia. Devuelve `true` si se devolvió.
Future<bool> showDevolverCorreccion(BuildContext context, {required int saleId, required String documento}) async {
  final repo = context.read<DespachoRepository>();
  final comentario = TextEditingController();
  final error = ValueNotifier<String?>(null);
  final formKey = GlobalKey<FormState>();
  final result = await showAppModal(
    context,
    title: 'Devolver para corrección',
    subtitle: documento,
    icon: Icons.reply,
    tone: AppModalTone.warning,
    primaryLabel: 'Devolver al vendedor',
    formKey: formKey,
    error: error,
    onPrimary: () async {
      error.value = null;
      final r = await repo.devolverParaCorreccion(saleId: saleId, comentario: comentario.text);
      if (r.isLeft) {
        error.value = r.left.message;
        throw Exception(r.left.message);
      }
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'El pedido vuelve a Por confirmar para que el vendedor corrija la información de despacho y lo confirme de '
          'nuevo. Queda registrado como incidencia.',
        ),
        const SizedBox(height: 16),
        DespachoCampoTexto(
          controller: comentario,
          label: '¿Qué hay que corregir?',
          hint: 'Ej.: el cliente ya no recoge en tienda, ahora es delivery a Miraflores',
          maxLines: 3,
          maxLength: 300,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe qué hay que corregir' : null,
        ),
      ],
    ),
  );
  comentario.dispose();
  error.dispose();
  if (result == true && context.mounted) showSuccessSnack(context, 'Pedido devuelto al vendedor para corrección');
  return result == true;
}

/// Abre la dirección del delivery en Waze (navegando) o en Google Maps (cómo llegar). En el celular los enlaces
/// abren la app si está instalada; si no, la web.
Future<void> abrirRutaDespacho(BuildContext context, RutaDespacho ruta, {required bool waze}) async {
  final destino = Uri.encodeQueryComponent(ruta.texto);
  final uri = waze
      ? Uri.parse('https://waze.com/ul?q=$destino&navigate=yes')
      : Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$destino');
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('No se pudo abrir ${waze ? 'Waze' : 'Google Maps'}')));
  }
}
