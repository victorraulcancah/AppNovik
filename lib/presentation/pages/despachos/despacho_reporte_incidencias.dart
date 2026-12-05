import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/entities/despacho_reporte_entity.dart';
import '../../../domain/repositories/despacho_reporte_repository.dart';
import '../../components/components.dart';
import '../../widgets/report_rankings.dart' show RankingBar;
import 'despacho_reporte_widgets.dart';

/// Reporte de despachos → Incidencias (pedido del cliente): los totales por estado (también filtran), los principales
/// motivos (al tocarlos, filtran) y el listado; cada incidencia abre su detalle, donde quien puede resolver la pasa a
/// "En revisión" o "Resuelta" con la solución. El filtro lo aplica el servidor: los totales y los motivos siempre
/// cuentan todas las del periodo.
class DespachoReporteIncidencias extends StatefulWidget {
  final PeriodoMeses periodo;

  const DespachoReporteIncidencias({super.key, required this.periodo});

  @override
  State<DespachoReporteIncidencias> createState() => _DespachoReporteIncidenciasState();
}

class _DespachoReporteIncidenciasState extends State<DespachoReporteIncidencias> {
  static const _primeros = 20;

  IncidenciasReporte? _data;
  String? _error;
  bool _cargando = false;
  int _pedido = 0;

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
    if (data == null) return DespachoCargando(error: _cargando ? null : _error, onRetry: _cargar);

    return Column(
      children: [
        SizedBox(height: 2, child: _cargando ? const LinearProgressIndicator(minHeight: 2) : null),
        Expanded(
          child: RefreshIndicator(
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

  /// Detalle de la incidencia (pedido del cliente): pedido, motivo, quién la registró, etapa, estado y tiempo, y la
  /// solución. Quien resuelve puede pasarla a "En revisión" o "Resuelta" (la solución es obligatoria al resolver).
  Future<void> _detalle(IncidenciaDespacho i, bool puedeResolver) async {
    final repo = context.read<DespachoReporteRepository>();
    final formKey = GlobalKey<FormState>();
    final estado = ValueNotifier<EstadoIncidencia>(i.estado);
    final solucion = TextEditingController(text: i.solucion ?? '');
    final error = ValueNotifier<String?>(null);
    String? mensaje;

    Future<void> guardar() async {
      error.value = null;
      final texto = solucion.text.trim();
      final result = await repo.actualizarIncidencia(
        id: i.id,
        estado: estado.value,
        solucion: texto.isEmpty ? null : texto,
      );
      if (result.isLeft) {
        if (mounted) revisarSesion(context, result.left);
        error.value = result.left.message;
        // El modal sigue abierto con el motivo del servidor.
        throw Exception(result.left.message);
      }
      mensaje = estado.value == EstadoIncidencia.resuelta ? 'Incidencia resuelta' : 'Incidencia actualizada';
    }

    final ok = await showAppModal(
      context,
      title: 'Incidencia ${i.codigo}',
      subtitle: i.motivoTexto,
      icon: Icons.report_problem_outlined,
      formKey: puedeResolver ? formKey : null,
      error: error,
      primaryLabel: puedeResolver ? 'Guardar' : null,
      secondaryLabel: 'Cerrar',
      onPrimary: puedeResolver ? guardar : null,
      // Se liberan cuando la ventana termina de cerrarse (sigue dibujada durante la salida).
      child: AppDisposer(
        onDispose: [estado.dispose, solucion.dispose, error.dispose],
        child: _DetalleIncidencia(incidencia: i, puedeResolver: puedeResolver, estado: estado, solucion: solucion),
      ),
    );
    if (ok == true && mounted) {
      avisar(context, mensaje ?? 'Incidencia actualizada');
      _cargar();
    }
  }
}

class _DetalleIncidencia extends StatelessWidget {
  final IncidenciaDespacho incidencia;
  final bool puedeResolver;
  final ValueNotifier<EstadoIncidencia> estado;
  final TextEditingController solucion;

  const _DetalleIncidencia({
    required this.incidencia,
    required this.puedeResolver,
    required this.estado,
    required this.solucion,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final i = incidencia;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDetailRow(label: 'Pedido', value: i.documento),
        AppDetailRow(label: 'Motivo', value: i.motivoTexto),
        AppDetailRow(label: 'Registrado por', value: i.registradoPor),
        AppDetailRow(label: 'Fecha', value: fechaHora(i.fecha)),
        AppDetailRow(label: 'Etapa', value: i.etapa.etiqueta),
        AppDetailRow(label: 'Estado', valueWidget: DespachoPildora.incidencia(i.estado)),
        AppDetailRow(
          label: i.estado == EstadoIncidencia.resuelta ? 'Tiempo hasta resolver' : 'Tiempo transcurrido',
          value: tiempoDespacho(i.minutos),
        ),
        if (i.comentario != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.chat_bubble_outline, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(child: Text(i.comentario!, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Divider(height: 1),
        const SizedBox(height: 16),
        if (!puedeResolver) ...[
          Text(
            'Solución${i.resueltoPor != null ? ' (resuelta por ${i.resueltoPor})' : ''}',
            style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            i.solucion ?? 'Pendiente de registrar la solución.',
            style: theme.textTheme.bodyMedium?.copyWith(color: i.solucion == null ? scheme.onSurfaceVariant : null),
          ),
        ] else
          ValueListenableBuilder<EstadoIncidencia>(
            valueListenable: estado,
            builder: (context, actual, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Estado', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SegmentedButton<EstadoIncidencia>(
                  showSelectedIcon: false,
                  selected: {actual},
                  onSelectionChanged: (s) => estado.value = s.first,
                  segments: [for (final e in EstadoIncidencia.values) ButtonSegment(value: e, label: Text(e.titulo))],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: solucion,
                  maxLines: 3,
                  maxLength: 300,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText:
                        'Solución${actual == EstadoIncidencia.resuelta ? ' *' : ''}'
                        '${i.resueltoPor != null ? ' (resuelta por ${i.resueltoPor})' : ''}',
                    hintText: 'Pendiente de registrar la solución.',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) =>
                      actual == EstadoIncidencia.resuelta && (v ?? '').trim().isEmpty ? 'Escribe la solución' : null,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
