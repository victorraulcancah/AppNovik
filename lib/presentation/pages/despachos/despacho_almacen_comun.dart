import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../domain/entities/despacho_almacen_entity.dart';
import '../../../domain/entities/despacho_entity.dart';
import '../../widgets/product_image.dart';
import '../../widgets/product_image_viewer.dart';
import 'despacho_tema.dart';

// Piezas comunes de la preparación, el embalaje y la entrega de un pedido (pantalla del "ojito" de la web).

/// Verde de "verificado" y "entregado"; en oscuro, más claro para que se lea sobre el fondo.
Color despachoVerde(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);

/// El azul de "en preparación" de los diseños del cliente.
Color despachoAzul(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF93C5FD) : despachoAzulBoton;

/// El color de cada verificación ("Identificación por colores", diseño del cliente del 16/12): la primera verde, la
/// segunda azul, la tercera morada.
Color despachoColorVerificacion(BuildContext context, int numero) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (numero) {
    1 => despachoVerde(context),
    2 => dark ? const Color(0xFF60A5FA) : const Color(0xFF3B7DDD),
    3 => dark ? const Color(0xFFA78BFA) : const Color(0xFF8B5CD0),
    _ => dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
  };
}

/// El check de una verificación ya hecha: aro y visto de su color sobre un fondo suave (diseño del cliente, 16/12).
class DespachoCheck extends StatelessWidget {
  final Color color;
  final String etiqueta;
  const DespachoCheck({super.key, required this.color, required this.etiqueta});

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color.withValues(alpha: 0.10),
      border: Border.all(color: color, width: 1.8),
    ),
    child: Icon(Icons.check, size: 16, color: color, semanticLabel: etiqueta),
  );
}

/// El color de un estado, ajustado para leerse como texto en claro y en oscuro.
Color despachoTextoDe(BuildContext context, Color base) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return HSLColor.fromColor(base).withLightness(dark ? 0.72 : 0.32).toColor();
}

/// "MARIA DEL PILAR QUISPE" → "Maria del Pilar Quispe" (diseños del cliente). Las siglas ("SAC", "E.I.R.L.", "R.")
/// quedan igual, y lo que ya viene con minúsculas se respeta.
String nombrePropio(String nombre) {
  final texto = nombre.trim();
  if (texto != texto.toUpperCase()) return texto;
  const enlaces = {'DE', 'DEL', 'LA', 'LAS', 'LOS', 'Y', 'E'};
  const siglas = {'SA', 'SAC', 'SRL', 'EIRL', 'SAA'};
  final partes = texto.split(RegExp(r'\s+'));
  return [
    for (var i = 0; i < partes.length; i++)
      if (partes[i].contains('.') || siglas.contains(partes[i]))
        partes[i]
      else if (i > 0 && enlaces.contains(partes[i]))
        partes[i].toLowerCase()
      else
        partes[i].characters.take(1).toString() + partes[i].characters.skip(1).toString().toLowerCase(),
  ].join(' ');
}

/// "03/12 3:05 pm".
String despachoDiaHora(DateTime d) => DateFormat('dd/MM h:mm a').format(d).toLowerCase();

/// "3:05 pm".
String despachoHora(DateTime d) => DateFormat('h:mm a').format(d).toLowerCase();

/// Kilos con hasta dos decimales ("12.5 kg").
String despachoKg(double n) => '${NumberFormat('#,##0.##', 'en_US').format(n)} kg';

