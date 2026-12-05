import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_almacen_entity.dart';
import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/repositories/despacho_almacen_repository.dart';
import '../../components/components.dart';
import '../../utils/success_snack.dart';
import '../../widgets/guide_form.dart';
import 'despacho_almacen_comun.dart';
import 'despacho_etiquetas.dart';
import 'despacho_salida_entrega.dart';

enum _Guardado { si, guardando, no }

/// Paso 2 de almacén, embalaje y documentación (pedido del cliente): lo que registró el vendedor, la cantidad de
/// bultos, el peso total (calculado con los productos; se puede corregir), la guía de remisión si lleva y las
/// etiquetas, una por bulto. Todo se guarda solo. Con "Continuar" el pedido queda Listo; desde ahí, la salida
/// (En camino) y la entrega, con el historial de pasos y la firma de quien recibió.
class DespachoEmbalajeView extends StatefulWidget {
  final int saleId;

  /// Al cambiar, se vuelve a pedir el embalaje (por ejemplo, tras registrar una incidencia).
  final int recargas;

  /// Cambió el estado del pedido (Listo, En camino, Entregado): la pantalla recarga su encabezado.
  final VoidCallback onCambio;

  /// Se guardó algo del embalaje (bultos, peso, guía): la lista tendrá que recargarse al volver.
  final VoidCallback onGuardado;

  /// Vuelve a ver los productos del paso 1 con sus códigos y series (pedido del cliente: "no me deja retroceder").
  final VoidCallback onVerProductos;
  final VoidCallback onCerrar;

  const DespachoEmbalajeView({
    super.key,
    required this.saleId,
    required this.recargas,
    required this.onCambio,
    required this.onGuardado,
    required this.onVerProductos,
    required this.onCerrar,
  });

  @override
  State<DespachoEmbalajeView> createState() => _DespachoEmbalajeViewState();
}

class _DespachoEmbalajeViewState extends State<DespachoEmbalajeView> {
  late final DespachoAlmacenRepository _repo;

  DespachoEmbalaje? _data;
  String? _error;

  final _bultos = TextEditingController();
  final _peso = TextEditingController();
  final _pesoFoco = FocusNode();
  bool _editandoPeso = false;

  /// Peso escrito a mano; `null` usa el calculado.
  double? _pesoManual;
  bool _conGuia = false;

  _Guardado _guardado = _Guardado.si;
  String? _errorGuardado;
  Timer? _espera;

  /// Lo último que quedó guardado, para no volver a mandarlo.
  String _ultimo = '';
  bool _cargado = false;
  bool _enviando = false;
  bool _abriendoGuia = false;

  /// El PDF de la guía ya descargado (para imprimir o compartir sin volver a pedirlo).
  final _guiaPdfs = <int, Uint8List>{};
  bool _cargandoGuiaPdf = false;

  /// La cantidad de bultos, de 1 a 999 como la web; vacío o 0 es `null`.
  int? get _nBultos {
    final n = int.tryParse(_bultos.text.trim());
    return n != null && n >= 1 ? n : null;
  }

  /// Escribió un número fuera de rango (0): no se guarda.
  bool get _bultosInvalidos => _bultos.text.trim().isNotEmpty && _nBultos == null;
  String get _valores => '$_nBultos|$_pesoManual|$_conGuia';

  @override
  void initState() {
    super.initState();
    _repo = context.read<DespachoAlmacenRepository>();
    _pesoFoco.addListener(() {
      if (!_pesoFoco.hasFocus && _editandoPeso) setState(() => _editandoPeso = false);
    });
    _cargar();
  }

  @override
  void didUpdateWidget(DespachoEmbalajeView old) {
    super.didUpdateWidget(old);
    if (old.recargas != widget.recargas) _cargar();
  }

