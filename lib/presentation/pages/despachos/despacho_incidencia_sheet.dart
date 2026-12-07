import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/repositories/despacho_repository.dart';
import '../../components/components.dart';
import '../../utils/success_snack.dart';
import 'despacho_almacen_comun.dart' show despachoDiaHora;
import 'despacho_incidencia_productos.dart';
import 'despacho_info_sheet.dart' show showDespachoInfo;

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

// "05/12 3:05 pm", como el resto del módulo. Sin pedir el idioma "es": la app no carga sus datos y la ventana
// salía en rojo (LocaleDataException).
String _fecha(DateTime? d) => d == null ? '' : despachoDiaHora(d);

/// Registrar una incidencia del pedido (pedido del cliente): desde el ⋮ de la lista y desde la preparación, sin
/// cerrarla. Mientras se prepara (o ya está listo) salen los motivos de almacén; en camino, los del reparto. Al
/// registrarla el pedido pasa a "Incidencias" y ahí no se registran otras hasta resolverla (por eso ya no se listan las
/// del pedido, video "resolver incidencias"). Devuelve `true` si se registró.
Future<bool> showRegistrarIncidencia(BuildContext context, {required int saleId, required String documento}) async {
  final repo = context.read<DespachoRepository>();
  final reporte = ReporteIncidencia();
  final error = ValueNotifier<String?>(null);
  final datos = repo.getIncidencias(saleId: saleId);

  final result = await showAppModal(
    context,
    title: 'Registrar incidencia',
    subtitle: documento,
    icon: Icons.warning_amber_rounded,
    tone: AppModalTone.normal,
    primaryLabel: 'Registrar incidencia',
    primaryEnabled: reporte.listo,
    error: error,
    fixedHeight: true,
    onPrimary: () async {
      error.value = null;
      final r = await repo.registrarIncidencia(
        saleId: saleId,
        motivo: reporte.motivo!,
        comentario: reporte.comentario.text,
        productos: reporte.productos,
        evidencia: reporte.evidencia,
      );
      if (r.isLeft) {
        error.value = r.left.message;
        throw Exception(r.left.message);
      }
    },
    child: AppDisposer(
      onDispose: [reporte.dispose, error.dispose],
      child: FutureBuilder(
        future: datos,
        builder: (context, snap) {
          if (!snap.hasData) return const AppSkeletonForm();
          final r = snap.data!;
          if (r.isLeft) {
            return AppEmptyState(icon: Icons.cloud_off_outlined, title: 'No se pudo cargar', message: r.left.message);
          }
          final info = r.right;
          reporte.cargar(info.productos);
          return ListenableBuilder(
            listenable: reporte,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (info.motivos.isEmpty)
                  Text(
                    'En este estado el pedido no admite incidencias.',
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  )
                else ...[
                  const AppSectionTitle('Motivo'),
                  RadioGroup<String>(
                    groupValue: reporte.motivo,
                    onChanged: (v) => reporte.cambiar(() => reporte.motivo = v),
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
                  // Producto dañado o faltante: qué códigos del pedido y cuántos (video del cliente del 07/12).
                  if (reporte.pideProductos) ProductosAfectadosForm(r: reporte),
                  const SizedBox(height: 12),
                  DespachoCampoTexto(
                    controller: reporte.comentario,
                    label: 'Comentario (opcional)',
                    hint: 'Describe lo ocurrido...',
                    maxLines: 3,
                    maxLength: 300,
                  ),
                  if (reporte.danado) ...[const SizedBox(height: 8), EvidenciaFotograficaCampo(r: reporte)],
                ],
              ],
            ),
          );
        },
      ),
    ),
  );
  if (result == true && context.mounted) {
    showSuccessSnack(context, 'Incidencia registrada: el pedido pasó a Incidencias');
  }
  return result == true;
}

/// Las incidencias de un pedido, para darles solución desde la lista (pedido del cliente: el chip "Incidencias" junto
/// a "Todos"). Arriba las abiertas; al tocar una se abre "Resolver incidencia" (video "resolver incidencias" del
/// 05/12). Quien no resuelve incidencias solo las mira. Devuelve `true` si cambió alguna.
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
    final cambio = await showResolverIncidencia(context, incidencia: i, puedeResolver: widget.puedeResolver);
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
    final porResolver = widget.puedeResolver && lista.any((i) => i.resolvible);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          abiertas == 0
              ? 'Sin incidencias abiertas'
              : '$abiertas abierta${abiertas == 1 ? '' : 's'}'
                    '${porResolver ? ' · toca una para darle solución' : ''}',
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

