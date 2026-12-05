import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_reporte_entity.dart';
import '../../../domain/repositories/despacho_reporte_repository.dart';
import '../../components/components.dart';
import 'despacho_reporte_widgets.dart';

/// Por qué se ordena el Top 3: el promedio diario por defecto (diseño del cliente). El tiempo promedio ordena de
/// menos a más (el más rápido primero).
enum _Criterio {
  porDia('Promedio diario', 'Pedidos/día'),
  pedidos('Pedidos', 'Pedidos'),
  bultos('Bultos', 'Bultos'),
  unidades('Unidades', 'Unidades'),
  minutos('Tiempo promedio', 'Por pedido');

  final String label;
  final String unidad;
  const _Criterio(this.label, this.unidad);

  bool get menor => this == _Criterio.minutos;

  double valor(TrabajadorProductividad t) => switch (this) {
    _Criterio.porDia => t.porDia,
    _Criterio.pedidos => t.pedidos.toDouble(),
    _Criterio.bultos => t.bultos.toDouble(),
    _Criterio.unidades => t.unidades.toDouble(),
    _Criterio.minutos => t.minutos.toDouble(),
  };

  String texto(TrabajadorProductividad t) => switch (this) {
    _Criterio.porDia => decimal(t.porDia),
    _Criterio.minutos => '${t.minutos} min',
    _ => entero(valor(t)),
  };
}

/// Medallas del Top 3: oro, plata y bronce.
const _medallas = [Color(0xFFD97706), Color(0xFF64748B), Color(0xFFEA580C)];

/// Reporte de despachos → Productividad (diseño del cliente): los indicadores del periodo, el Top 3 (por promedio
/// diario, pedidos, bultos, unidades o tiempo) y la productividad por trabajador, de los auxiliares o de los choferes.
/// Al tocar un trabajador (en el ranking o en la lista), abajo salen todos los pedidos que hizo; sin elegir, los de
/// todos.
class DespachoReporteProductividad extends StatefulWidget {
  final PeriodoMeses periodo;
  final int? personaId;
  final ValueChanged<List<PersonaReporte>> onPersonas;

  const DespachoReporteProductividad({
    super.key,
    required this.periodo,
    required this.personaId,
    required this.onPersonas,
  });

  @override
  State<DespachoReporteProductividad> createState() => _DespachoReporteProductividadState();
}

class _DespachoReporteProductividadState extends State<DespachoReporteProductividad> {
  static const _primeros = 20;

  final _historialKey = GlobalKey();
  ProductividadDespachos? _data;
  String? _error;
  bool _cargando = false;
  int _pedido = 0;

  TipoProductividad _tipo = TipoProductividad.auxiliares;
  _Criterio _criterio = _Criterio.porDia;
  int? _elegido;
  bool _todos = false;

