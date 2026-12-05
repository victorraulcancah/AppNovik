import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/entities/despacho_reporte_entity.dart';
import '../../../domain/repositories/despacho_reporte_repository.dart';
import '../../components/components.dart';
import '../../providers/reports_provider.dart';
import '../../widgets/report_rankings.dart' show RankingBar;
import '../receipt_page.dart';
import 'despacho_reporte_widgets.dart';

/// Filtro de la lista de pedidos por la tarjeta "Pedidos retrasados".
const _retrasados = 'retrasados';

/// Reporte de despachos → Resumen (pedido del cliente): los pedidos que entraron al despacho en el periodo y lo que
/// pasó con ellos. El estado de los pedidos, la modalidad de entrega y la tarjeta de retrasados filtran la lista de
/// pedidos (otro toque quita el filtro).
class DespachoReporteResumen extends StatefulWidget {
  final PeriodoMeses periodo;
  final int? personaId;
  final ValueChanged<List<PersonaReporte>> onPersonas;

  const DespachoReporteResumen({super.key, required this.periodo, required this.personaId, required this.onPersonas});

  @override
  State<DespachoReporteResumen> createState() => _DespachoReporteResumenState();
}

class _DespachoReporteResumenState extends State<DespachoReporteResumen> {
  static const _primeros = 20;

  ResumenDespachos? _data;
  String? _error;
  bool _cargando = false;

  /// Un estado del pedido o `_retrasados`.
  Object? _filtro;
  ModalidadDespacho? _modalidad;
  bool _todos = false;

  /// El pedido cuyo documento se está abriendo.
  int? _abriendo;