/// Ayuda bajo cada solución que lo necesita: qué pasa con el pedido.
const _ayudas = {
  'documento_reemplazado': 'El despacho original no continuará. Se conservará su historial.',
  'informacion_actualizada': 'Corrige la información de despacho y marca la verificación.',
};

/// La verificación que pide cada solución (la del documento reemplazado va con el nuevo documento).
const _verificaciones = {
  'documento_reemplazado': 'Anulación del documento original y reemplazo verificados',
  'informacion_actualizada': 'Información de despacho actualizada y validada',
  'persona_autorizada': 'Autorización del cliente verificada',
};

/// Lo que se va llenando en "Resolver incidencia".
class _Resolucion extends ChangeNotifier {
  SolucionIncidencia? elegida;
  bool verificado = false;
  DateTime? fecha;
  final observacion = TextEditingController();
  final nuevoDocumento = TextEditingController();
  final listo = ValueNotifier<bool>(false);

  void elegir(SolucionIncidencia? s) {
    elegida = s;
    verificado = false;
    fecha = null;
    listo.value = s != null;
    notifyListeners();
  }

  void cambiar(VoidCallback f) {
    f();
    notifyListeners();
  }

  @override
  void dispose() {
    observacion.dispose();
    nuevoDocumento.dispose();
    listo.dispose();
    super.dispose();
  }
}

/// Una incidencia en ventana flotante (pedido del cliente, video "resolver incidencias" del 05/12;
/// `modal-resolver-incidencia.tsx` de la web). Si está abierta y el usuario resuelve incidencias: "Resolver
/// incidencia", con las soluciones de su motivo, la observación y la acción que resulta (sigue en su etapa, regresa a
/// Listo con la nueva fecha, vuelve al vendedor o se cierra el despacho). Si no, su detalle: quién la registró, en qué
/// etapa y cómo se resolvió. Devuelve `true` si se resolvió.
Future<bool> showResolverIncidencia(
  BuildContext context, {
  required IncidenciaDespacho incidencia,
  required bool puedeResolver,
}) async {
  final repo = context.read<DespachoRepository>();
  final resolver = puedeResolver && incidencia.resolvible;
  final r = _Resolucion();
  final error = ValueNotifier<String?>(null);
  final formKey = GlobalKey<FormState>();
  String? mensaje;

  final result = await showAppModal(
    context,
    title: resolver ? 'Resolver incidencia' : 'Incidencia',
    subtitle: '${incidencia.codigo} · ${incidencia.motivoTexto}',
    icon: Icons.warning_amber_rounded,
    tone: AppModalTone.warning,
    primaryLabel: resolver ? 'Resolver incidencia' : null,
    secondaryLabel: resolver ? 'Cancelar' : 'Cerrar',
    primaryEnabled: resolver ? r.listo : null,
    formKey: resolver ? formKey : null,
    error: error,
    fixedHeight: true,
    onPrimary: !resolver
        ? null
        : () async {
            error.value = null;
            final s = r.elegida!;
            if (_verificaciones.containsKey(s.value) && !r.verificado) {
              error.value = 'Marca la verificación';
              throw StateError('Falta la verificación');
            }
            if (s.requiere == RequisitoSolucion.fecha && r.fecha == null) {
              error.value = 'Elige la nueva fecha de entrega';
              throw StateError('Falta la fecha');
            }
            final res = await repo.resolverIncidencia(
              id: incidencia.id,
              solucionTipo: s.value,
              observacion: r.observacion.text,
              nuevoDocumento: s.requiere == RequisitoSolucion.documento ? r.nuevoDocumento.text : null,
              verificado: _verificaciones.containsKey(s.value) ? r.verificado : null,
              fecha: s.requiere == RequisitoSolucion.fecha ? r.fecha : null,
            );
            if (res.isLeft) {
              error.value = res.left.message;
              throw Exception(res.left.message);
            }
            mensaje = 'Incidencia resuelta: ${s.accionTexto}';
          },
    child: AppDisposer(
      onDispose: [r.dispose, error.dispose],
      child: _ResolverIncidenciaBody(incidencia: incidencia, resolver: resolver, r: r),
    ),
  );
  if (result == true && context.mounted) showSuccessSnack(context, mensaje ?? 'Incidencia resuelta');
  return result == true;
}