  @override
  void dispose() {
    // Lo escrito y todavía sin guardar (se salió con la flecha del sistema) se manda igual.
    if (_espera?.isActive ?? false) {
      _espera!.cancel();
      _repo.guardarEmbalaje(widget.saleId, bultos: _nBultos, peso: _pesoManual, conGuia: _conGuia);
      widget.onGuardado();
    }
    _bultos.dispose();
    _peso.dispose();
    _pesoFoco.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final r = await _repo.getEmbalaje(widget.saleId);
    if (!mounted) return;
    setState(() {
      if (r.isLeft) {
        _error = r.left.message;
        return;
      }
      final d = r.right;
      _data = d;
      _error = null;
      if (!_cargado) {
        _bultos.text = d.bultos?.toString() ?? '';
        _pesoManual = d.pesoManual ? d.peso : null;
        _conGuia = d.conGuia;
        _ultimo = _valores;
        _cargado = true;
      }
    });
  }

  /// Guardado automático al dejar de escribir (600 ms, como la web).
  void _alCambiar() {
    final d = _data;
    setState(() {});
    if (d == null || !_cargado || !d.editaBultos) return;
    _espera?.cancel();
    // Bultos entre 1 y 999 (como la web): un 0 no se guarda.
    if (_bultosInvalidos) {
      setState(() {
        _guardado = _Guardado.no;
        _errorGuardado = 'Entre 1 y 999';
      });
      return;
    }
    if (_valores == _ultimo) {
      setState(() => _guardado = _Guardado.si);
      return;
    }
    // En Listo los bultos no se pueden dejar vacíos: se espera a que escriba un número.
    if (!d.editable && _nBultos == null) {
      setState(() {
        _guardado = _Guardado.no;
        _errorGuardado = 'Escribe la cantidad de bultos';
      });
      return;
    }
    setState(() => _guardado = _Guardado.guardando);
    _espera = Timer(const Duration(milliseconds: 600), _guardar);
  }

  Future<void> _guardar() async {
    final valores = _valores;
    final r = await _repo.guardarEmbalaje(widget.saleId, bultos: _nBultos, peso: _pesoManual, conGuia: _conGuia);
    if (!mounted) return;
    setState(() {
      if (r.isLeft) {
        _guardado = _Guardado.no;
        _errorGuardado = r.left.message;
      } else {
        _ultimo = valores;
        _errorGuardado = null;
        // Si siguió escribiendo mientras se guardaba, falta otro guardado (ya está programado).
        _guardado = _valores == valores ? _Guardado.si : _Guardado.guardando;
      }
    });
    if (r.isRight) widget.onGuardado();
  }

  /// Manda ya lo que esté pendiente (antes de salir, continuar o ver las etiquetas).
  Future<bool> _guardarPendiente() async {
    if (_espera?.isActive ?? false) {
      _espera!.cancel();
      await _guardar();
    }
    return _guardado == _Guardado.si;
  }

