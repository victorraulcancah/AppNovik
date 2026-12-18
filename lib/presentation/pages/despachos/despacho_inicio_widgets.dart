import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_entity.dart' show tiempoDespacho;
import '../../../domain/entities/despacho_inicio_entity.dart';
import '../../../domain/repositories/despacho_reporte_repository.dart';
import '../../components/components.dart';
import '../../widgets/inicio_widgets.dart';
import 'despacho_reporte_widgets.dart';

/// Piezas del Inicio del despacho (PDF del cliente "dashboard auxiliar, chofer y jefe almacén"): el periodo, el selector
/// Almacén | Reparto, las cifras, las incidencias y la actividad diaria. Las comparten el Inicio, "Mi equipo" y el
/// detalle de un trabajador.

const _tabular = [FontFeature.tabularFigures()];

/// El azul del diseño para letras e íconos: un tono más oscuro (más claro en modo oscuro) para que se lea.
Color azulDespacho(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1);

enum TramoDespacho {
  hoy('Hoy'),
  semana('Semana'),
  mes('Mes');

  final String label;
  const TramoDespacho(this.label);
}

/// Lo que se está viendo: hoy, esta semana (de lunes a hoy) o un mes entero, el actual u otro elegido en el calendario.
class PeriodoDespacho {
  final TramoDespacho tramo;

  /// El mes elegido (día 1); `null`, el actual.
  final DateTime? mes;

  const PeriodoDespacho([this.tramo = TramoDespacho.mes, this.mes]);

  DateTimeRange rango(DateTime ahora) {
    final hoy = DateUtils.dateOnly(ahora);
    switch (tramo) {
      case TramoDespacho.hoy:
        return DateTimeRange(start: hoy, end: hoy);
      case TramoDespacho.semana:
        return DateTimeRange(start: DateTime(hoy.year, hoy.month, hoy.day - (hoy.weekday - 1)), end: hoy);
      case TramoDespacho.mes:
        final m = mes ?? hoy;
        final fin = DateTime(m.year, m.month + 1, 0);
        return DateTimeRange(start: DateTime(m.year, m.month), end: fin.isAfter(hoy) ? hoy : fin);
    }
  }
}

