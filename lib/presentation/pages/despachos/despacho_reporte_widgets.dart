import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/failures.dart';
import '../../../domain/entities/despacho_entity.dart';
import '../../components/components.dart';
import '../../providers/auth_provider.dart';

/// Piezas comunes del Reporte de despachos (Resumen, Productividad e Incidencias): tarjetas de cifra, cajas con
/// título, la dona de estados, las barras de evolución y las píldoras de estado. Siguen el diseño de Reportes e
/// Inicio: tarjetas con borde, cifras que corren y gráficas que se dibujan al aparecer.

/// Azul de las tarjetas del reporte (el de la web) y rojo de lo que requiere atención.
const despachoAzul = Color(0xFF0284C7);
const despachoRojo = Color(0xFFE11D48);

/// Ancho máximo del contenido en tablet (como Reportes).
const despachoAnchoMaximo = 720.0;

const _meses = ['Ene.', 'Feb.', 'Mar.', 'Abr.', 'May.', 'Jun.', 'Jul.', 'Ago.', 'Sep.', 'Oct.', 'Nov.', 'Dic.'];
const _mesesLargos = [
  'Enero',
  'Febrero',
  'Marzo',
  'Abril',
  'Mayo',
  'Junio',
  'Julio',
  'Agosto',
  'Septiembre',
  'Octubre',
  'Noviembre',
  'Diciembre',
];

/// "Dic. 2026".
String mesCorto(DateTime d) => '${_meses[d.month - 1]} ${d.year}';

/// "Diciembre 2026".
String mesLargo(DateTime d) => '${_mesesLargos[d.month - 1]} ${d.year}';

/// "04/12/26".
String fechaCorta(DateTime? d) => d == null
    ? '—'
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${(d.year % 100).toString().padLeft(2, '0')}';

/// "04/12/2026" (como el periodo de la Productividad en la web).
String fechaLarga(DateTime? d) => d == null
    ? '…'
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year.toString().padLeft(4, '0')}';

/// "04/12 9:29 a. m." (como la web en las incidencias).
String fechaHora(DateTime? d) {
  if (d == null) return '—';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} '
      '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// Un número con separador de miles ("1,234").
String entero(num v) {
  final s = v.round().abs().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// Un decimal sin ".0" si es entero ("4.5", "72.7", "100").
String decimal(double v) => v == v.roundToDouble() ? entero(v) : v.toStringAsFixed(1);

/// Botón de texto como enlace (azul, el de Gestión): el naranja de la marca no llega al contraste mínimo como texto.
ButtonStyle despachoEnlace(BuildContext context) => TextButton.styleFrom(
  foregroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
);

/// Botón con borde neutro (como el secundario de los modales), por el mismo motivo.
ButtonStyle despachoBorde(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return OutlinedButton.styleFrom(
    foregroundColor: scheme.onSurface,
    side: BorderSide(color: scheme.outline),
  );
}

/// Si la sesión venció, la app vuelve al login (como hacen los proveedores con su `onSessionExpired`).
void revisarSesion(BuildContext context, Failure failure) {
  if (failure is AuthenticationFailure) context.read<AuthProvider>().checkAuthStatus();
}

void avisar(BuildContext context, String mensaje) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(mensaje)));
}

/// Centra y limita el ancho en tablet.
class DespachoAncho extends StatelessWidget {
  final Widget child;
  const DespachoAncho({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: despachoAnchoMaximo),
      child: child,
    ),
  );
}