  void _aviso(String mensaje) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(mensaje)));

  /// "Guardar y salir" y "Cerrar": manda lo pendiente y cierra siempre, como la web.
  Future<void> _guardarYSalir() async {
    setState(() => _enviando = true);
    await _guardarPendiente();
    if (!mounted) return;
    setState(() => _enviando = false);
    widget.onCerrar();
  }

  Future<void> _continuar() async {
    setState(() => _enviando = true);
    if (!await _guardarPendiente()) {
      if (mounted) setState(() => _enviando = false);
      return;
    }
    final r = await _repo.continuarEmbalaje(widget.saleId);
    if (!mounted) return;
    setState(() => _enviando = false);
    if (r.isLeft) {
      _aviso(r.left.message);
      // Por si apareció una incidencia o cambió el pedido mientras tanto.
      _cargar();
      return;
    }
    showSuccessSnack(context, r.right ?? 'Pedido listo para despachar');
    widget.onCambio();
    widget.onCerrar();
  }

  Future<void> _registrarGuia() async {
    setState(() => _abriendoGuia = true);
    final r = await _repo.getVenta(widget.saleId);
    if (!mounted) return;
    setState(() => _abriendoGuia = false);
    if (r.isLeft) {
      _aviso(r.left.message);
      return;
    }
    final creada = await showGuideForm(context, document: r.right);
    if (creada == null || !mounted) return;
    showSuccessSnack(context, 'Guía de remisión registrada');
    _conGuia = true;
    _alCambiar();
    widget.onGuardado();
    await _cargar();
  }

  Future<void> _verEtiquetas(DespachoEmbalaje d) async {
    if (!await _guardarPendiente() || !mounted) return;
    await openDespachoEtiquetas(
      context,
      saleId: widget.saleId,
      codigo: d.codigo ?? d.documento,
      documento: d.documento,
    );
  }

  Future<void> _salida(DespachoEmbalaje d, DespachoAccionSalida accion) async {
    final ok = accion == DespachoAccionSalida.enCamino
        ? await showDespachoEnCamino(context, embalaje: d)
        : await showDespachoEntregado(context, embalaje: d);
    if (!ok || !mounted) return;
    widget.onCambio();
    await _cargar();
  }

  /// "Imprimir" y "Compartir" de la guía (como la web): el PDF del servidor al diálogo de impresión o al de
  /// compartir del teléfono.
  Future<void> _guiaPdf(BuildContext boton, DespachoGuia guia, {required bool compartir}) async {
    final caja = boton.findRenderObject() as RenderBox?;
    final bounds = caja == null ? null : caja.localToGlobal(Offset.zero) & caja.size;
    var pdf = _guiaPdfs[guia.id];
    if (pdf == null) {
      setState(() => _cargandoGuiaPdf = true);
      final r = await _repo.getGuiaPdf(guia.id);
      if (!mounted) return;
      setState(() => _cargandoGuiaPdf = false);
      if (r.isLeft) {
        _aviso(r.left.message);
        return;
      }
      pdf = _guiaPdfs[guia.id] = r.right;
    }
    final bytes = pdf;
    final nombre = '${guia.numero}.pdf';
    try {
      if (compartir) {
        await Printing.sharePdf(bytes: bytes, filename: nombre, bounds: bounds);
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: nombre);
      }
    } catch (_) {
      if (mounted) _aviso(compartir ? 'No se pudo compartir la guía' : 'No se pudo imprimir la guía');
    }
  }

  void _editarPeso(DespachoEmbalaje d) {
    final valor = _pesoManual ?? d.pesoCalculado;
    _peso.text = valor > 0 ? NumberFormat('0.##', 'en_US').format(valor) : '';
    setState(() => _editandoPeso = true);
    _pesoFoco.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      if (_error != null) {
        return AppEmptyState(
          icon: Icons.cloud_off_outlined,
          error: true,
          title: 'No se pudo cargar el embalaje',
          message: _error,
          action: AppButton(label: 'Reintentar', icon: Icons.refresh, onPressed: _cargar),
        );
      }
      return const Padding(padding: EdgeInsets.all(16), child: AppSkeletonDetail(rows: 8));
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final verde = despachoVerde(context);
    final n = _nBultos ?? 0;
    final accion = d.accionSalida;
    final estadoTexto = switch (d.estado) {
      EstadoDespacho.listo => 'Pedido listo para despachar.',
      EstadoDespacho.enCamino => 'Pedido en camino.',
      EstadoDespacho.entregado => 'Pedido entregado.',
      _ => null,
    };

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _cargar,
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Embalaje y documentación',
                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(Icons.check_circle_outline, size: 16, color: verde),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  '${d.verificadas} de ${d.unidades} unidades verificadas',
                                  style: theme.textTheme.bodySmall?.copyWith(color: verde),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Wrap(
                      direction: Axis.vertical,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 6,
                      children: [
                        DespachoEstadoPill(estado: d.estado),
                        if (d.detalle.modalidad != null) DespachoModalidadChip(modalidad: d.detalle.modalidad!),
                      ],
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: widget.onVerProductos,
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: const Text('Ver productos y series'),
                  ),
                ),
                if (d.editable && d.incidenciasAbiertas > 0) ...[
                  DespachoAvisoDetenido(abiertas: d.incidenciasAbiertas),
                  const SizedBox(height: 12),
                ],
                _DatosDelVendedor(d: d.detalle),
                const AppSectionTitle('Información de embalaje'),
                LayoutBuilder(
                  builder: (context, box) {
                    final bultos = _CajaDato(
                      icono: Icons.inventory_2_outlined,
                      titulo: 'Cantidad de bultos',
                      pie: d.editaBultos ? 'Entre 1 y 999' : null,
                      child: TextField(
                        controller: _bultos,
                        enabled: d.editaBultos,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                        onChanged: (_) => _alCambiar(),
                        decoration: const InputDecoration(hintText: 'Ej. 4', isDense: true),
                      ),
                    );
                    final peso = _cajaPeso(context, d);
                    // Lado a lado si hay ancho; en un celular angosto o con letra grande, uno bajo otro.
                    if (box.maxWidth < 440) {
                      return Column(children: [bultos, const SizedBox(height: 12), peso]);
                    }
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: bultos),
                          const SizedBox(width: 12),
                          Expanded(child: peso),
                        ],
                      ),
                    );
                  },
                ),
                if (d.editaBultos) _estadoGuardado(context),
                const SizedBox(height: 8),
                _Fila(
                  icono: Icons.description_outlined,
                  titulo: 'Guía de remisión',
                  detalle: d.guia != null
                      ? '${d.guia!.numero} registrada'
                      : _conGuia
                      ? 'Pendiente de registro'
                      : 'Sin guía',
                  acciones: [
                    if (d.guia != null) ...[
                      Builder(
                        builder: (boton) => OutlinedButton.icon(
                          onPressed: _cargandoGuiaPdf ? null : () => _guiaPdf(boton, d.guia!, compartir: false),
                          icon: const Icon(Icons.print_outlined, size: 18),
                          label: const Text('Imprimir'),
                        ),
                      ),
                      Builder(
                        builder: (boton) => OutlinedButton.icon(
                          onPressed: _cargandoGuiaPdf ? null : () => _guiaPdf(boton, d.guia!, compartir: true),
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: const Text('Compartir'),
                        ),
                      ),
                    ] else ...[
                      if (_conGuia && d.editable)
                        FilledButton.tonalIcon(
                          onPressed: _abriendoGuia ? null : _registrarGuia,
                          icon: _abriendoGuia
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.add, size: 18),
                          label: const Text('Registrar guía'),
                        ),
                      _Casilla(
                        valor: _conGuia,
                        habilitada: d.editable,
                        texto: 'Con guía',
                        onChanged: (v) {
                          _conGuia = v;
                          _alCambiar();
                        },
                      ),
                    ],
                  ],
                ),
                _Fila(
                  icono: Icons.sell_outlined,
                  titulo: 'Etiquetas de despacho',
                  detalle: n > 0 ? '$n etiqueta${n == 1 ? '' : 's'} · Una por bulto' : 'Escribe la cantidad de bultos',
                  acciones: [
                    OutlinedButton.icon(
                      onPressed: n > 0 && _guardado != _Guardado.no ? () => _verEtiquetas(d) : null,
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: const Text('Ver etiquetas'),
                    ),
                  ],
                ),
                if (d.historial.isNotEmpty) ...[
                  const AppSectionTitle('Seguimiento'),
                  DespachoHistorialView(pasos: d.historial),
                  if (d.firma != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Firma de quien recibió',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    DespachoFirmaGuardada(dataUrl: d.firma!),
                  ],
                ],
              ],
            ),
          ),
        ),
        if (d.editable)
          DespachoPie(
            secundario: 'Guardar y salir',
            iconoSecundario: Icons.arrow_back,
            onSecundario: _guardarYSalir,
            principal: 'Continuar',
            iconoPrincipal: Icons.arrow_forward,
            onPrincipal: n > 0 && _guardado != _Guardado.no && d.incidenciasAbiertas == 0 ? _continuar : null,
            cargando: _enviando,
          )
        else
          DespachoPie(
            // Solo la frase del estado, como la web; vacía ocupa igual su lugar (nada se mueve).
            nota: estadoTexto ?? '',
            secundario: 'Cerrar',
            onSecundario: d.editaBultos ? _guardarYSalir : widget.onCerrar,
            principal: switch (accion) {
              DespachoAccionSalida.enCamino => 'Marcar en camino',
              DespachoAccionSalida.entregado => 'Marcar entregado',
              null => null,
            },
            iconoPrincipal: accion == DespachoAccionSalida.enCamino ? Icons.local_shipping_outlined : Icons.task_alt,
            onPrincipal: accion == null ? null : () => _salida(d, accion),
            cargando: _enviando,
          ),
      ],
    );
  }

  /// "Guardando…", "No se pudo guardar" o "Guardado automático", siempre en una línea del mismo alto.
  Widget _estadoGuardado(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icono, texto, color) = switch (_guardado) {
      _Guardado.guardando => (null, 'Guardando…', scheme.onSurfaceVariant),
      _Guardado.no => (Icons.error_outline, _errorGuardado ?? 'No se pudo guardar', scheme.error),
      _Guardado.si => (Icons.check_circle_outline, 'Guardado automático', despachoVerde(context)),
    };
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          if (icono == null)
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Icon(icono, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cajaPeso(BuildContext context, DespachoEmbalaje d) {
    final theme = Theme.of(context);
    final mostrado = _pesoManual ?? d.pesoCalculado;
    final pie = _pesoManual != null
        ? 'Ingresado a mano'
        : d.pesoCalculado > 0
        ? 'Calculado automáticamente'
        : 'Los productos no tienen peso registrado';
    return _CajaDato(
      icono: Icons.scale_outlined,
      titulo: 'Peso total',
      accion: d.editaBultos && !_editandoPeso
          ? IconButton(
              tooltip: 'Corregir el peso',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: () => _editarPeso(d),
            )
          : null,
      pie: pie,
      pieAccion: _pesoManual != null && d.editaBultos
          ? TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                _pesoManual = null;
                setState(() => _editandoPeso = false);
                _alCambiar();
              },
              child: const Text('Usar calculado'),
            )
          : null,
      // El dato y el campo miden lo mismo: al corregir el peso la caja no cambia de alto.
      child: SizedBox(
        height: 48,
        child: _editandoPeso
            ? TextField(
                controller: _peso,
                focusNode: _pesoFoco,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,5}(\.\d{0,2})?'))],
                onChanged: (t) {
                  _pesoManual = double.tryParse(t.trim());
                  _alCambiar();
                },
                onSubmitted: (_) => setState(() => _editandoPeso = false),
                decoration: const InputDecoration(suffixText: 'kg', isDense: true),
              )
            : Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  mostrado > 0 ? despachoKg(mostrado) : '—',
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
      ),
    );
  }
}