class _ResolverIncidenciaBody extends StatelessWidget {
  final IncidenciaDespacho incidencia;
  final bool resolver;
  final _Resolucion r;

  const _ResolverIncidenciaBody({required this.incidencia, required this.resolver, required this.r});

  static final _dia = DateFormat('dd/MM/yyyy');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final i = incidencia;
    final fuerte = const TextStyle(fontWeight: FontWeight.w600);

    Widget dato(String et, Widget valor) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(et, style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
        const SizedBox(height: 2),
        valor,
      ],
    );

    Widget fila(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 16),
        Expanded(child: b),
      ],
    );

    return ListenableBuilder(
      listenable: r,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          fila(
            dato('Documento', Text(i.documento, style: fuerte.copyWith(color: scheme.primary))),
            dato('Despacho', Text(i.despacho ?? '—', style: fuerte.copyWith(color: scheme.primary))),
          ),
          const SizedBox(height: 12),
          fila(
            dato('Motivo de incidencia', Text(i.motivoTexto, style: fuerte)),
            dato(
              'Estado de la incidencia',
              Align(
                alignment: Alignment.centerLeft,
                child: EstadoIncidenciaBadge(estado: i.estado),
              ),
            ),
          ),
          const SizedBox(height: 12),
          fila(
            // Dónde estaba el pedido al registrarla (a donde vuelve si continúa).
            dato(
              resolver ? 'Estado del despacho' : 'Etapa',
              Text(i.etapa.etiqueta, style: fuerte.copyWith(color: i.etapa.color)),
            ),
            dato('Responsable de resolución', Text(i.responsable ?? '—', style: fuerte)),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (i.comentario != null) ...[Text(i.comentario!), const SizedBox(height: 4)],
                Text(
                  'Registrada por ${i.registradoPor} · ${_fecha(i.fecha)} · '
                  '${i.estado == EstadoIncidencia.resuelta ? 'resuelta en' : 'hace'} ${tiempoDespacho(i.minutos)}',
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          ProductosAfectadosDetalle(incidencia: i),
          const SizedBox(height: 16),
          if (resolver) ..._formulario(context) else ..._resultado(context, dato, fila),
        ],
      ),
    );
  }

  List<Widget> _formulario(BuildContext context) {
    final s = r.elegida;
    return [
      const AppSectionTitle('Solución aplicada'),
      RadioGroup<String>(
        groupValue: s?.value,
        onChanged: (v) => r.elegir(incidencia.soluciones.where((x) => x.value == v).firstOrNull),
        child: Column(
          children: [
            for (final o in incidencia.soluciones)
              RadioListTile<String>(value: o.value, title: Text(o.label), contentPadding: EdgeInsets.zero, dense: true),
          ],
        ),
      ),
      if (s?.requiere == RequisitoSolucion.documento) ...[
        const SizedBox(height: 8),
        DespachoCampoTexto(
          controller: r.nuevoDocumento,
          label: 'Nuevo documento de venta',
          hint: 'Ej. V001-7001',
          maxLength: 30,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nuevo documento' : null,
        ),
      ],
      if (s?.requiere == RequisitoSolucion.fecha) ...[
        const SizedBox(height: 8),
        AppPickerField(
          label: 'Nueva fecha de entrega',
          icon: Icons.event_outlined,
          value: r.fecha == null ? 'Elegir fecha' : _dia.format(r.fecha!),
          onTap: () => _elegirFecha(context),
        ),
      ],
      if (s != null && _verificaciones.containsKey(s.value))
        CheckboxListTile(
          value: r.verificado,
          onChanged: (v) => r.cambiar(() => r.verificado = v ?? false),
          title: Text(_verificaciones[s.value]!),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          dense: true,
        ),
      if (s?.value == 'informacion_actualizada')
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => showDespachoInfo(
              context,
              saleId: incidencia.saleId,
              documento: incidencia.documento,
              enIncidencia: true,
            ),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Editar información de despacho'),
          ),
        ),
      if (s != null && _ayudas.containsKey(s.value)) ...[
        const SizedBox(height: 4),
        Text(_ayudas[s.value]!, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
      const SizedBox(height: 12),
      DespachoCampoTexto(
        controller: r.observacion,
        label: 'Observaciones',
        hint: 'Describir la solución aplicada...',
        maxLines: 3,
        maxLength: 300,
        validator: (v) => (v ?? '').trim().isEmpty ? 'Describe la solución aplicada' : null,
      ),
      if (s != null) ...[
        const SizedBox(height: 8),
        _AccionResultante(accion: s.accion, texto: s.accionTexto, ayuda: s.accionAyuda),
      ],
    ];
  }

  List<Widget> _resultado(
    BuildContext context,
    Widget Function(String, Widget) dato,
    Widget Function(Widget, Widget) fila,
  ) {
    final i = incidencia;
    final scheme = Theme.of(context).colorScheme;
    final fuerte = const TextStyle(fontWeight: FontWeight.w600);
    final pequeno = TextStyle(fontSize: 12, color: scheme.onSurfaceVariant);
    final alVendedor = i.accion == AccionIncidencia.porConfirmar && i.estado != EstadoIncidencia.resuelta;
    return [
      if (i.estado == EstadoIncidencia.resuelta || i.solucionTipo != null) ...[
        fila(
          dato('Solución aplicada', Text(i.solucionTexto ?? '—', style: fuerte)),
          dato('Resuelta por', Text(i.resueltoPor ?? '—', style: fuerte)),
        ),
        if (i.nuevoDocumento != null || i.fechaReprogramada != null) ...[
          const SizedBox(height: 12),
          fila(
            i.nuevoDocumento != null
                ? dato('Nuevo documento de venta', Text(i.nuevoDocumento!, style: fuerte))
                : const SizedBox.shrink(),
            i.fechaReprogramada != null
                ? dato('Nueva fecha de entrega', Text(_dia.format(i.fechaReprogramada!), style: fuerte))
                : const SizedBox.shrink(),
          ),
        ],
        if (i.solucion != null) ...[const SizedBox(height: 12), dato('Observaciones', Text(i.solucion!))],
        if (i.accion != null && i.accionTexto != null) ...[
          const SizedBox(height: 12),
          _AccionResultante(accion: i.accion!, texto: i.accionTexto!),
        ],
        if (alVendedor) ...[
          const SizedBox(height: 8),
          Text('Se resuelve cuando el vendedor confirma de nuevo la información de despacho.', style: pequeno),
        ],
      ] else
        Text(
          i.despachoEstado == EstadoDespacho.porConfirmar
              ? 'Se resuelve cuando el vendedor confirma de nuevo la información de despacho.'
              : 'Pendiente de solución por el jefe de almacén.',
          style: pequeno,
        ),
      if (i.despachoEstado != null && i.despachoEstado != EstadoDespacho.incidencia) ...[
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(
            text: 'El pedido ahora está ',
            children: [
              TextSpan(
                text: i.despachoEstado!.etiqueta,
                style: TextStyle(color: i.despachoEstado!.color, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          style: pequeno,
        ),
      ],
    ];
  }

  Future<void> _elegirFecha(BuildContext context) async {
    final hoy = DateUtils.dateOnly(DateTime.now());
    final d = await showDatePicker(
      context: context,
      initialDate: r.fecha ?? hoy,
      firstDate: hoy,
      lastDate: hoy.add(const Duration(days: 365)),
      helpText: 'Nueva fecha de entrega',
    );
    if (d != null) r.cambiar(() => r.fecha = d);
  }
}

/// "Acción resultante": lo que pasa con el pedido con la solución elegida.
class _AccionResultante extends StatelessWidget {
  final AccionIncidencia accion;
  final String texto;

  /// La línea de abajo ("Se habilitará el proceso si no existen otros bloqueos pendientes.").
  final String? ayuda;
  const _AccionResultante({required this.accion, required this.texto, this.ayuda});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icono, color) = switch (accion) {
      AccionIncidencia.continuar => (Icons.play_circle_outline, const Color(0xFF0284C7)),
      AccionIncidencia.listo => (Icons.undo, const Color(0xFF0284C7)),
      AccionIncidencia.porConfirmar => (Icons.undo, const Color(0xFFEA580C)),
      AccionIncidencia.anulado => (Icons.block, const Color(0xFFE11D48)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icono, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Acción resultante', style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                Text(texto, style: const TextStyle(fontWeight: FontWeight.w600)),
                if (ayuda != null) Text(ayuda!, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
