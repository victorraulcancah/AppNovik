import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../domain/entities/despacho_almacen_entity.dart';
import '../../../domain/repositories/despacho_almacen_repository.dart';
import '../../components/components.dart';
import 'despacho_almacen_comun.dart';
import 'despacho_tema.dart';

// "Detalle de despacho" de un pedido ya embalado (Listo, En camino y Entregado), con el diseño del video del cliente
// del 07/12: el embalaje, quién lo lleva y las filas de productos, guía, etiquetas y seguimiento. La tarjeta del
// envío, arriba, es la misma del paso 2.

const _azul = Color(0xFF2563EB);

Color _azulDe(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF93C5FD) : _azul;

/// Llama al teléfono de quien recibe.
Future<void> llamarDespacho(BuildContext context, String numero) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri(scheme: 'tel', path: numero.replaceAll(' ', '')));
  } on PlatformException {
    ok = false;
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo abrir el teléfono')));
  }
}

/// Un ícono, una etiqueta gris y el dato en grande o en negrita.
Widget _dato(BuildContext context, IconData icono, String etiqueta, String valor, {bool grande = false}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  return Row(
    children: [
      Icon(icono, size: 22, color: scheme.onSurfaceVariant),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(etiqueta, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            // En una línea: en un teléfono angosto se achica.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                valor,
                maxLines: 1,
                style: (grande ? theme.textTheme.headlineSmall : theme.textTheme.bodyLarge)?.copyWith(
                  fontWeight: grande ? FontWeight.w800 : FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// "Información de embalaje": bultos y peso total. En Listo se pueden corregir con "Editar".
class DespachoEmbalajeInfo extends StatelessWidget {
  final DespachoEmbalaje d;
  final VoidCallback? onEditar;
  const DespachoEmbalajeInfo({super.key, required this.d, this.onEditar});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 40,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Información de embalaje',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (onEditar != null)
                TextButton.icon(
                  onPressed: onEditar,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: _dato(context, Icons.inventory_2_outlined, 'Bultos', '${d.bultos ?? '—'}', grande: true),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _dato(
                context,
                Icons.scale_outlined,
                'Peso total',
                d.peso > 0 ? despachoKg(d.peso) : '—',
                grande: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// "Chofer responsable" y "Hora de salida" del pedido que ya salió.
class DespachoSalidaInfo extends StatelessWidget {
  final DespachoEmbalaje d;
  const DespachoSalidaInfo({super.key, required this.d});

  @override
  Widget build(BuildContext context) {
    final salida = d.enCaminoAt;
    final quien = d.responsable;
    return Row(
      children: [
        Expanded(
          child: _dato(
            context,
            Icons.local_shipping_outlined,
            'Chofer responsable',
            quien == null ? '—' : nombrePropio(quien),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _dato(
            context,
            Icons.schedule,
            'Hora de salida',
            salida == null ? '—' : '${DateFormat('dd/MM/yy').format(salida)} · ${despachoHora(salida)}',
          ),
        ),
      ],
    );
  }
}

/// Una fila del detalle: ícono, título (con una línea gris debajo, si hay) y algo a la derecha.
class DespachoFilaDetalle extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String? subtitulo;
  final Widget trailing;
  final VoidCallback? onTap;

  const DespachoFilaDetalle({
    super.key,
    required this.icono,
    required this.titulo,
    this.subtitulo,
    required this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            Icon(icono, size: 22, color: scheme.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(titulo, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  if (subtitulo != null)
                    Text(subtitulo!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
  }
}

/// El botón azul de lo que toca ("Marcar en camino", "Marcar entregado"), fijo abajo.
class DespachoBotonSalida extends StatelessWidget {
  final String texto;
  final VoidCallback? onPressed;

  /// Mientras se envía: sin poder tocarlo y con la rueda.
  final bool cargando;
  const DespachoBotonSalida({super.key, required this.texto, required this.onPressed, this.cargando = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: despachoAzulBoton,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: cargando ? null : onPressed,
            child: cargando
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // En una línea: en un teléfono angosto se achica.
                      Flexible(
                        child: FittedBox(fit: BoxFit.scaleDown, child: Text(texto, maxLines: 1)),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward, size: 18),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// "Editar" del embalaje de un pedido Listo: los bultos y el peso. Devuelve `true` si se guardó.
Future<bool> showEditarEmbalaje(BuildContext context, {required DespachoEmbalaje embalaje}) async {
  final repo = context.read<DespachoAlmacenRepository>();
  final numero = NumberFormat('0.##', 'en_US');
  final bultos = TextEditingController(text: embalaje.bultos?.toString() ?? '');
  final peso = TextEditingController(text: embalaje.peso > 0 ? numero.format(embalaje.peso) : '');
  final error = ValueNotifier<String?>(null);

  final ok = await showAppModal(
    context,
    title: 'Editar embalaje',
    subtitle: embalaje.codigo ?? embalaje.documento,
    icon: Icons.inventory_2_outlined,
    primaryLabel: 'Guardar',
    error: error,
    onPrimary: () async {
      error.value = null;
      final n = int.tryParse(bultos.text.trim());
      if (n == null || n < 1) {
        error.value = 'Escribe la cantidad de bultos';
        throw StateError('bultos');
      }
      // Sin peso, o con el calculado sin tocarlo, vale el calculado.
      final escrito = double.tryParse(peso.text.trim());
      final manual = escrito != null && (embalaje.pesoManual || escrito != embalaje.pesoCalculado);
      final r = await repo.guardarEmbalaje(
        embalaje.saleId,
        bultos: n,
        peso: manual ? escrito : null,
        conGuia: embalaje.conGuia,
      );
      if (r.isLeft) {
        error.value = r.left.message;
        throw StateError(r.left.message);
      }
    },
    child: AppDisposer(
      onDispose: [bultos.dispose, peso.dispose, error.dispose],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('bultos'),
            controller: bultos,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            decoration: const InputDecoration(
              labelText: 'Cantidad de bultos',
              prefixIcon: Icon(Icons.inventory_2_outlined),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('peso'),
            controller: peso,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,5}(\.\d{0,2})?'))],
            decoration: InputDecoration(
              labelText: 'Peso total (kg)',
              prefixIcon: const Icon(Icons.scale_outlined),
              helperText: embalaje.pesoCalculado > 0
                  ? 'Vacío usa el calculado: ${despachoKg(embalaje.pesoCalculado)}'
                  : 'Peso no registrado en los productos',
            ),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}

/// El enlace azul de una fila ("Ver etiquetas", "Ver PDF").
class DespachoEnlace extends StatelessWidget {
  final String texto;
  final VoidCallback? onPressed;
  const DespachoEnlace(this.texto, {super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(foregroundColor: _azulDe(context), padding: const EdgeInsets.symmetric(horizontal: 4)),
    onPressed: onPressed,
    child: Text(texto),
  );
}
