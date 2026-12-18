import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/entities/despacho_reporte_entity.dart';
import '../../../domain/repositories/despacho_reporte_repository.dart';
import '../../components/components.dart';
import '../../widgets/report_rankings.dart' show RankingBar;
import 'despacho_incidencia_sheet.dart' show showResolverIncidencia;
import 'despacho_reporte_widgets.dart';

/// Reporte de despachos → Incidencias (pedido del cliente): los totales por estado (también filtran), los principales
/// motivos (al tocarlos, filtran) y el listado; cada incidencia abre "Resolver incidencia" (o su detalle, si ya está
/// resuelta o el usuario no resuelve). El filtro lo aplica el servidor: los totales y los motivos siempre cuentan todas
/// las del periodo (o, con el selector de arriba, solo las de los auxiliares o los choferes: pedido del cliente, 18/12).
class DespachoReporteIncidencias extends StatefulWidget {
  final PeriodoMeses periodo;

  /// Con cuáles abre: las de los auxiliares, las de los choferes o, sin elegir, todas.
  final TipoProductividad? tipo;

  const DespachoReporteIncidencias({super.key, required this.periodo, this.tipo});

  @override
  State<DespachoReporteIncidencias> createState() => _DespachoReporteIncidenciasState();
}

class _DespachoReporteIncidenciasState extends State<DespachoReporteIncidencias> {
  static const _primeros = 20;

  IncidenciasReporte? _data;
  String? _error;
  bool _cargando = false;
  int _pedido = 0;

  late TipoProductividad? _tipo = widget.tipo;
  EstadoIncidencia? _estado;
  String? _motivo;
  bool _todos = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargar());
  }

  @override
  void didUpdateWidget(DespachoReporteIncidencias old) {
    super.didUpdateWidget(old);
    if (old.periodo != widget.periodo) _cargar();
  }

  Future<void> _cargar() async {
    if (!mounted) return;
    final pedido = ++_pedido;
    setState(() {
      _cargando = true;
      _error = null;
    });
    final result = await context.read<DespachoReporteRepository>().getIncidencias(
      periodo: widget.periodo,
      estado: _estado,
      motivo: _motivo,
      tipo: _tipo,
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
      (data) => setState(() {
        _cargando = false;
        _data = data;
        _todos = false;
      }),
    );
  }

  void _filtrarTipo(TipoProductividad? tipo) {
    if (tipo == _tipo) return;
    setState(() {
      _tipo = tipo;
      // Cada parte tiene sus motivos: el elegido puede no estar en la otra.
      _motivo = null;
    });
    _cargar();
  }

  void _filtrarEstado(EstadoIncidencia? estado) {
    setState(() => _estado = _estado == estado ? null : estado);
    _cargar();
  }

  void _filtrarMotivo(String? motivo) {
    setState(() => _motivo = _motivo == motivo ? null : motivo);
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: DespachoAncho(
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<TipoProductividad?>(
                showSelectedIcon: false,
                selected: {_tipo},
                onSelectionChanged: (s) => _filtrarTipo(s.first),
                segments: [
                  const ButtonSegment(value: null, label: Text('Todas')),
                  for (final t in TipoProductividad.values) ButtonSegment(value: t, label: Text(t.label)),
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
                      for (final hijo in [_totales(data), _motivos(data), _listado(data)])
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

  Widget _totales(IncidenciasReporte data) {
    const gris = Color(0xFF64748B);
    return DespachoGrillaCifras(
      columnasTablet: 4,
      cifras: [
        DespachoCifra(
          titulo: 'Total',
          icono: Icons.assignment_outlined,
          valor: data.total,
          color: gris,
          // "Total" quita el filtro de estado.
          activo: _estado == null,
          onTap: () => _filtrarEstado(null),
        ),
        for (final e in EstadoIncidencia.values)
          DespachoCifra(
            titulo: switch (e) {
              EstadoIncidencia.pendiente => 'Pendientes',
              EstadoIncidencia.resuelta => 'Resueltas',
              EstadoIncidencia.enRevision => e.titulo,
            },
            icono: e.icono,
            valor: data.porEstado[e] ?? 0,
            color: e.color,
            numeroEnColor: true,
            activo: _estado == e,
            onTap: () => _filtrarEstado(e),
          ),
      ],
    );
  }

  Widget _motivos(IncidenciasReporte data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maximo = data.motivos.fold<int>(1, (m, x) => x.total > m ? x.total : m);
    return DespachoCaja(
      titulo: 'Principales motivos',
      icono: Icons.category_outlined,
      trailing: _motivo == null
          ? null
          : TextButton(
              style: despachoEnlace(context),
              onPressed: () => _filtrarMotivo(null),
              child: const Text('Ver todos'),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final m in data.motivos)
            DespachoFilaFiltro(
              activo: _motivo == m.value,
              onTap: () => _filtrarMotivo(m.value),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(m.label, style: theme.textTheme.bodyMedium)),
                      Text(entero(m.total), style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                      Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
                    ],
                  ),
                  const SizedBox(height: 6),
                  RankingBar(fraction: m.total / maximo, color: despachoAzul, height: 6),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _listado(IncidenciasReporte data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final estado = _estado;
    final motivo = data.motivos.where((m) => m.value == _motivo).map((m) => m.label).firstOrNull;
    final plural = switch (estado) {
      null => 'Todas',
      EstadoIncidencia.pendiente => 'Pendientes',
      EstadoIncidencia.enRevision => 'En revisión',
      EstadoIncidencia.resuelta => 'Resueltas',
    };
    final subtitulo = '$plural · ${motivo ?? 'Todos los motivos'}';
    final visibles = _todos ? data.listado : data.listado.take(_primeros).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Listado de incidencias', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        Text(subtitulo, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        if (data.listado.isEmpty)
          const AppEmptyState(icon: Icons.inbox_outlined, title: 'No hay incidencias')
        else ...[
          for (final i in visibles)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppListCard(
                title: i.motivoTexto,
                lines: [
                  'Pedido ${i.documento} · ${i.codigo}',
                  if (i.comentario != null) '“${i.comentario}”',
                  '${i.etapa.etiqueta} · ${i.registradoPor} · ${fechaHora(i.fecha)}',
                  if (i.solucion != null) 'Solución: ${i.solucion}',
                ],
                trailingTitle: tiempoDespacho(i.minutos),
                trailingCaption: i.estado == EstadoIncidencia.resuelta ? 'Hasta resolver' : 'Transcurrido',
                footer: DespachoPildora.incidencia(i.estado),
                footerOnRight: true,
                onTap: () => _detalle(i, data.puedeResolver),
              ),
            ),
          if (data.listado.length > _primeros)
            DespachoVerMas(
              restantes: data.listado.length - _primeros,
              abierto: _todos,
              onTap: () => setState(() => _todos = !_todos),
            ),
        ],
      ],
    );
  }

  /// "Resolver incidencia" (video "resolver incidencias" del 05/12): la misma ventana de la lista de despachos. Quien
  /// no resuelve, o si ya está resuelta, ve su detalle.
  Future<void> _detalle(IncidenciaDespacho i, bool puedeResolver) async {
    final resuelta = await showResolverIncidencia(context, incidencia: i, puedeResolver: puedeResolver);
    if (resuelta && mounted) _cargar();
  }
}