/// El estado del despacho como píldora (pedido del cliente, igual que en la lista): borde y texto del color del
/// estado sobre un fondo suave del mismo color.
class DespachoEstadoPill extends StatelessWidget {
  final EstadoDespacho estado;
  const DespachoEstadoPill({super.key, required this.estado});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: estado.color.withValues(alpha: dark ? 0.18 : 0.08),
        border: Border.all(color: estado.color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        estado.etiqueta,
        style: TextStyle(color: despachoTextoDe(context, estado.color), fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Las indicaciones de despacho del vendedor en la preparación (videos del cliente del 10/12): antes solo salían en
/// el embalaje. Un botón al lado de la modalidad, con 1 (ámbar) o 0 (gris), que las abre en una ventana.
class DespachoIndicaciones extends StatelessWidget {
  final String? texto;

  /// Quien las dejó, en la ventana ("George B.").
  final String? vendedor;
  const DespachoIndicaciones({super.key, required this.texto, this.vendedor});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    const ambar = Color(0xFFF59E0B);
    final hay = texto != null && texto!.trim().isNotEmpty;
    final color = hay ? (dark ? const Color(0xFFFCD34D) : const Color(0xFFB45309)) : scheme.onSurfaceVariant;
    return Tooltip(
      message: 'Indicaciones de despacho',
      child: Material(
        color: hay
            ? (dark ? ambar.withValues(alpha: 0.18) : const Color(0xFFFEF3C7))
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _abrir(context, hay),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.chat_outlined, size: 18, color: color),
                const SizedBox(width: 6),
                Text(
                  hay ? '1' : '0',
                  style: theme.textTheme.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// La ventana compacta del diseño del cliente (11/12): el ícono con el título y "Mensaje del vendedor", la ✕, el
  /// mensaje en un recuadro gris (en minúsculas con su mayúscula inicial, no en las mayúsculas en que se guarda) y, abajo,
  /// quién lo dejó y "Entendido".
  void _abrir(BuildContext context, bool hay) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final scheme = theme.colorScheme;
        final dark = theme.brightness == Brightness.dark;
        const ambar = Color(0xFFF59E0B);
        final gris = scheme.onSurfaceVariant;
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: dark ? ambar.withValues(alpha: 0.18) : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.chat_outlined,
                          size: 20,
                          color: dark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Indicaciones de despacho',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text('Mensaje del vendedor', style: theme.textTheme.bodySmall?.copyWith(color: gris)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar indicaciones',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest.withValues(alpha: dark ? 0.5 : 0.6),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: SingleChildScrollView(
                          child: Text(
                            hay ? oracionDespacho(texto!) : 'El vendedor no dejó indicaciones para este despacho.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.35,
                              color: hay ? null : gris,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.only(right: 8, left: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            vendedor ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(color: gris),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Entendido')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// El texto que el vendedor dejó, que el servidor guarda todo en mayúsculas, como oración: en minúsculas y con la
/// mayúscula al empezar y después de cada punto. Si ya trae minúsculas, se deja como está.
String oracionDespacho(String texto) {
  final t = texto.trim();
  if (t != t.toUpperCase()) return t;
  final b = StringBuffer();
  var inicio = true;
  for (final c in t.toLowerCase().characters) {
    b.write(inicio && c.trim().isNotEmpty ? c.toUpperCase() : c);
    if (c.trim().isNotEmpty) inicio = c == '.' || c == '!' || c == '?';
  }
  return b.toString();
}

/// Aviso de preparación detenida (pedido del cliente, video del 04/12): con incidencias sin resolver el pedido no
/// sigue; se resuelven desde "Incidencias" de la lista.
class DespachoAvisoDetenido extends StatelessWidget {
  final int abiertas;
  const DespachoAvisoDetenido({super.key, required this.abiertas});

  @override
  Widget build(BuildContext context) {
    if (abiertas <= 0) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    const ambar = Color(0xFFF59E0B);
    final texto = dark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);
    final una = abiertas == 1;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: dark ? ambar.withValues(alpha: 0.14) : const Color(0xFFFFFBEB),
        border: Border.all(color: dark ? ambar.withValues(alpha: 0.4) : const Color(0xFFFDE68A)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: ambar, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(color: texto, fontSize: 13),
                children: [
                  const TextSpan(
                    text: 'Preparación detenida: ',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text:
                        '$abiertas incidencia${una ? '' : 's'} abierta${una ? '' : 's'}. Sigue cuando se '
                        'resuelva${una ? '' : 'n'} desde «Incidencias».',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Etiqueta gris pequeña y el dato en grande (Códigos, Unidades, Verificadas…).
class DespachoDato extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final Color? color;

  /// La cifra más grande y marcada (la cabecera de la preparación).
  final bool grande;
  const DespachoDato({super.key, required this.etiqueta, required this.valor, this.color, this.grande = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(etiqueta, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        Text(
          valor,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: (grande ? theme.textTheme.headlineSmall : theme.textTheme.titleLarge)?.copyWith(
            fontWeight: grande ? FontWeight.w800 : FontWeight.w600,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// Foto del producto. Con foto, tocarla la abre en grande como en Productos (zoom y Compartir); sin foto, el
/// recuadro con el ícono.
class DespachoFotoProducto extends StatelessWidget {
  final String? img;
  final double size;
  final String codigo;
  final String nombre;

  const DespachoFotoProducto({
    super.key,
    required this.img,
    required this.codigo,
    required this.nombre,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final path = img;
    if (path == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
        child: Icon(Icons.image_outlined, size: size * 0.45, color: scheme.onSurfaceVariant),
      );
    }
    return Semantics(
      button: true,
      label: 'Ver foto de $codigo',
      child: GestureDetector(
        onTap: () => openProductImage(context, path: path, title: nombre, code: codigo),
        child: ProductImage(path: path, size: size),
      ),
    );
  }
}

/// Pie fijo de la pantalla: el botón secundario (Volver, Cerrar…) y, si hay, el principal. Siempre del mismo alto,
/// así nada se mueve al cambiar de estado (regla del cliente).
class DespachoPie extends StatelessWidget {
  final String secundario;
  final IconData? iconoSecundario;
  final VoidCallback? onSecundario;
  final String? principal;
  final IconData? iconoPrincipal;
  final VoidCallback? onPrincipal;
  final bool cargando;

  /// Línea gris sobre los botones (el estado del pedido, como la web). Vacía ocupa igual su lugar.
  final String? nota;

  const DespachoPie({
    super.key,
    required this.secundario,
    this.iconoSecundario,
    required this.onSecundario,
    this.principal,
    this.iconoPrincipal,
    this.onPrincipal,
    this.cargando = false,
    this.nota,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget etiqueta(String texto, IconData? icono) => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icono != null) ...[Icon(icono, size: 20), const SizedBox(width: 8)],
        // En una línea: en un teléfono angosto se achica.
        Flexible(
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(texto, maxLines: 1)),
        ),
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (nota != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    nota!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              _botones(context, etiqueta),
            ],
          ),
        ),
      ),
    );
  }

  Widget _botones(BuildContext context, Widget Function(String texto, IconData? icono) etiqueta) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.onSurface,
              side: BorderSide(color: scheme.outlineVariant),
              minimumSize: const Size(0, 52),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: cargando ? null : onSecundario,
            child: etiqueta(secundario, iconoSecundario),
          ),
        ),
        if (principal != null) ...[
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                // El azul del PDF del cliente.
                backgroundColor: despachoAzulBoton,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: cargando ? null : onPrincipal,
              child: cargando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                    )
                  : etiqueta(principal!, iconoPrincipal),
            ),
          ),
        ],
      ],
    );
  }
}

/// Línea de tiempo del despacho (diseño del cliente): los pasos numerados y unidos por una línea; debajo de cada
/// título, cuándo y quién.
class DespachoHistorialView extends StatelessWidget {
  final List<DespachoPasoHistorial> pasos;
  const DespachoHistorialView({super.key, required this.pasos});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < pasos.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 20,
                  child: Column(
                    children: [
                      Text('${i + 1}', style: theme.textTheme.bodyMedium),
                      if (i < pasos.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 2),
                            decoration: BoxDecoration(
                              color: scheme.outlineVariant,
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i < pasos.length - 1 ? 14 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(pasos[i].titulo, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (pasos[i].fecha != null) ...[
                              DateFormat('dd/MM/yy').format(pasos[i].fecha!),
                              despachoHora(pasos[i].fecha!),
                            ],
                            pasos[i].por,
                            pasos[i].detalle,
                          ].whereType<String>().join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// La firma de quien recibió (data URL PNG del servidor), sobre fondo claro para que se vea también en modo oscuro.
/// Sin firma el recuadro queda igual, con "Sin firma" (video "fecha de entrega": que se vea dónde queda la firma).
class DespachoFirmaGuardada extends StatelessWidget {
  final String? dataUrl;
  const DespachoFirmaGuardada({super.key, required this.dataUrl});

  static Uint8List? _bytesDe(String? dataUrl) {
    if (dataUrl == null) return null;
    final coma = dataUrl.indexOf(',');
    if (coma < 0) return null;
    try {
      return base64Decode(dataUrl.substring(coma + 1).trim());
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytesDe(dataUrl);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      height: 96,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      child: bytes == null || bytes.isEmpty
          ? const Center(
              child: Text('Sin firma', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
            )
          : Image.memory(
              bytes,
              fit: BoxFit.contain,
              semanticLabel: 'Firma de quien recibió',
              errorBuilder: (_, _, _) => const Center(child: Text('No se pudo mostrar la firma')),
            ),
    );
  }
}
