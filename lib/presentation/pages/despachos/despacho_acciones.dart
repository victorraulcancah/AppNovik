import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/failures.dart';
import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/repositories/despacho_repository.dart';
import '../../components/components.dart';
import '../../providers/auth_provider.dart';
import '../../utils/success_snack.dart';
import '../receipt_page.dart';
import 'despacho_almacen_comun.dart' show nombrePropio;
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

/// "3:05 p. m.".
String horaDespacho(DateTime f) =>
    '${f.hour % 12 == 0 ? 12 : f.hour % 12}:${f.minute.toString().padLeft(2, '0')} ${f.hour < 12 ? 'a. m.' : 'p. m.'}';

/// "Documento anulado" (PDF del cliente del 14/12): cuándo y quién. Solo se cierra con "Entendido".
Future<void> showDocumentoAnulado(
  BuildContext context, {
  required String documento,
  required AnulacionDocumento anulacion,
  required EstadoDespacho estado,
}) {
  final enPreparacion = estado == EstadoDespacho.porPreparar || estado == EstadoDespacho.preparando;
  final fecha = anulacion.fecha;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      Widget dato(IconData icono, String nombre, String valor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icono, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Text(nombre, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                valor,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
      return PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: scheme.surfaceContainerLowest,
          insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.block, size: 40, color: scheme.error),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Documento anulado',
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            Text(
                              documento,
                              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    enPreparacion
                        ? 'No es posible continuar con la preparación de este documento.'
                        : 'No es posible continuar con el despacho de este documento.',
                  ),
                  const Divider(height: 24),
                  dato(
                    Icons.calendar_today_outlined,
                    'Fecha y hora',
                    fecha == null ? '—' : '${DateFormat('dd/MM/yy').format(fecha)} · ${horaDespacho(fecha)}',
                  ),
                  const Divider(height: 1),
                  dato(Icons.person_outline, 'Anulado por', anulacion.por ?? '—'),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Entendido'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Lo que ofrece el ⋮ de un pedido; el nombre de cada una es lo que devuelve [showAccionesPedido].
enum AccionPedido {
  verificar(Icons.fact_check_outlined, 'Verificación adicional'),
  incidencia(Icons.warning_amber_rounded, 'Registrar incidencia'),
  retroceder(Icons.undo, 'Volver a preparación'),
  regresar(Icons.undo, 'Regresar a Listo'),
  devolver(Icons.undo, 'Devolver para corrección'),
  cancelar(Icons.restart_alt, 'Cancelar');

  const AccionPedido(this.icono, this.texto);

  final IconData icono;
  final String texto;
}

/// El ⋮ de un pedido, en la lista y en la preparación: un panel desde abajo (diseño del cliente; desde el 13/12, igual
/// en todos los estados) con el pedido arriba, las acciones con su ícono y, con [ruta], Waze y Google Maps en
/// "Navegación". Devuelve el nombre de la [AccionPedido] elegida, `waze`, `maps` o `null`.
Future<String?> showAccionesPedido(
  BuildContext context, {
  required String documento,
  String? cliente,
  required List<AccionPedido> acciones,
  bool ruta = false,
}) => showModalBottomSheet<String>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    void elegir(String key) => Navigator.of(context).pop(key);

    Widget accion(AccionPedido a) {
      final (color, fondo, texto) = switch (a) {
        AccionPedido.verificar => (
          const Color(0xFF0284C7),
          dark ? const Color(0x330284C7) : const Color(0xFFE0F2FE),
          null,
        ),
        AccionPedido.incidencia => (
          const Color(0xFFD97706),
          dark ? const Color(0x33D97706) : const Color(0xFFFFF7ED),
          null,
        ),
        AccionPedido.devolver => (
          const Color(0xFFEA580C),
          dark ? const Color(0x33EA580C) : const Color(0xFFFFF7ED),
          const Color(0xFFEA580C),
        ),
        AccionPedido.cancelar => (scheme.error, scheme.errorContainer, scheme.error),
        _ => (scheme.onSurfaceVariant, scheme.surfaceContainerHigh, null),
      };
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => elegir(a.name),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
                child: Icon(a.icono, size: 22, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  a.texto,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: texto),
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      );
    }

    Widget navegar(String key, String imagen, String texto) => Expanded(
      child: Material(
        color: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => elegir(key),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(imagen, width: 44, height: 44, filterQuality: FilterQuality.medium),
                ),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(texto, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // El pedido y, a su lado, la ✕ (diseño del cliente).
          Row(
            children: [
              Flexible(
                child: Text(documento, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Cerrar panel',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          if (cliente != null)
            Text(
              nombrePropio(cliente),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          const Divider(height: 24),
          for (final a in acciones) ...[
            // Cancelar borra lo avanzado: va aparte.
            if (a == AccionPedido.cancelar && acciones.length > 1) const Divider(height: 16),
            accion(a),
          ],
          if (ruta) ...[
            if (acciones.isNotEmpty) const Divider(height: 24),
            Text('Navegación', style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            Row(
              children: [
                navegar('waze', 'assets/images/waze.png', 'Waze'),
                const SizedBox(width: 12),
                navegar('maps', 'assets/images/google_maps.png', 'Google Maps'),
              ],
            ),
          ],
        ],
      ),
    );
  },
);