/// Recuadro de un dato del embalaje (bultos, peso): título con ícono, el dato o su campo y una nota debajo.
class _CajaDato extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final Widget child;
  final Widget? accion;
  final String? pie;
  final Widget? pieAccion;

  const _CajaDato({
    required this.icono,
    required this.titulo,
    required this.child,
    this.accion,
    this.pie,
    this.pieAccion,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                Icon(icono, size: 18, color: despachoTextoDe(context, const Color(0xFF0284C7))),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(titulo, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                ),
                ?accion,
              ],
            ),
          ),
          child,
          if (pie != null || pieAccion != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (pie != null)
                    Text(pie!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ?pieAccion,
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Fila de la guía y de las etiquetas: ícono, título y detalle, y debajo sus acciones (en el celular no caben al
/// lado).
class _Fila extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String detalle;
  final List<Widget> acciones;

  const _Fila({required this.icono, required this.titulo, required this.detalle, required this.acciones});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icono, size: 20, color: despachoTextoDe(context, const Color(0xFF0284C7))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                    Text(detalle, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          if (acciones.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 30, top: 8),
              child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: acciones),
            ),
        ],
      ),
    );
  }
}

/// Casilla con su texto que se toca entera (48 px de alto).
class _Casilla extends StatelessWidget {
  final bool valor;
  final bool habilitada;
  final String texto;
  final ValueChanged<bool> onChanged;