/// La carga de los datos, igual en las tres pantallas. Al cambiar de periodo o de parte se sigue viendo lo anterior (con
/// una línea de avance) hasta que llega lo nuevo: nada se mueve.
mixin CargaInicioDespacho<T extends StatefulWidget> on State<T> {
  PeriodoDespacho periodo = const PeriodoDespacho();

  /// La parte elegida; `null`, la que diga el servidor.
  ParteDespacho? parte;
  InicioDespacho? data;
  String? error;
  bool cargando = true;
  int _pedido = 0;

  /// El periodo de lo que se está viendo.
  PeriodoDespacho? _visto;

  /// De quién es; `null`, del usuario (o de todo el equipo, si es el jefe).
  int? get personaId => null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => cargar());
  }

  Future<void> cargar() async {
    if (!mounted) return;
    final pedido = ++_pedido;
    setState(() {
      cargando = true;
      error = null;
    });
    final pedida = periodo;
    final r = pedida.rango(DateTime.now());
    final result = await context.read<DespachoReporteRepository>().getInicio(
      desde: r.start,
      hasta: r.end,
      parte: parte,
      personaId: personaId,
    );
    if (!mounted || pedido != _pedido) return;
    result.fold(
      (f) {
        revisarSesion(context, f);
        setState(() {
          cargando = false;
          error = f.message;
          // Se sigue viendo lo anterior: el periodo y la parte marcados vuelven a ser los suyos.
          parte = data?.parte ?? parte;
          periodo = _visto ?? periodo;
        });
        if (data != null) avisar(context, f.message);
      },
      (d) => setState(() {
        cargando = false;
        data = d;
        parte = d.parte;
        _visto = pedida;
      }),
    );
  }

  void _cambiarPeriodo(PeriodoDespacho p) {
    periodo = p;
    cargar();
  }

  void _cambiarParte(ParteDespacho p) {
    if (p == parte) return;
    parte = p;
    cargar();
  }

  /// El periodo arriba (siempre en el mismo sitio) y, debajo, lo que se desliza: [saludo], el selector de parte y el
  /// [contenido].
  Widget armar({Widget? saludo, required List<Widget> Function(InicioDespacho d) contenido}) {
    final d = data;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: DespachoAncho(
            child: PeriodoDespachoBarra(periodo: periodo, onChanged: _cambiarPeriodo),
          ),
        ),
        SizedBox(height: 2, child: cargando && d != null ? const LinearProgressIndicator(minHeight: 2) : null),
        Expanded(
          child: d == null
              ? DespachoCargando(error: cargando ? null : error, onRetry: cargar)
              : RefreshIndicator(
                  onRefresh: cargar,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      for (final w in [
                        ?saludo,
                        if (d.partes.length > 1)
                          PartesDespacho(partes: d.partes, elegida: parte ?? d.parte, onChanged: _cambiarParte),
                        ...contenido(d),
                      ])
                        DespachoAncho(
                          child: Padding(padding: const EdgeInsets.only(bottom: 12), child: w),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// "Diciembre 2026" con el calendario para elegir otro mes y, debajo, Hoy | Semana | Mes.
class PeriodoDespachoBarra extends StatelessWidget {
  final PeriodoDespacho periodo;
  final ValueChanged<PeriodoDespacho> onChanged;

  const PeriodoDespachoBarra({super.key, required this.periodo, required this.onChanged});

  Future<void> _elegirMes(BuildContext context) async {
    final hoy = DateTime.now();
    int id(DateTime d) => d.year * 12 + d.month - 1;
    final elegido = await showAppSelectOne(
      context,
      title: 'Elegir mes',
      icon: Icons.calendar_month_outlined,
      options: [
        for (var i = 0; i < 12; i++)
          if (DateTime(hoy.year, hoy.month - i) case final m) (id: id(m), name: mesLargo(m)),
      ],
      selected: id(periodo.mes ?? hoy),
    );
    final valor = elegido?.id;
    if (valor == null) return;
    onChanged(PeriodoDespacho(TramoDespacho.mes, valor == id(hoy) ? null : DateTime(valor ~/ 12, valor % 12 + 1)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final azul = azulDespacho(context);

    Widget pestana(TramoDespacho t) {
      final elegida = t == periodo.tramo;
      return Expanded(
        child: Semantics(
          selected: elegida,
          button: true,
          child: InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            onTap: () => onChanged(PeriodoDespacho(t)),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: elegida ? azul : scheme.outlineVariant, width: 2),
                ),
              ),
              child: Text(
                t.label,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: elegida ? FontWeight.w800 : FontWeight.w500,
                  color: elegida ? azul : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                mesLargo(periodo.rango(DateTime.now()).end),
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Elegir mes',
              icon: const Icon(Icons.calendar_month_outlined, size: 22),
              onPressed: () => _elegirMes(context),
            ),
          ],
        ),
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(20) + 26,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final t in TramoDespacho.values) pestana(t)],
          ),
        ),
      ],
    );
  }
}

IconData iconoParte(ParteDespacho p) =>
    p == ParteDespacho.almacen ? Icons.inventory_2_outlined : Icons.local_shipping_outlined;

/// Almacén | Reparto: la elegida en blanco con letra azul, sobre gris.
class PartesDespacho extends StatelessWidget {
  final List<ParteDespacho> partes;
  final ParteDespacho elegida;
  final ValueChanged<ParteDespacho> onChanged;

