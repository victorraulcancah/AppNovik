import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/repositories/despacho_repository.dart';
import '../../components/components.dart';
import '../../utils/success_snack.dart';

/// Píldora del estado de una incidencia con su color (Pendiente, En revisión, Resuelta).
class EstadoIncidenciaBadge extends StatelessWidget {
  final EstadoIncidencia estado;
  const EstadoIncidenciaBadge({super.key, required this.estado});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hsl = HSLColor.fromColor(estado.color);
    final texto = hsl.withLightness(dark ? 0.72 : 0.32).toColor();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: estado.color.withValues(alpha: dark ? 0.18 : 0.08),
        border: Border.all(color: estado.color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        estado.titulo,
        style: TextStyle(color: texto, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Campo de texto de las ventanas del módulo: etiqueta, ejemplo y contador de caracteres (como los de la web).
class DespachoCampoTexto extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final int maxLines;
  final int? maxLength;
  final bool enabled;
  final String? Function(String?)? validator;

  const DespachoCampoTexto({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.maxLines = 1,
    this.maxLength,
    this.enabled = true,
    this.validator,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    enabled: enabled,
    minLines: 1,
    maxLines: maxLines,
    maxLength: maxLength,
    textCapitalization: TextCapitalization.sentences,
    validator: validator,
    decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: maxLines > 1),
  );
}

final _fechaCorta = DateFormat('dd/MM h:mm a', 'es');

String _fecha(DateTime? d) => d == null ? '' : _fechaCorta.format(d);

/// Registrar una incidencia del pedido (pedido del cliente): desde el ⋮ de la lista y desde la preparación, sin
/// cerrarla. Mientras se prepara (o ya está listo) salen los motivos de almacén; en camino, los del reparto. Arriba se
/// ven las que ya tiene el pedido. Devuelve `true` si se registró.
Future<bool> showRegistrarIncidencia(BuildContext context, {required int saleId, required String documento}) async {
  final repo = context.read<DespachoRepository>();
  final motivo = ValueNotifier<String?>(null);
  final comentario = TextEditingController();
  final error = ValueNotifier<String?>(null);
  final listo = ValueNotifier<bool>(false);
  final datos = repo.getIncidencias(saleId: saleId);

  final result = await showAppModal(
    context,
    title: 'Registrar incidencia',
    subtitle: documento,
    icon: Icons.warning_amber_rounded,
    tone: AppModalTone.normal,
    primaryLabel: 'Registrar incidencia',
    primaryEnabled: listo,
    error: error,
    fixedHeight: true,
    onPrimary: () async {
      error.value = null;
      final r = await repo.registrarIncidencia(saleId: saleId, motivo: motivo.value!, comentario: comentario.text);
      if (r.isLeft) {
        error.value = r.left.message;
        throw Exception(r.left.message);
      }
    },
    child: FutureBuilder(
      future: datos,
      builder: (context, snap) {
        if (!snap.hasData) return const AppSkeletonForm();
        final r = snap.data!;
        if (r.isLeft) {
          return AppEmptyState(icon: Icons.cloud_off_outlined, title: 'No se pudo cargar', message: r.left.message);
        }
        final info = r.right;
        return ValueListenableBuilder<String?>(
          valueListenable: motivo,
          builder: (context, elegido, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (info.incidencias.isNotEmpty) ...[
                _IncidenciasResumen(incidencias: info.incidencias),
                const SizedBox(height: 16),
              ],
              if (info.motivos.isEmpty)
                Text(
                  'En este estado el pedido no admite incidencias.',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                )
              else ...[
                const AppSectionTitle('Motivo'),
                RadioGroup<String>(
                  groupValue: elegido,
                  onChanged: (v) {
                    motivo.value = v;
                    listo.value = v != null;
                  },
                  child: Column(
                    children: [
                      for (final m in info.motivos)
                        RadioListTile<String>(
                          value: m.value,
                          title: Text(m.label),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                DespachoCampoTexto(
                  controller: comentario,
                  label: 'Comentario (opcional)',
                  hint: 'Qué pasó, qué producto, etc.',
                  maxLines: 3,
                  maxLength: 300,
                ),
              ],
            ],
          ),
        );
      },
    ),
  );
  motivo.dispose();
  error.dispose();
  listo.dispose();
  comentario.dispose();
  if (result == true && context.mounted) showSuccessSnack(context, 'Incidencia registrada');
  return result == true;
}

/// Las incidencias que ya tiene el pedido, en pequeño, sobre el formulario.
class _IncidenciasResumen extends StatelessWidget {
  final List<IncidenciaDespacho> incidencias;
  const _IncidenciasResumen({required this.incidencias});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Incidencias del pedido', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          for (final i in incidencias)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(child: Text('${i.motivoTexto} · ${_fecha(i.fecha)}', style: const TextStyle(fontSize: 13))),
                  const SizedBox(width: 8),
                  EstadoIncidenciaBadge(estado: i.estado),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Las incidencias de un pedido, para darles solución desde la lista (pedido del cliente: "Incidencias abiertas"
/// junto a "Todos"). Arriba las abiertas; al tocar una se abre su detalle, donde se pasa a "En revisión" o "Resuelta"
/// con la solución. Quien no resuelve incidencias solo las mira. Devuelve `true` si cambió alguna.
Future<bool> showIncidenciasPedido(
  BuildContext context, {
  required int saleId,
  required String documento,
  required bool puedeResolver,
}) async {
  final repo = context.read<DespachoRepository>();
  final cambio = ValueNotifier<bool>(false);
  await showAppModal(
    context,
    title: 'Incidencias',
    subtitle: documento,
    icon: Icons.warning_amber_rounded,
    primaryLabel: null,
    secondaryLabel: 'Cerrar',
    fixedHeight: true,
    child: _IncidenciasPedidoBody(repo: repo, saleId: saleId, puedeResolver: puedeResolver, cambio: cambio),
  );
  final hubo = cambio.value;
  cambio.dispose();
  return hubo;
}

class _IncidenciasPedidoBody extends StatefulWidget {
  final DespachoRepository repo;
  final int saleId;
  final bool puedeResolver;
  final ValueNotifier<bool> cambio;

  const _IncidenciasPedidoBody({
    required this.repo,
    required this.saleId,
    required this.puedeResolver,
    required this.cambio,
  });

  @override
  State<_IncidenciasPedidoBody> createState() => _IncidenciasPedidoBodyState();
}

class _IncidenciasPedidoBodyState extends State<_IncidenciasPedidoBody> {
  List<IncidenciaDespacho>? _lista;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final r = await widget.repo.getIncidencias(saleId: widget.saleId);
    if (!mounted) return;
    setState(() {
      if (r.isLeft) {
        _error = r.left.message;
      } else {
        // Las abiertas primero (pendientes y en revisión), luego las resueltas; dentro, las más nuevas arriba.
        _lista = [...r.right.incidencias]
          ..sort(
            (a, b) => (a.estado == EstadoIncidencia.resuelta ? 1 : 0) - (b.estado == EstadoIncidencia.resuelta ? 1 : 0),
          );
        _error = null;
      }
    });
  }

  Future<void> _abrir(IncidenciaDespacho i) async {
    final cambio = await showDetalleIncidencia(context, incidencia: i, soloVer: !widget.puedeResolver);
    if (cambio) {
      widget.cambio.value = true;
      await _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_error != null) {
      return AppEmptyState(icon: Icons.cloud_off_outlined, title: 'No se pudo cargar', message: _error);
    }
    final lista = _lista;
    if (lista == null) return const AppSkeletonList();
    if (lista.isEmpty) {
      return const AppEmptyState(icon: Icons.inbox_outlined, title: 'El pedido no tiene incidencias.');
    }
    final abiertas = lista.where((i) => i.estado != EstadoIncidencia.resuelta).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          abiertas == 0
              ? 'Sin incidencias abiertas'
              : '$abiertas abierta${abiertas == 1 ? '' : 's'}'
                    '${widget.puedeResolver ? ' · toca una para darle solución' : ''}',
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (final i in lista)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: i.estado == EstadoIncidencia.resuelta
                  ? scheme.surfaceContainerHigh
                  : const Color(0xFFD97706).withValues(alpha: 0.08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: i.estado == EstadoIncidencia.resuelta
                      ? scheme.outlineVariant
                      : const Color(0xFFD97706).withValues(alpha: 0.35),
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _abrir(i),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                text: i.motivoTexto,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                                children: [
                                  TextSpan(
                                    text: ' · ${i.codigo}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w400,
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          EstadoIncidenciaBadge(estado: i.estado),
                        ],
                      ),
                      if (i.comentario != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          i.comentario!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        '${i.registradoPor} · ${i.etapa.etiqueta} · ${_fecha(i.fecha)} · ${tiempoDespacho(i.minutos)}'
                        '${i.solucion != null ? ' · ${i.solucion}' : ''}',
                        style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Detalle de una incidencia: sus datos y, para quien resuelve, el estado (Pendiente / En revisión / Resuelta) y la
/// solución (obligatoria al resolverla). Devuelve `true` si se guardó un cambio.
Future<bool> showDetalleIncidencia(
  BuildContext context, {
  required IncidenciaDespacho incidencia,
  bool soloVer = false,
}) async {
  final repo = context.read<DespachoRepository>();
  final estado = ValueNotifier<EstadoIncidencia>(incidencia.estado);
  final solucion = TextEditingController(text: incidencia.solucion ?? '');
  final error = ValueNotifier<String?>(null);
  final formKey = GlobalKey<FormState>();

  Widget dato(String et, Widget valor) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(et, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 2),
      valor,
    ],
  );

  final result = await showAppModal(
    context,
    title: 'Incidencia ${incidencia.codigo}',
    subtitle: incidencia.motivoTexto,
    icon: Icons.warning_amber_rounded,
    primaryLabel: soloVer ? null : 'Guardar',
    secondaryLabel: soloVer ? 'Cerrar' : 'Cancelar',
    formKey: soloVer ? null : formKey,
    error: error,
    onPrimary: () async {
      error.value = null;
      final r = await repo.actualizarIncidencia(id: incidencia.id, estado: estado.value.key, solucion: solucion.text);
      if (r.isLeft) {
        error.value = r.left.message;
        throw Exception(r.left.message);
      }
    },
    child: ValueListenableBuilder<EstadoIncidencia>(
      valueListenable: estado,
      builder: (context, actual, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              dato('Pedido', Text(incidencia.documento, style: const TextStyle(fontWeight: FontWeight.w600))),
              dato('Motivo', Text(incidencia.motivoTexto, style: const TextStyle(fontWeight: FontWeight.w600))),
              dato(
                'Registrado por',
                Text(incidencia.registradoPor, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              dato('Etapa', Text(incidencia.etapa.etiqueta, style: const TextStyle(fontWeight: FontWeight.w600))),
              dato('Estado', EstadoIncidenciaBadge(estado: incidencia.estado)),
              dato(
                incidencia.estado == EstadoIncidencia.resuelta ? 'Tiempo hasta resolver' : 'Tiempo transcurrido',
                Text(tiempoDespacho(incidencia.minutos), style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          if (incidencia.comentario != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(incidencia.comentario!),
            ),
          ],
          const SizedBox(height: 20),
          const AppSectionTitle('Estado'),
          SegmentedButton<EstadoIncidencia>(
            segments: [for (final e in EstadoIncidencia.values) ButtonSegment(value: e, label: Text(e.titulo))],
            selected: {actual},
            showSelectedIcon: false,
            onSelectionChanged: soloVer ? null : (s) => estado.value = s.first,
          ),
          const SizedBox(height: 16),
          DespachoCampoTexto(
            controller: solucion,
            enabled: !soloVer,
            label: 'Solución${incidencia.resueltoPor != null ? ' (resuelta por ${incidencia.resueltoPor})' : ''}',
            hint: 'Pendiente de registrar la solución.',
            maxLines: 3,
            maxLength: 300,
            validator: (v) =>
                actual == EstadoIncidencia.resuelta && (v ?? '').trim().isEmpty ? 'Escribe la solución' : null,
          ),
        ],
      ),
    ),
  );
  final resuelta = estado.value == EstadoIncidencia.resuelta;
  estado.dispose();
  solucion.dispose();
  error.dispose();
  if (result == true && context.mounted) {
    showSuccessSnack(context, resuelta ? 'Incidencia resuelta' : 'Incidencia actualizada');
  }
  return result == true;
}