  const _Casilla({required this.valor, required this.habilitada, required this.texto, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: habilitada ? () => onChanged(!valor) : null,
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(value: valor, onChanged: habilitada ? (v) => onChanged(v ?? false) : null),
            Text(texto),
          ],
        ),
      ),
    );
  }
}

/// Lo que registró el vendedor, según la modalidad (la tarjeta gris del diseño).
class _DatosDelVendedor extends StatelessWidget {
  final DespachoDetalle d;
  const _DatosDelVendedor({required this.d});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cobro = d.cobrar && d.importe != null
        ? 'Cobrar ${d.simbolo} ${NumberFormat('#,##0.00', 'en_US').format(d.importe)}'
        : 'No cobrar';
    final titulo = switch (d.modalidad) {
      ModalidadDespacho.agencia => 'Envío por agencia',
      ModalidadDespacho.delivery => 'Delivery',
      ModalidadDespacho.tienda => 'Retiro en tienda',
      null => 'Despacho',
    };
    final domicilio = d.entregaAgencia == 'domicilio';
    final campos = <(String, String?)>[
      ('Cliente / Consignatario', d.receptor),
      ('RUC / DNI', d.documento),
      if (d.modalidad == ModalidadDespacho.agencia) ...[
        ('Agencia de transporte', d.agencia),
        ('Sucursal', d.sucursal),
        ('Destino', d.destino),
        ('Modalidad de recepción', domicilio ? 'Entrega a domicilio' : 'Recojo en agencia'),
        ('Pago del flete', d.pagoFlete == 'origen' ? 'Pagado en origen' : 'Pago en destino'),
        if (domicilio) ('Dirección de entrega', [d.direccion, d.distrito].whereType<String>().join(', ')),
      ],
      if (d.modalidad == ModalidadDespacho.delivery) ...[
        ('Teléfono', d.telefono),
        ('Dirección de entrega', d.direccion),
        ('Ubicación', d.ubicacion),
        ('Referencia', d.referencia),
        ('Entrega', [d.fechaEntrega, d.horario].whereType<String>().join(' · ')),
      ],
      if (d.modalidad == ModalidadDespacho.tienda) ...[
        ('Lugar de retiro', d.almacen),
        ('Fecha de retiro', d.fechaEntrega),
      ],
      ('Cobro', cobro),
    ].where((c) => c.$2 != null && c.$2!.trim().isNotEmpty).toList();

    Widget campo((String, String?) c) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(c.$1, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        Text(c.$2!, style: theme.textTheme.bodyMedium),
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (d.modalidad != null) ...[
                Icon(d.modalidad!.icono, size: 18, color: despachoTextoDe(context, const Color(0xFF0284C7))),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(titulo, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) {
              // Dos columnas si hay ancho (tablet); en el celular, un dato debajo de otro.
              final dos = box.maxWidth >= 420;
              final ancho = dos ? (box.maxWidth - 16) / 2 : box.maxWidth;
              return Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [for (final c in campos) SizedBox(width: ancho, child: campo(c))],
              );
            },
          ),
          if (d.indicaciones != null) ...[
            Divider(height: 20, color: scheme.outlineVariant),
            campo(('Indicaciones de despacho', d.indicaciones)),
          ],
        ],
      ),
    );
  }
}
