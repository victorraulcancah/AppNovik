import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/traslado_por_recibir_entity.dart';
import '../components/components.dart';
import '../providers/traslados_por_recibir_provider.dart';
import '../utils/success_snack.dart';

const _celeste = Color(0xFF0284C7);

/// "Traslados por recibir" de la web (pedido del cliente, 15/12): el almacén de destino recibe cada traslado completo o
/// lo rechaza con un comentario; al rechazarlo el stock vuelve al almacén de origen y el comentario queda en el
/// documento. Se abre desde el botón "Por recibir" de Transferir stock.
class TrasladosPorRecibirPage extends StatefulWidget {
  const TrasladosPorRecibirPage({super.key});

  @override
  State<TrasladosPorRecibirPage> createState() => _TrasladosPorRecibirPageState();
}

class _TrasladosPorRecibirPageState extends State<TrasladosPorRecibirPage> {
  static const _todos = 0;
  static final _dia = DateFormat('dd/MM/yyyy');

  int _almacen = _todos;

  /// El traslado con sus productos a la vista: el primero al abrir, como en la web (`-1`, ninguno).
  int? _abierto;
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TrasladosPorRecibirProvider>().cargar();
    });
  }

  void _snack(String mensaje) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(mensaje)));

  /// Sin nada por recibir ya no hay a qué volver a mirar: se regresa a Transferir stock (como la ventana de la web).
  void _cerrarSiNoQueda() {
    if (mounted && context.read<TrasladosPorRecibirProvider>().traslados.isEmpty) Navigator.of(context).pop();
  }

  Future<void> _recibir(TrasladoPorRecibir t) async {
    final p = context.read<TrasladosPorRecibirProvider>();
    final ok = await showAppConfirm(
      context,
      title: 'Recibir ${t.documento}',
      subtitle: '${t.origen} → ${t.destino}',
      message: 'Se recibe completo en ${t.destino}: ${t.productos.length} '
          '${t.productos.length == 1 ? 'producto' : 'productos'}, ${formatQuantity(t.unidades)} unidades.',
      confirmLabel: 'Recibir',
      tone: AppModalTone.normal,
    );
    if (!ok || !mounted) return;
    setState(() => _enviando = true);
    final error = await p.recibir(t);
    if (!mounted) return;
    setState(() => _enviando = false);
    if (error != null) return _snack(error);
    showSuccessSnack(context, '${t.documento} recibido');
    _cerrarSiNoQueda();
  }

  Future<void> _rechazar(TrasladoPorRecibir t) async {
    final p = context.read<TrasladosPorRecibirProvider>();
    var comentario = '';
    final error = ValueNotifier<String?>(null);
    final formKey = GlobalKey<FormState>();
    final result = await showAppModal(
      context,
      title: 'Rechazar ${t.documento}',
      subtitle: '${t.origen} → ${t.destino}',
      icon: Icons.highlight_off,
      tone: AppModalTone.danger,
      primaryLabel: 'Rechazar',
      formKey: formKey,
      error: error,
      onPrimary: () async {
        error.value = null;
        final motivo = await p.rechazar(t, comentario);
        if (motivo != null) {
          error.value = motivo;
          throw Exception(motivo);
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'El stock vuelve a ${t.origen}. El comentario queda guardado en el documento del traslado.',
          ),
          const SizedBox(height: 16),
          _CampoMotivo(onChanged: (texto) => comentario = texto),
        ],
      ),
    );
    error.dispose();
    if (result != true || !mounted) return;
    showSuccessSnack(context, '${t.documento} rechazado: el stock volvió a ${t.origen}');
    _cerrarSiNoQueda();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrasladosPorRecibirProvider>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    // Los almacenes de destino que tienen algo por recibir, para el filtro.
    final destinos = <int, String>{for (final t in p.traslados) t.destinoId: t.destino};
    final almacen = destinos.containsKey(_almacen) ? _almacen : _todos;
    final lista = almacen == _todos ? p.traslados : [for (final t in p.traslados) if (t.destinoId == almacen) t];
    final abierto = _abierto ?? (lista.isEmpty ? null : lista.first.id);

    return Scaffold(
      appBar: AppBar(title: const Text('Traslados por recibir')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Gestiona la recepción de productos entre almacenes.',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  AppDropdownField<int>(
                    key: ValueKey('almacen-$almacen'),
                    label: 'Almacén de destino',
                    value: almacen,
                    items: [
                      const DropdownMenuItem(value: _todos, child: Text('Todos los almacenes')),
                      for (final e in destinos.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (id) => setState(() => _almacen = id ?? _todos),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Text('Pendientes de recepción', style: theme.textTheme.bodyMedium),
                        const SizedBox(width: 8),
                        Text(
                          '${lista.length}',
                          style: theme.textTheme.titleMedium?.copyWith(color: _celeste, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: p.traslados.isEmpty && p.loading
                  ? const AppSkeletonList()
                  : p.traslados.isEmpty && p.error != null
                  ? AppEmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'No se pudieron cargar los traslados',
                      message: p.error,
                      action: AppButton(label: 'Reintentar', icon: Icons.refresh, onPressed: p.cargar),
                    )
                  : RefreshIndicator(
                      onRefresh: p.cargar,
                      child: lista.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                SizedBox(height: 32),
                                AppEmptyState(
                                  icon: Icons.inventory_2_outlined,
                                  title: 'No hay traslados por recibir',
                                  message: 'Los traslados hacia tus almacenes aparecen aquí hasta recibirlos.',
                                ),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                              itemCount: lista.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (context, i) {
                                final t = lista[i];
                                return _TrasladoCard(
                                  key: ValueKey('traslado-${t.id}'),
                                  traslado: t,
                                  fecha: t.fecha == null ? null : _dia.format(t.fecha!),
                                  abierto: t.id == abierto,
                                  enviando: _enviando,
                                  onToggle: () => setState(() => _abierto = t.id == abierto ? -1 : t.id),
                                  onRecibir: () => _recibir(t),
                                  onRechazar: () => _rechazar(t),
                                );
                              },
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// El motivo del rechazo. Es su propio widget para que el campo suelte su controlador cuando la ventana termina de
/// cerrarse, no antes (con la ventana saliendo todavía se dibuja).
class _CampoMotivo extends StatefulWidget {
  final ValueChanged<String> onChanged;
  const _CampoMotivo({required this.onChanged});

  @override
  State<_CampoMotivo> createState() => _CampoMotivoState();
}

class _CampoMotivoState extends State<_CampoMotivo> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    key: const ValueKey('comentario-rechazo'),
    controller: _controller,
    minLines: 3,
    maxLines: 4,
    maxLength: 500,
    textCapitalization: TextCapitalization.sentences,
    onChanged: widget.onChanged,
    validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe por qué se rechaza' : null,
    decoration: const InputDecoration(labelText: '¿Por qué se rechaza?', alignLabelWithHint: true),
  );
}

/// Un traslado: documento y fecha, origen → destino, sus productos (se abren al tocarlo) y sus dos acciones.
class _TrasladoCard extends StatelessWidget {
  final TrasladoPorRecibir traslado;
  final String? fecha;
  final bool abierto;
  final bool enviando;
  final VoidCallback onToggle;
  final VoidCallback onRecibir;
  final VoidCallback onRechazar;

  const _TrasladoCard({
    super.key,
    required this.traslado,
    required this.fecha,
    required this.abierto,
    required this.enviando,
    required this.onToggle,
    required this.onRecibir,
    required this.onRechazar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final t = traslado;
    final tenue = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    return Material(
      color: scheme.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(abierto ? Icons.expand_more : Icons.chevron_right, size: 20, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        t.documento,
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: _celeste),
                      ),
                    ),
                    if (fecha != null) Text(fecha!, style: tenue),
                  ],
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(t.origen, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.arrow_forward, size: 16, color: scheme.onSurfaceVariant),
                ),
                Expanded(
                  child: Text(
                    t.destino,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            if (abierto) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: Text('Registrado por: ${t.registradoPor ?? '-'}', style: tenue)),
                  const AppStatusBadge(label: 'Pendiente', tone: AppBadgeTone.warning),
                ],
              ),
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1)),
              for (final p in t.productos)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.descripcion,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            Text([p.codigo, if (p.marca != null) p.marca!].join(' · '), style: tenue),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatQuantity(p.cantidad),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1)),
            Text(
              'Productos: ${t.productos.length} · Unidades: ${formatQuantity(t.unidades)}',
              style: tenue,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: t.conRecibidos ? 'Ya se recibieron productos de este traslado' : '',
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.error,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                        onPressed: enviando || t.conRecibidos ? null : onRechazar,
                        icon: const Icon(Icons.highlight_off, size: 18),
                        // Con letra grande se achica en vez de partirse en dos líneas.
                        label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Rechazar traslado', maxLines: 1)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 120,
                  child: AppButton(label: 'Recibir', onPressed: enviando ? null : onRecibir),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