/// Ícono de ayuda: al tocarlo muestra la explicación (como el "?" de la web).
class DespachoAyuda extends StatelessWidget {
  final String texto;
  const DespachoAyuda(this.texto, {super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: texto,
    triggerMode: TooltipTriggerMode.tap,
    showDuration: const Duration(seconds: 6),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Icon(Icons.help_outline, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// Tarjeta de cifra (como los Accesos rápidos del Dashboard, referencia del cliente): ícono en un cuadro de color
/// suave, el título y el número grande que corre hasta su valor, con una línea debajo. Si [onTap] filtra algo, la
/// tarjeta activa lleva el borde de su color.
class DespachoCifra extends StatelessWidget {
  final String titulo;
  final IconData icono;
  final num valor;
  final String Function(double)? formato;
  final String? sub;
  final Color color;

  /// El número en el color (por ejemplo, rojo si hay retrasados).
  final bool numeroEnColor;
  final String? ayuda;
  final VoidCallback? onTap;
  final bool activo;

  const DespachoCifra({
    super.key,
    required this.titulo,
    required this.icono,
    required this.valor,
    this.formato,
    this.sub,
    this.color = despachoAzul,
    this.numeroEnColor = false,
    this.ayuda,
    this.onTap,
    this.activo = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final tono = HSLColor.fromColor(color).withLightness(dark ? 0.68 : 0.42).toColor();

    return Material(
      color: activo
          ? Color.alphaBlend(color.withValues(alpha: 0.08), scheme.surfaceContainerLowest)
          : scheme.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: activo ? color : scheme.outlineVariant, width: activo ? 1.5 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: dark ? 0.22 : 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icono, size: 20, color: tono),
                  ),
                  const Spacer(),
                  if (ayuda != null) DespachoAyuda(ayuda!),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                titulo,
                maxLines: 2,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AppCountUp(
                  value: valor.toDouble(),
                  format: formato ?? (v) => entero(v),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: numeroEnColor ? tono : scheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              // Siempre la línea de abajo (vacía si no hay): las tarjetas de una fila miden lo mismo.
              Text(
                sub ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cifras en una grilla: de a dos por fila en celular y de a tres en tablet, todas de la misma altura por fila.
class DespachoGrillaCifras extends StatelessWidget {
  final List<Widget> cifras;

  /// Columnas en tablet (en celular, dos).
  final int columnasTablet;

  const DespachoGrillaCifras({super.key, required this.cifras, this.columnasTablet = 3});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columnas = constraints.maxWidth >= 560 ? columnasTablet : 2;
        final filas = <Widget>[];
        for (var i = 0; i < cifras.length; i += columnas) {
          filas.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var c = 0; c < columnas; c++) ...[
                    if (c > 0) const SizedBox(width: 12),
                    Expanded(child: i + c < cifras.length ? cifras[i + c] : const SizedBox.shrink()),
                  ],
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < filas.length; i++) ...[if (i > 0) const SizedBox(height: 12), filas[i]],
          ],
        );
      },
    );
  }
}

/// Caja con título para las secciones del reporte (tarjeta con borde, como las de Reportes).
class DespachoCaja extends StatelessWidget {
  final String titulo;
  final IconData? icono;
  final Widget? trailing;
  final Widget child;

  const DespachoCaja({super.key, required this.titulo, this.icono, this.trailing, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              // Mismo alto con o sin botón a la derecha: nada se mueve al aparecer "Ver todos".
              constraints: const BoxConstraints(minHeight: 36),
              child: Row(
                children: [
                  if (icono != null) ...[Icon(icono, size: 18, color: despachoAzul), const SizedBox(width: 8)],
                  Expanded(
                    child: Text(titulo, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  // Lo de la derecha no empuja el título fuera de la tarjeta.
                  if (trailing != null) Flexible(child: trailing!),
                ],
              ),
            ),
            const SizedBox(height: 6),
            child,
          ],
        ),
      ),
    );
  }
}

/// Fila tocable que filtra (un estado, una modalidad, un motivo): resaltada si está elegida.
class DespachoFilaFiltro extends StatelessWidget {
  final bool activo;
  final VoidCallback onTap;
  final Widget child;

  const DespachoFilaFiltro({super.key, required this.activo, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: activo ? scheme.surfaceContainerHigh : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), child: child),
        ),
      ),
    );
  }
}

/// Píldora de color (estado del pedido o de la incidencia), como la `EtiquetaEstado` de la web.
class DespachoPildora extends StatelessWidget {
  final String texto;
  final Color color;
  final IconData? icono;

  const DespachoPildora({super.key, required this.texto, required this.color, this.icono});

  factory DespachoPildora.estado(EstadoDespacho e) => DespachoPildora(texto: e.etiqueta, color: e.color);

