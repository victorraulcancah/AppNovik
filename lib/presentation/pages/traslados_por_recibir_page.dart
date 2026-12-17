import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/traslado_por_recibir_entity.dart';
import '../components/components.dart';
import '../providers/traslados_por_recibir_provider.dart';
import '../utils/success_snack.dart';

const _celeste = Color(0xFF1D4ED8);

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

/// `GUSTAVO MIRANDA` → `Gustavo Miranda`: la muestra escribe los almacenes y la persona así, y llegan en mayúsculas.
String _nombrePropio(String texto) => texto
    .split(' ')
    .map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1).toLowerCase())
    .join(' ');

/// Un traslado, como la muestra del cliente (16/12): documento y fecha, origen → destino, quién lo registró, sus
/// productos (se abren al tocarlo), los totales y sus dos acciones.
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
    final oscuro = theme.brightness == Brightness.dark;
    final azul = oscuro ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
    final rojo = oscuro ? const Color(0xFFF87171) : const Color(0xFFBE2A2E);
    final gris = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final fuerte = TextStyle(fontWeight: FontWeight.w700, color: scheme.onSurface);
    const raya = Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1));
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    final letraBoton = theme.textTheme.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w600);
    final sinRechazo = enviando || t.conRecibidos;

    Widget almacen(String rotulo, String nombre, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 3),
          Text(
            _nombrePropio(nombre),
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );

    return Material(
      color: scheme.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        t.documento,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: azul),
                      ),
                    ),
                    if (fecha != null) Text(fecha!, style: gris),
                    const SizedBox(width: 8),
                    Icon(abierto ? Icons.expand_less : Icons.expand_more, size: 22, color: scheme.onSurface),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(color: scheme.surfaceContainerLow, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  almacen('Origen', t.origen, scheme.onSurface),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_forward, size: 18, color: scheme.onSurfaceVariant),
                  ),
                  almacen('Destino', t.destino, azul),
                ],
              ),
            ),
            if (abierto) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.person_outline, size: 20, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t.registradoPor == null ? '-' : _nombrePropio(shortPersonName(t.registradoPor)), style: gris)),
                ],
              ),
              raya,
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [Text('Producto', style: gris), Text('Cantidad', style: gris)],
              ),
              for (final p in t.productos)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.inventory_2_outlined, size: 22, color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.codigo,
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [p.categoria ?? p.descripcion, if (p.marca != null) p.marca!].join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatQuantity(p.cantidad),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            raya,
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text.rich(
                  TextSpan(text: 'Productos: ', children: [TextSpan(text: '${t.productos.length}', style: fuerte)]),
                  style: gris,
                ),
                Text.rich(
                  TextSpan(text: 'Total unidades: ', children: [TextSpan(text: formatQuantity(t.unidades), style: fuerte)]),
                  style: gris,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: t.conRecibidos ? 'Ya se recibieron productos de este traslado' : '',
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: rojo,
                        minimumSize: const Size.fromHeight(48),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        side: BorderSide(color: sinRechazo ? scheme.outlineVariant : rojo.withValues(alpha: 0.35)),
                        shape: forma,
                        textStyle: letraBoton,
                      ),
                      onPressed: sinRechazo ? null : onRechazar,
                      // Con letra grande se achica en vez de partirse en dos líneas.
                      child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Rechazar', maxLines: 1)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1751CF),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      shape: forma,
                      textStyle: letraBoton,
                    ),
                    onPressed: enviando ? null : onRecibir,
                    child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Recibir traslado', maxLines: 1)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