  const PartesDespacho({super.key, required this.partes, required this.elegida, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final azul = azulDespacho(context);

    Widget opcion(ParteDespacho p) {
      final marcada = p == elegida;
      final color = marcada ? azul : scheme.onSurfaceVariant;
      return Expanded(
        child: Semantics(
          selected: marcada,
          button: true,
          child: Material(
            color: marcada ? scheme.surfaceContainerLowest : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onChanged(p),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(iconoParte(p), size: 18, color: color),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        p.label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: marcada ? FontWeight.w800 : FontWeight.w500,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [for (final p in partes) opcion(p)]),
    );
  }
}

String tiempoPromedio(CifrasDespacho c) => c.pedidos == 0 ? '—' : tiempoDespacho(c.minutos);

/// La cifra grande (pedidos preparados o entregados) y las cuatro de debajo.
class CifrasDespachoPanel extends StatelessWidget {
  final ParteDespacho parte;
  final CifrasDespacho cifras;

  /// Las del equipo dicen "Total de pedidos…".
  final bool equipo;

  const CifrasDespachoPanel({super.key, required this.parte, required this.cifras, this.equipo = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final azul = azulDespacho(context);
    final almacen = parte == ParteDespacho.almacen;
    final hecho = almacen ? 'preparados' : 'entregados';

    final grande = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Color.alphaBlend(despachoAzul.withValues(alpha: dark ? 0.22 : 0.12), scheme.surfaceContainerLowest),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            equipo ? 'Total de pedidos $hecho' : 'Pedidos $hecho',
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          AppCountUp(
            value: cifras.pedidos.toDouble(),
            format: entero,
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: dark ? scheme.onSurface : const Color(0xFF12364F),
              fontFeatures: _tabular,
            ),
          ),
          if (equipo)
            Text(
              'Productividad del equipo',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );

    final diario = (Icons.bar_chart, decimal(cifras.porDia), 'Promedio diario');
    final exitosas = cifras.exitosas;
    final cuatro = almacen
        ? [
            (Icons.widgets_outlined, entero(cifras.unidades), 'Unidades preparadas'),
            (Icons.all_inbox_outlined, entero(cifras.bultos), 'Bultos embalados'),
            diario,
            (Icons.schedule, tiempoPromedio(cifras), 'Tiempo promedio'),
          ]
        : [
            (Icons.all_inbox_outlined, entero(cifras.bultos), 'Bultos entregados'),
            (Icons.route_outlined, entero(cifras.rutas), 'Rutas completadas'),
            diario,
            (Icons.check_circle_outline, exitosas == null ? '—' : '${decimal(exitosas)}%', 'Entregas exitosas'),
          ];

    Widget cifra((IconData, String, String) c) => Expanded(
      child: InicioPanel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(c.$1, size: 20, color: azul),
            const SizedBox(height: 6),
            Text(
              c.$2,
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontFeatures: _tabular),
            ),
            const SizedBox(height: 2),
            Text(c.$3, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );

    Widget fila(int i) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [cifra(cuatro[i]), const SizedBox(width: 10), cifra(cuatro[i + 1])],
      ),
    );

    return Column(children: [grande, const SizedBox(height: 10), fila(0), const SizedBox(height: 10), fila(2)]);
  }
}

/// Las incidencias por motivo, con el total en rojo. Solo para el jefe. Con [onTap], lleva al reporte.
class IncidenciasDespachoPanel extends StatelessWidget {
  final InicioDespacho data;
  final VoidCallback? onTap;
  const IncidenciasDespachoPanel({super.key, required this.data, this.onTap});