  /// Para descartar una respuesta vieja si se cambió el periodo mientras cargaba.
  int _pedido = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargar());
  }

  @override
  void didUpdateWidget(DespachoReporteResumen old) {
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
    final result = await context.read<DespachoReporteRepository>().getResumen(
      periodo: widget.periodo,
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
        });
        widget.onPersonas(data.personas);
      },
    );
  }

  /// El documento de la venta, como en Documentos (solo si el servidor lo permite: no almacén ni chofer).
  Future<void> _abrirDocumento(PedidoReporte p) async {
    if (_abriendo != null) return;
    final navigator = Navigator.of(context);
    setState(() => _abriendo = p.saleId);
    final result = await context.read<ReportsProvider>().loadSale(p.saleId);
    if (!mounted) return;
    setState(() => _abriendo = null);
    if (result.isLeft) return avisar(context, result.left.message);
    await navigator.push(MaterialPageRoute<void>(builder: (_) => ReceiptPage(document: result.right)));
  }

  void _filtrar(Object? filtro) => setState(() {
    _filtro = _filtro == filtro ? null : filtro;
    _todos = false;
  });

  void _filtrarModalidad(ModalidadDespacho m) => setState(() {
    _modalidad = _modalidad == m ? null : m;
    _todos = false;
  });

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) return DespachoCargando(error: _cargando ? null : _error, onRetry: _cargar);

    return Column(
      children: [
        // Siempre el mismo alto: la barra de carga no empuja el contenido.
        SizedBox(height: 2, child: _cargando || _abriendo != null ? const LinearProgressIndicator(minHeight: 2) : null),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _cargar,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
              children: [
                for (final hijo in [
                  _cifras(data),
                  _estados(data),
                  _modalidades(data),
                  _evolucion(data),
                  _pedidos(data),
                ])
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

  Widget _cifras(ResumenDespachos data) {
    final t = data.tarjetas;
    return DespachoGrillaCifras(
      cifras: [
        DespachoCifra(
          titulo: 'Pedidos recibidos',
          icono: Icons.assignment_outlined,
          valor: t.recibidos,
          ayuda: 'Pedidos que el vendedor confirmó (entraron a almacén) en el periodo.',
        ),
        DespachoCifra(
          titulo: 'Pedidos preparados',
          icono: Icons.inventory_2_outlined,
          valor: t.preparados,
          sub: '${decimal(t.preparadosPct)}% del total',
        ),
        DespachoCifra(
          titulo: 'Pedidos entregados',
          icono: Icons.local_shipping_outlined,
          valor: t.entregados,
          sub: '${decimal(t.entregadosPct)}% del total',
        ),
        DespachoCifra(titulo: 'Unidades despachadas', icono: Icons.widgets_outlined, valor: t.unidades),
        DespachoCifra(titulo: 'Bultos despachados', icono: Icons.inventory, valor: t.bultos),
        DespachoCifra(
          titulo: 'Pedidos retrasados',
          icono: Icons.schedule,
          valor: t.retrasados,
          sub: 'Requieren atención',
          color: t.retrasados > 0 ? despachoRojo : despachoAzul,
          numeroEnColor: t.retrasados > 0,
          ayuda:
              'No entregados cuya fecha de entrega ya pasó; si no tienen fecha, los que llevan más de '
              '${data.diasRetraso} días desde que se confirmaron. Toca la tarjeta para verlos en la lista.',
          activo: _filtro == _retrasados,
          onTap: () => _filtrar(_retrasados),
        ),
      ],
    );
  }

  Widget _estados(ResumenDespachos data) {
    final theme = Theme.of(context);
    final estados = [
      for (final e in EstadoDespacho.tarjetas)
        if (e != EstadoDespacho.porConfirmar) e,
    ];
    return DespachoCaja(
      titulo: 'Estado de los pedidos',
      icono: Icons.donut_large,
      child: Row(
        children: [
          DespachoDona(
            partes: [for (final e in estados) (valor: (data.estados[e] ?? 0).toDouble(), color: e.color)],
            total: data.tarjetas.recibidos,
            size: 124,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              children: [
                for (final e in estados)
                  DespachoFilaFiltro(
                    activo: _filtro == e,
                    onTap: () => _filtrar(e),
                    child: Row(
                      children: [
                        DespachoPunto(e.color),
                        const SizedBox(width: 8),
                        Expanded(child: Text(e.titulo, style: theme.textTheme.bodyMedium)),
                        Text(
                          entero(data.estados[e] ?? 0),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _modalidades(ResumenDespachos data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = data.modalidades.values.fold<int>(0, (s, n) => s + n);
    return DespachoCaja(
      titulo: 'Modalidad de entrega',
      icono: Icons.alt_route,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final m in ModalidadDespacho.values)
            DespachoFilaFiltro(
              activo: _modalidad == m,
              onTap: () => _filtrarModalidad(m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(m.icono, size: 18, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(child: Text(m.titulo, style: theme.textTheme.bodyMedium)),
                      Text(
                        entero(data.modalidades[m] ?? 0),
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  RankingBar(
                    fraction: total > 0 ? (data.modalidades[m] ?? 0) / total : 0,
                    color: despachoAzul,
                    height: 6,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(
              'Sobre ${entero(total)} pedidos preparados',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  Widget _evolucion(ResumenDespachos data) {
    final theme = Theme.of(context);
    final grupos = data.evolucion;
    // Por semana la etiqueta es "01/12 – 07/12": en el eje va el primer día y, al tocar, la semana completa.
    final etiquetas = [for (final g in grupos) g.etiqueta.split(' – ').first];
    return DespachoCaja(
      titulo: 'Evolución de despachos',
      icono: Icons.bar_chart,
      trailing: Text(
        'Por ${data.agrupado}',
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
      child: grupos.isEmpty
          ? const SizedBox(height: 120, child: Center(child: Text('Sin datos en el periodo')))
          : DespachoBarras(
              etiquetas: etiquetas,
              detalles: [for (final g in grupos) g.etiqueta],
              series: [
                SerieBarras(
                  nombre: 'Recibidos',
                  color: const Color(0xFF94A3B8),
                  valores: [for (final g in grupos) g.recibidos],
                ),
                SerieBarras(
                  nombre: 'Preparados',
                  color: const Color(0xFF0EA5E9),
                  valores: [for (final g in grupos) g.preparados],
                ),
                // En verde (pedido del cliente): de los recibidos en el grupo, cuántos ya se entregaron.
                SerieBarras(
                  nombre: 'Entregados',
                  color: const Color(0xFF16A34A),
                  valores: [for (final g in grupos) g.entregados],
                ),
              ],
            ),
    );
  }

  Widget _pedidos(ResumenDespachos data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final filtro = _filtro;
    final pedidos = [
      for (final p in data.pedidos)
        if ((filtro == _retrasados ? p.retrasado : filtro == null || p.estado == filtro) &&
            (_modalidad == null || p.modalidad == _modalidad))
          p,
    ];
    // Lo que filtra la lista, en el título ("Pedidos · Preparando · Delivery").
    final activos = [
      if (filtro == _retrasados) 'Retrasados' else if (filtro is EstadoDespacho) filtro.titulo,
      ?_modalidad?.lista,
    ];
    final visibles = _todos ? pedidos : pedidos.take(_primeros).toList();

    return Column(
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
                      ['Pedidos', ...activos].join(' · '),
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${entero(pedidos.length)} pedidos',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (activos.isNotEmpty)
                TextButton(
                  style: despachoEnlace(context),
                  onPressed: () => setState(() {
                    _filtro = null;
                    _modalidad = null;
                    _todos = false;
                  }),
                  child: const Text('Quitar filtros'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (pedidos.isEmpty)
          const AppEmptyState(
            icon: Icons.inbox_outlined,
            title: 'Sin pedidos',
            message: 'No hay pedidos con estos filtros en el periodo.',
          )
        else ...[
          for (final p in visibles)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: _tarjetaPedido(p, data.puedeAbrir)),
          if (pedidos.length > _primeros)
            DespachoVerMas(
              restantes: pedidos.length - _primeros,
              abierto: _todos,
              onTap: () => setState(() => _todos = !_todos),
            ),
        ],
      ],
    );
  }

  Widget _tarjetaPedido(PedidoReporte p, bool puedeAbrir) {
    final entregado = p.estado == EstadoDespacho.entregado;
    return AppListCard(
      title: '${p.documento} · ${p.venta}',
      lines: [
        p.cliente ?? 'Sin cliente',
        [p.modalidad?.lista ?? 'Sin modalidad', p.responsable ?? 'Sin responsable'].join(' · '),
        'Confirmado el ${fechaCorta(p.fecha)}',
      ],
      trailingTitle: p.minutos == null ? '—' : tiempoDespacho(p.minutos!),
      // Del entregado, lo que tardó todo; de los demás, cuánto lleva en su etapa.
      trailingCaption: entregado ? 'En total' : 'En ${p.estado.titulo.toLowerCase()}',
      footer: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          DespachoPildora.estado(p.estado),
          if (p.retrasado) const DespachoPildora(texto: 'Retrasado', color: despachoRojo, icono: Icons.schedule),
        ],
      ),
      footerOnRight: true,
      // El documento de la venta se abre como en Documentos (no el jefe de almacén, el auxiliar ni el chofer).
      onTap: puedeAbrir ? () => _abrirDocumento(p) : null,
    );
  }
}