  factory DespachoPildora.incidencia(EstadoIncidencia e) => DespachoPildora(texto: e.titulo, color: e.color);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final tono = HSLColor.fromColor(color).withLightness(dark ? 0.72 : 0.32).toColor();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.22 : 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icono != null) ...[Icon(icono, size: 14, color: tono), const SizedBox(width: 4)],
          Text(
            texto,
            style: theme.textTheme.labelMedium?.copyWith(color: tono, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Punto de color de una leyenda.
class DespachoPunto extends StatelessWidget {
  final Color color;
  const DespachoPunto(this.color, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// Dona de los estados de los pedidos con el total al centro. Se dibuja al aparecer (y cuando cambian los datos);
/// sin pedidos, un anillo gris.
class DespachoDona extends StatelessWidget {
  final List<({double valor, Color color})> partes;
  final int total;
  final String etiqueta;
  final double size;

  const DespachoDona({
    super.key,
    required this.partes,
    required this.total,
    this.etiqueta = 'Pedidos',
    this.size = 132,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: AppReveal(
              dataKey: Object.hashAll([for (final p in partes) p.valor]),
              builder: (context, progress) => CustomPaint(
                painter: _DonaPainter(partes: partes, progress: progress, vacio: scheme.surfaceContainerHigh),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppCountUp(
                value: total.toDouble(),
                format: (v) => entero(v),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(etiqueta, style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ],
      ),
    );
  }
}

class _DonaPainter extends CustomPainter {
  final List<({double valor, Color color})> partes;
  final Animation<double> progress;
  final Color vacio;

  _DonaPainter({required this.partes, required this.progress, required this.vacio}) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    const grosor = 16.0;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.shortestSide / 2 - grosor / 2);
    final pincel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor;
    canvas.drawArc(rect, 0, math.pi * 2, false, pincel..color = vacio);

    final total = partes.fold<double>(0, (s, p) => s + p.valor);
    if (total <= 0) return;
    final avance = Curves.easeOutCubic.transform(progress.value.clamp(0.0, 1.0));
    var inicio = -math.pi / 2;
    final fin = inicio + math.pi * 2 * avance;
    for (final p in partes) {
      if (p.valor <= 0) continue;
      final barrido = math.pi * 2 * p.valor / total;
      final visible = math.min(barrido, fin - inicio);
      if (visible <= 0) break;
      canvas.drawArc(rect, inicio, visible, false, pincel..color = p.color);
      inicio += barrido;
    }
  }

  @override
  bool shouldRepaint(_DonaPainter old) => old.partes != partes || old.progress != progress || old.vacio != vacio;
}

/// Una serie de las barras de evolución.
class SerieBarras {
  final String nombre;
  final Color color;
  final List<int> valores;
  const SerieBarras({required this.nombre, required this.color, required this.valores});
}

/// Barras agrupadas con varias series de conteos (Recibidos, Preparados y Entregados por semana o por mes). Las
/// barras crecen desde la base al aparecer; tocar un grupo muestra sus cifras debajo (la línea está siempre, así la
/// caja no cambia de alto).
class DespachoBarras extends StatefulWidget {
  final List<String> etiquetas;

  /// Lo que se ve al tocar un grupo ("01/12 – 07/12"); por defecto, la etiqueta.
  final List<String>? detalles;
  final List<SerieBarras> series;
  final double alto;

  const DespachoBarras({super.key, required this.etiquetas, this.detalles, required this.series, this.alto = 180});

  @override
  State<DespachoBarras> createState() => _DespachoBarrasState();
}

class _DespachoBarrasState extends State<DespachoBarras> {
  int? _elegido;

  static const _ejeY = 28.0;

  @override
  void didUpdateWidget(DespachoBarras old) {
    super.didUpdateWidget(old);
    if (old.etiquetas.length != widget.etiquetas.length) _elegido = null;
  }

  void _tocar(Offset punto, double ancho) {
    final n = widget.etiquetas.length;
    if (n == 0) return;
    final slot = (ancho - _ejeY) / n;
    final i = ((punto.dx - _ejeY) / slot).floor();
    setState(() => _elegido = i < 0 || i >= n || i == _elegido ? null : i);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final elegido = _elegido;
    final detalle = elegido == null
        ? 'Toca una barra para ver sus cifras'
        : '${(widget.detalles ?? widget.etiquetas)[elegido]}: '
              '${[for (final s in widget.series) '${s.nombre} ${s.valores[elegido]}'].join(' · ')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: widget.alto,
          child: LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _tocar(d.localPosition, constraints.maxWidth),
              child: AppReveal(
                dataKey: Object.hash(
                  Object.hashAll(widget.etiquetas),
                  Object.hashAll([for (final s in widget.series) Object.hashAll(s.valores)]),
                ),
                builder: (context, progress) => CustomPaint(
                  size: Size(constraints.maxWidth, widget.alto),
                  painter: _BarrasPainter(
                    etiquetas: widget.etiquetas,
                    series: widget.series,
                    progress: progress,
                    elegido: elegido,
                    guia: scheme.outlineVariant.withValues(alpha: 0.6),
                    resalte: scheme.surfaceContainerHigh,
                    texto: (theme.textTheme.labelSmall ?? const TextStyle(fontSize: 10)).copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    ejeY: _ejeY,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            for (final s in widget.series)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DespachoPunto(s.color),
                  const SizedBox(width: 6),
                  Text(s.nombre, style: theme.textTheme.labelSmall),
                ],
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          detalle,
          maxLines: 2,
          style: theme.textTheme.bodySmall?.copyWith(
            color: elegido == null ? scheme.onSurfaceVariant : scheme.onSurface,
            fontWeight: elegido == null ? null : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _BarrasPainter extends CustomPainter {
  final List<String> etiquetas;
  final List<SerieBarras> series;
  final Animation<double> progress;
  final int? elegido;
  final Color guia;
  final Color resalte;
  final TextStyle texto;
  final double ejeY;

  _BarrasPainter({
    required this.etiquetas,
    required this.series,
    required this.progress,
    required this.elegido,
    required this.guia,
    required this.resalte,
    required this.texto,
    required this.ejeY,
  }) : super(repaint: progress);

  TextPainter _texto(String t) => TextPainter(
    text: TextSpan(text: t, style: texto),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final n = etiquetas.length;
    if (n == 0) return;

    var maximo = 0;
    for (final s in series) {
      for (final v in s.valores) {
        if (v > maximo) maximo = v;
      }
    }
    // Eje en enteros (son pedidos): el tope redondeado hacia arriba a un número par.
    final tope = maximo <= 1 ? 2 : (maximo.isEven ? maximo : maximo + 1);

    const abajo = 20.0;
    final plot = Rect.fromLTWH(ejeY, 6, size.width - ejeY, size.height - abajo - 6);
    final slot = plot.width / n;

    if (elegido != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(plot.left + slot * elegido!, plot.top, slot, plot.height),
          const Radius.circular(6),
        ),
        Paint()..color = resalte,
      );
    }

    final linea = Paint()
      ..color = guia
      ..strokeWidth = 1;
    for (final f in [0.0, 0.5, 1.0]) {
      final y = plot.bottom - plot.height * f;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), linea);
      final t = _texto('${(tope * f).round()}');
      t.paint(canvas, Offset(ejeY - t.width - 6, y - t.height / 2));
    }

    final k = series.length;
    const hueco = 2.0;
    final ancho = ((slot * 0.78 - hueco * (k - 1)) / k).clamp(2.0, 16.0);
    final grupo = ancho * k + hueco * (k - 1);

    double crecer(int i) {
      final t = ((progress.value * 1.5) - 0.5 * i / n).clamp(0.0, 1.0);
      return Curves.easeOutCubic.transform(t);
    }

    // Las etiquetas que no caben se saltan (cada `paso` grupos), para que no se pisen.
    final anchoEtiqueta = etiquetas.fold<double>(0, (m, e) => math.max(m, _texto(e).width));
    final paso = math.max(1, (anchoEtiqueta / slot * 1.15).ceil());

    for (var i = 0; i < n; i++) {
      final centro = plot.left + slot * i + slot / 2;
      var x = centro - grupo / 2;
      final g = crecer(i);
      for (final s in series) {
        final v = i < s.valores.length ? s.valores[i] : 0;
        if (v > 0) {
          final h = plot.height * (v / tope) * g;
          canvas.drawRRect(
            RRect.fromRectAndCorners(
              Rect.fromLTWH(x, plot.bottom - h, ancho, h),
              topLeft: const Radius.circular(3),
              topRight: const Radius.circular(3),
            ),
            Paint()..color = s.color,
          );
        }
        x += ancho + hueco;
      }
      if (i % paso == 0 || i == elegido) {
        final t = _texto(etiquetas[i]);
        t.paint(canvas, Offset(centro - t.width / 2, plot.bottom + 4));
      }
    }
  }

  @override
  bool shouldRepaint(_BarrasPainter old) =>
      old.etiquetas != etiquetas || old.series != series || old.progress != progress || old.elegido != elegido;
}

/// "Ver más (N)" / "Ver menos" bajo una lista larga (como Inicio).
class DespachoVerMas extends StatelessWidget {
  final int restantes;
  final bool abierto;
  final VoidCallback onTap;

  const DespachoVerMas({super.key, required this.restantes, required this.abierto, required this.onTap});

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton.icon(
      onPressed: onTap,
      icon: Icon(abierto ? Icons.expand_less : Icons.expand_more),
      label: Text(abierto ? 'Ver menos' : 'Ver más ($restantes)'),
    ),
  );
}

/// Esqueleto mientras carga la primera vez y estado de error con "Reintentar".
class DespachoCargando extends StatelessWidget {
  final String? error;
  final VoidCallback onRetry;

  const DespachoCargando({super.key, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (error == null) return const AppSkeletonReport();
    return AppEmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'No se pudo cargar el reporte',
      message: error,
      action: AppButton(label: 'Reintentar', icon: Icons.refresh, onPressed: onRetry),
    );
  }
}