  /// Alto de cuatro motivos: al pasar de Almacén a Reparto, que tiene tres, nada se mueve.
  static const _lugares = 4;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = data.totalIncidencias;
    final rojo = theme.brightness == Brightness.dark ? const Color(0xFFFDA4AF) : const Color(0xFFDC2626);
    final motivos = data.incidencias ?? const <MotivoIncidencias>[];
    Widget fila(MotivoIncidencias i) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(i.nombre, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ),
          Text(
            entero(i.cantidad),
            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800, fontFeatures: _tabular),
          ),
        ],
      ),
    );
    final contenido = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Incidencias', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              ),
              Text(
                '$total ${total == 1 ? 'registrada' : 'registradas'}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: total > 0 ? rojo : scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (onTap != null) Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: 6),
          for (final i in motivos) fila(i),
          if (motivos.isNotEmpty)
            for (var n = motivos.length; n < _lugares; n++)
              Visibility.maintain(visible: false, child: fila(motivos.first)),
        ],
      ),
    );
    return InicioPanel(
      padding: EdgeInsets.zero,
      child: onTap == null
          ? contenido
          : Tooltip(
              message: 'Ver el reporte de incidencias',
              child: InkWell(onTap: onTap, child: contenido),
            ),
    );
  }
}

/// Barras con los pedidos de cada día: los últimos 7, 15 o 30. El último día va en azul fuerte.
class ActividadDespachoPanel extends StatefulWidget {
  final InicioDespacho data;
  const ActividadDespachoPanel({super.key, required this.data});

  @override
  State<ActividadDespachoPanel> createState() => _ActividadDespachoPanelState();
}

class _ActividadDespachoPanelState extends State<ActividadDespachoPanel> {
  static const _alto = 110.0;
  int _dias = 7;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final todos = widget.data.actividad;
    final dias = todos.sublist(math.max(0, todos.length - _dias));
    final maximo = dias.fold(0, (m, d) => math.max(m, d.pedidos));
    final claro = dark ? const Color(0xFF2F6F8F) : const Color(0xFFA5D8EC);
    final fuerte = dark ? const Color(0xFF38BDF8) : despachoAzul;
    // Con muchas barras el día se escribe cada tantas, contando desde la última.
    final cada = _dias == 7 ? 1 : (_dias == 15 ? 2 : 5);
    final espacio = _dias == 7 ? 8.0 : (_dias == 15 ? 3.0 : 1.5);
    final letra = theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant, fontFeatures: _tabular);
    final altoLetra = MediaQuery.textScalerOf(context).scale(16);

    Widget texto(String t) => SizedBox(
      height: altoLetra,
      child: OverflowBox(maxWidth: 48, child: Text(t, textAlign: TextAlign.center, maxLines: 1, style: letra)),
    );

    Widget barra(int i, DiaActividad d) {
      final ultima = i == dias.length - 1;
      return Expanded(
        child: Semantics(
          container: true,
          label: '${d.fecha.day}: ${d.pedidos} pedidos',
          excludeSemantics: true,
          child: Column(
            children: [
              // Con 30 barras el número no entra en todas: solo en la última.
              texto(_dias < 30 || ultima ? '${d.pedidos}' : ''),
              Container(
                height: _alto,
                padding: EdgeInsets.symmetric(horizontal: espacio),
                alignment: Alignment.bottomCenter,
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  height: maximo == 0 ? 3 : math.max(3, _alto * d.pedidos / maximo),
                  decoration: BoxDecoration(
                    color: ultima ? fuerte : claro,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              texto((dias.length - 1 - i) % cada == 0 ? '${d.fecha.day}' : ''),
            ],
          ),
        ),
      );
    }

    return InicioPanel(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Actividad diaria',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              PopupMenuButton<int>(
                tooltip: 'Cuántos días',
                initialValue: _dias,
                onSelected: (v) => setState(() => _dias = v),
                itemBuilder: (_) => [
                  for (final n in const [7, 15, 30]) PopupMenuItem(value: n, child: Text('Últimos $n días')),
                ],
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Últimos $_dias días', style: theme.textTheme.bodySmall),
                      const Icon(Icons.expand_more, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(children: [for (final (i, d) in dias.indexed) barra(i, d)]),
          const SizedBox(height: 6),
          Text(
            widget.data.parte == ParteDespacho.almacen ? 'Pedidos preparados por día' : 'Pedidos entregados por día',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