  bool get _choferes => _tipo == TipoProductividad.choferes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargar());
  }

  @override
  void didUpdateWidget(DespachoReporteProductividad old) {
    super.didUpdateWidget(old);
    if (old.periodo != widget.periodo || old.personaId != widget.personaId) _cargar();
  }

  Future<void> _cargar() async {
    if (!mounted) return;
    final pedido = ++_pedido;
    setState(() {
      _cargando = true;
      _error = null;
    });
    final result = await context.read<DespachoReporteRepository>().getProductividad(
      periodo: widget.periodo,
      tipo: _tipo,
      personaId: widget.personaId,
    );
    if (!mounted || pedido != _pedido) return;
    result.fold(
      (f) {
        revisarSesion(context, f);
        setState(() {
          _cargando = false;
          _error = f.message;
        });
        if (_data != null) avisar(context, f.message);
      },
      (data) {
        setState(() {
          _cargando = false;
          _data = data;
          _todos = false;
          // El elegido sigue si todavía aparece en el periodo nuevo.
          if (!data.trabajadores.any((t) => t.id == _elegido)) _elegido = null;
        });
        widget.onPersonas(data.personas);
      },
    );
  }

  void _cambiarTipo(TipoProductividad tipo) {
    if (tipo == _tipo) return;
    setState(() {
      _tipo = tipo;
      _elegido = null;
      _data = null;
    });
    _cargar();
  }

  /// Elige al trabajador y baja a sus pedidos (pedido del cliente: "consultar el detalle inferior").
  void _elegir(int id) {
    setState(() {
      _elegido = id;
      _todos = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _historialKey.currentContext;
      if (ctx != null && ctx.mounted) {
        final still = MediaQuery.maybeDisableAnimationsOf(ctx) ?? false;
        Scrollable.ensureVisible(
          ctx,
          duration: still ? Duration.zero : const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Column(
      children: [
        _encabezado(data),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: DespachoAncho(
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<TipoProductividad>(
                showSelectedIcon: false,
                selected: {_tipo},
                onSelectionChanged: (s) => _cambiarTipo(s.first),
                segments: const [
                  ButtonSegment(
                    value: TipoProductividad.auxiliares,
                    icon: Icon(Icons.inventory_2_outlined),
                    label: Text('Auxiliares'),
                  ),
                  ButtonSegment(
                    value: TipoProductividad.choferes,
                    icon: Icon(Icons.local_shipping_outlined),
                    label: Text('Choferes'),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: 2, child: _cargando && data != null ? const LinearProgressIndicator(minHeight: 2) : null),
        Expanded(
          child: data == null
              ? DespachoCargando(error: _cargando ? null : _error, onRetry: _cargar)
              : RefreshIndicator(
                  onRefresh: _cargar,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
                    children: [
                      for (final hijo in [_indicadores(data), _top(data), _trabajadores(data), _historial(data)])
                        DespachoAncho(
                          child: Padding(padding: const EdgeInsets.only(bottom: 16), child: hijo),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  /// "Productividad" y el periodo que respondió el servidor ("01/12/2026 – 31/12/2026"), como la web. Alto fijo: no
  /// se mueve mientras carga.
  Widget _encabezado(ProductividadDespachos? data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final texto = data == null ? '…' : '${fechaLarga(data.periodoDesde)} – ${fechaLarga(data.periodoHasta)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: DespachoAncho(
        child: SizedBox(
          height: 36,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Productividad',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: scheme.outlineVariant),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_today_outlined, size: 14, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Text(
                      texto,
                      maxLines: 1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _indicadores(ProductividadDespachos data) {
    final t = data.totales;
    return DespachoGrillaCifras(
      columnasTablet: 4,
      cifras: [
        DespachoCifra(
          titulo: _choferes ? 'Pedidos entregados' : 'Pedidos preparados',
          icono: _choferes ? Icons.local_shipping_outlined : Icons.inventory_2_outlined,
          valor: t.pedidos,
        ),
        DespachoCifra(titulo: 'Bultos', icono: Icons.inventory, valor: t.bultos),
        DespachoCifra(titulo: 'Unidades', icono: Icons.qr_code_2, valor: t.unidades),
        DespachoCifra(
          titulo: 'Tiempo promedio',
          icono: Icons.schedule,
          valor: t.minutos,
          formato: (v) => '${v.round()} min',
          ayuda: _choferes
              ? 'Promedio de minutos desde "En camino" hasta "Entregado".'
              : 'Promedio de minutos desde "Comenzar preparación" hasta "Finalizar preparación".',
        ),
      ],
    );
  }

  /// Top 3 (diseño del cliente): siempre tres lugares, aunque haya menos trabajadores.
  Widget _top(ProductividadDespachos data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = _criterio;
    final enlace = despachoEnlace(context).foregroundColor?.resolve(const {}) ?? scheme.onSurface;
    final top = [...data.trabajadores]
      ..sort((a, b) => c.menor ? c.valor(a).compareTo(c.valor(b)) : c.valor(b).compareTo(c.valor(a)));

    return DespachoCaja(
      titulo: 'Top 3 · ${_tipo.label}',
      icono: Icons.emoji_events_outlined,
      trailing: PopupMenuButton<_Criterio>(
        tooltip: 'Ordenar por',
        initialValue: c,
        onSelected: (v) => setState(() => _criterio = v),
        itemBuilder: (context) => [for (final x in _Criterio.values) PopupMenuItem(value: x, child: Text(x.label))],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  c.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(color: enlace, fontWeight: FontWeight.w600),
                ),
              ),
              Icon(Icons.arrow_drop_down, color: enlace),
            ],
          ),
        ),
      ),
      child: Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _puesto(i, i < top.length ? top[i] : null),
          ],
        ],
      ),
    );
  }

  Widget _puesto(int i, TrabajadorProductividad? w) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final elegido = w != null && w.id == _elegido;
    final medalla = _medallas[i];
    return Material(
      color: elegido
          ? Color.alphaBlend(despachoAzul.withValues(alpha: 0.1), scheme.surfaceContainerLowest)
          : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: w == null ? null : () => _elegir(w.id),
        child: Opacity(
          opacity: w == null ? 0.6 : 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: medalla.withValues(alpha: 0.16), shape: BoxShape.circle),
                  child: Text(
                    '${i + 1}°',
                    style: theme.textTheme.labelLarge?.copyWith(color: medalla, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        w?.nombre ?? '—',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        w == null ? 'Sin datos' : '${entero(w.pedidos)} pedidos',
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      w == null ? '—' : _criterio.texto(w),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: despachoAzul,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(_criterio.unidad, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _trabajadores(ProductividadDespachos data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DespachoCaja(
      titulo: 'Productividad por trabajador',
      icono: Icons.groups_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (data.trabajadores.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _choferes
                    ? 'Ningún chofer entregó pedidos en este periodo'
                    : 'Nadie terminó de preparar pedidos en este periodo',
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            )
          else ...[
            for (final w in data.trabajadores)
              DespachoFilaFiltro(
                activo: w.id == _elegido,
                onTap: () => _elegir(w.id),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w.nombre,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: w.id == _elegido ? despachoAzul : null,
                            ),
                          ),
                          Text(
                            'Días ${w.dias} · Pedidos ${entero(w.pedidos)} · Bultos ${entero(w.bultos)}',
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          Text(
                            'Unidades ${entero(w.unidades)} · Prom./día ${decimal(w.porDia)} · '
                            'T. prom. ${w.minutos} min',
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                'Toca un trabajador para ver sus pedidos abajo.',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _historial(ProductividadDespachos data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final trabajador = data.trabajadores.where((w) => w.id == _elegido).firstOrNull;
    final historial = [
      for (final h in data.historial)
        if (_elegido == null || h.responsableId == _elegido) h,
    ];
    final visibles = _todos ? historial : historial.take(_primeros).toList();

    return Column(
      key: _historialKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trabajador == null ? 'Historial de pedidos' : 'Pedidos de ${trabajador.nombre}',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${entero(historial.length)} pedidos',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (trabajador != null)
                TextButton.icon(
                  style: despachoEnlace(context),
                  onPressed: () => setState(() {
                    _elegido = null;
                    _todos = false;
                  }),
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Ver todos'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (historial.isEmpty)
          const AppEmptyState(
            icon: Icons.inbox_outlined,
            title: 'Sin pedidos',
            message: 'No hay pedidos terminados en el periodo.',
          )
        else ...[
          for (final h in visibles)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppListCard(
                // El documento de despacho (D001) y la venta.
                title: '${h.documento} · ${h.venta}',
                lines: [h.cliente ?? 'Sin cliente', '${fechaCorta(h.fecha)} · ${h.responsable}'],
                trailingTitle: '${h.minutos} min',
                trailingCaption:
                    '${entero(h.bultos)} ${h.bultos == 1 ? 'bulto' : 'bultos'} · '
                    '${entero(h.unidades)} unid.',
              ),
            ),
          if (historial.length > _primeros)
            DespachoVerMas(
              restantes: historial.length - _primeros,
              abierto: _todos,
              onTap: () => setState(() => _todos = !_todos),
            ),
        ],
      ],
    );
  }
}
