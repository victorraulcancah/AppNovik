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
import 'despacho_comprobante.dart';
import 'despacho_detalle_view.dart';
import 'despacho_etiquetas.dart';
import 'despacho_salida_entrega.dart';
import 'despacho_traslado_sheet.dart';

enum _Guardado { si, guardando, no }

/// Paso 2 de almacén, embalaje y documentación (pedido del cliente): lo que registró el vendedor, la cantidad de
/// bultos, el peso total (calculado con los productos; se puede corregir), la guía de remisión si lleva y las
/// etiquetas, una por bulto. Todo se guarda solo. Con "Finalizar preparación" el pedido queda Listo; desde ahí, la salida
/// (En camino) y la entrega, con el historial de pasos y la firma de quien recibió.
class DespachoEmbalajeView extends StatefulWidget {
  final int saleId;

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
  bool _verSeguimiento = false;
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
      // Si lo dejó vacío, vuelve a verse el calculado.
      if (!_pesoFoco.hasFocus && _pesoManual == null) _mostrarPeso();
    });
    _cargar();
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
        _mostrarPeso();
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

  /// El campo del peso muestra el escrito a mano o, sin él, el calculado con los productos.
  void _mostrarPeso() {
    final valor = _pesoManual ?? _data?.pesoCalculado ?? 0;
    _peso.text = valor > 0 ? NumberFormat('0.##', 'en_US').format(valor) : '';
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

    if (const [EstadoDespacho.listo, EstadoDespacho.enCamino, EstadoDespacho.entregado].contains(d.estado)) {
      return _detalle(context, d);
    }

    final theme = Theme.of(context);
    final verde = despachoVerde(context);
    final n = _nBultos ?? 0;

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
                // Embalaje, guía y etiquetas (diseño del cliente).
                const SizedBox(height: 16),
                Text('Embalaje', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                _bultosYPeso(context, d),
                _notaPeso(context, d),
                const Divider(height: 24),
                _guiaRemision(context, d),
                const Divider(height: 24),
                _etiquetas(context, d, n),
                const SizedBox(height: 4),
                if (d.historial.isNotEmpty) ...[const Divider(height: 24), ..._seguimiento(context, d)],
              ],
            ),
          ),
        ),
        if (d.editaBultos) _estadoGuardado(context),
        if (d.editable)
          DespachoPie(
            secundario: 'Guardar y salir',
            onSecundario: _guardarYSalir,
            principal: 'Finalizar preparación',
            iconoPrincipal: Icons.check,
            onPrincipal: n > 0 && _guardado != _Guardado.no && d.incidenciasAbiertas == 0 ? _continuar : null,
            cargando: _enviando,
          )
        else
          DespachoPie(secundario: 'Cerrar', onSecundario: widget.onCerrar),
      ],
    );
  }

  /// En Listo los bultos y el peso se corrigen desde el detalle, hasta que el pedido sale (pedido del cliente).
  Future<void> _editarEmbalaje(DespachoEmbalaje d) async {
    final ok = await showEditarEmbalaje(context, embalaje: d);
    if (!ok || !mounted) return;
    showSuccessSnack(context, 'Embalaje actualizado');
    widget.onGuardado();
    // Los campos del paso 2 se vuelven a llenar con lo guardado.
    _cargado = false;
    await _cargar();
  }

  /// Ya embalado (Listo, En camino, Entregado): el "Detalle de despacho" del diseño del cliente (video del 07/12).
  Widget _detalle(BuildContext context, DespachoEmbalaje d) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accion = d.accionSalida;
    final guia = d.guia;
    final n = d.bultos ?? 0;
    final agencia = d.detalle.modalidad == ModalidadDespacho.agencia;
    // Un retiro entregado antes de este cambio no pasó por "En camino": no tiene chofer ni hora de salida.
    final salio = d.estado == EstadoDespacho.enCamino || (d.estado == EstadoDespacho.entregado && d.enCaminoAt != null);
    Widget raya() => Divider(height: 20, color: scheme.outlineVariant);

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _cargar,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (d.editaBultos && d.incidenciasAbiertas > 0) ...[
                  DespachoAvisoDetenido(abiertas: d.incidenciasAbiertas),
                  const SizedBox(height: 12),
                ],
                DespachoEnvioCard(d: d),
                const SizedBox(height: 12),
                DespachoEmbalajeInfo(d: d, onEditar: d.editaBultos ? () => _editarEmbalaje(d) : null),
                if (salio) ...[raya(), DespachoSalidaInfo(d: d)],
                raya(),
                DespachoFilaDetalle(
                  icono: Icons.qr_code_scanner,
                  titulo: 'Productos y series',
                  onTap: widget.onVerProductos,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${d.verificadas}/${d.unidades} und.',
                        style: theme.textTheme.bodyLarge?.copyWith(color: despachoVerde(context)),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
                raya(),
                DespachoFilaDetalle(
                  icono: Icons.description_outlined,
                  titulo: 'Guía de remisión',
                  subtitulo: guia?.numero,
                  trailing: guia == null
                      ? Text('Sin guía', style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final compartir in [false, true])
                              Builder(
                                builder: (boton) => IconButton(
                                  tooltip: compartir ? 'Compartir guía' : 'Imprimir guía',
                                  onPressed: _cargandoGuiaPdf
                                      ? null
                                      : () => _guiaPdf(boton, guia, compartir: compartir),
                                  icon: Icon(compartir ? Icons.share_outlined : Icons.print_outlined),
                                ),
                              ),
                          ],
                        ),
                ),
                raya(),
                DespachoFilaDetalle(
                  icono: Icons.sell_outlined,
                  titulo: 'Etiquetas de despacho',
                  subtitulo: n > 0 ? '$n etiqueta${n == 1 ? '' : 's'}' : null,
                  trailing: DespachoEnlace('Ver etiquetas', onPressed: n > 0 ? () => _verEtiquetas(d) : null),
                ),
                if (d.historial.isNotEmpty) ...[
                  raya(),
                  ..._seguimiento(context, d),
                  // El comprobante de la agencia queda dentro del seguimiento (pedido del cliente).
                  if (_verSeguimiento && d.tieneComprobante) ...[
                    const SizedBox(height: 8),
                    DespachoFilaDetalle(
                      icono: Icons.picture_as_pdf_outlined,
                      titulo: 'Comprobante de agencia',
                      trailing: DespachoEnlace(
                        'Ver PDF',
                        onPressed: () =>
                            showComprobante(context, saleId: widget.saleId, codigo: d.codigo ?? d.documento),
                      ),
                    ),
                  ],
                ],
                // Entregado: el recuadro de la firma siempre, aunque no se haya firmado (video "fecha de entrega": que se
                // vea dónde queda la firma). Por agencia no se firma.
                if (d.estado == EstadoDespacho.entregado && (!agencia || d.firma != null)) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Firma de quien recibió',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 6),
                  DespachoFirmaGuardada(dataUrl: d.firma),
                ],
              ],
            ),
          ),
        ),
        if (accion != null)
          DespachoBotonSalida(
            texto: accion == DespachoAccionSalida.enCamino ? 'Marcar en camino' : 'Marcar entregado',
            onPressed: _enviando ? null : () => _salida(d, accion),
          ),
      ],
    );
  }

  /// "Seguimiento" cerrado: los pasos se ven al tocar la flecha (pedido del cliente).
  List<Widget> _seguimiento(BuildContext context, DespachoEmbalaje d) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return [
      Semantics(
        button: true,
        expanded: _verSeguimiento,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _verSeguimiento = !_verSeguimiento),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                Icon(Icons.history, size: 22, color: scheme.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Seguimiento', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
                Icon(_verSeguimiento ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
              ],
            ),
          ),
        ),
      ),
      if (_verSeguimiento) ...[const SizedBox(height: 4), DespachoHistorialView(pasos: d.historial)],
    ];
  }

  /// El guardado automático, fijo sobre los botones: siempre a la vista y del mismo alto.
  Widget _estadoGuardado(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icono, texto, color) = switch (_guardado) {
      _Guardado.guardando => (null, 'Guardando…', scheme.onSurfaceVariant),
      _Guardado.no => (Icons.error_outline, _errorGuardado ?? 'No se pudo guardar', scheme.error),
      _Guardado.si => (Icons.check_circle_outline, 'Guardado automático', scheme.onSurfaceVariant),
    };
    return SizedBox(
      height: 32,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icono == null)
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Icon(icono, size: 16, color: _guardado == _Guardado.si ? despachoVerde(context) : color),
          const SizedBox(width: 6),
          Flexible(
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

  /// Los campos en forma de píldora, blancos y con borde.
  InputDecoration _pildora(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder borde(Color color, [double ancho = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: BorderSide(color: color, width: ancho),
    );
    return InputDecoration(
      hintText: 'Ingresar',
      isDense: true,
      fillColor: scheme.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      enabledBorder: borde(scheme.outlineVariant),
      disabledBorder: borde(scheme.outlineVariant),
      focusedBorder: borde(scheme.primary, 1.6),
    );
  }

  /// Una tarjeta de dato: ícono y título (en una línea; se achica si no entra) sobre su campo.
  Widget _tarjeta(BuildContext context, IconData icono, String titulo, Widget campo) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icono, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    titulo,
                    maxLines: 1,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          campo,
        ],
      ),
    );
  }

  /// Cantidad de bultos y peso total, lado a lado.
  Widget _bultosYPeso(BuildContext context, DespachoEmbalaje d) => Row(
    children: [
      Expanded(
        child: _tarjeta(
          context,
          Icons.inventory_2_outlined,
          'Cantidad de bultos',
          TextField(
            key: const Key('bultos'),
            controller: _bultos,
            enabled: d.editaBultos,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            onChanged: (_) => _alCambiar(),
            decoration: _pildora(context),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: _tarjeta(
          context,
          Icons.scale_outlined,
          'Peso total (kg)',
          TextField(
            key: const Key('peso'),
            controller: _peso,
            focusNode: _pesoFoco,
            enabled: d.editaBultos,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,5}(\.\d{0,2})?'))],
            onChanged: (t) {
              _pesoManual = double.tryParse(t.trim());
              _alCambiar();
            },
            decoration: _pildora(context),
          ),
        ),
      ),
    ],
  );

  /// De dónde sale el peso; con uno escrito a mano se puede volver al calculado. Siempre del mismo alto.
  Widget _notaPeso(BuildContext context, DespachoEmbalaje d) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final texto = _pesoManual != null
        ? 'Peso ingresado a mano.'
        : d.pesoCalculado > 0
        ? 'Peso calculado automáticamente.'
        : 'Peso no registrado. Ingresar manualmente.';
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(texto, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ),
          if (_pesoManual != null && d.pesoCalculado > 0 && d.editaBultos)
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                _pesoFoco.unfocus();
                _pesoManual = null;
                _mostrarPeso();
                _alCambiar();
              },
              child: const Text('Usar calculado'),
            ),
        ],
      ),
    );
  }

  Widget _encabezado(BuildContext context, IconData icono, String titulo, [String? detalle]) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icono, size: 22, color: scheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // En una línea: en un teléfono angosto se achica en vez de partirse.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(titulo, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
              if (detalle != null)
                Text(detalle, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }

  /// "Sin guía" o "Con guía" y, debajo, lo de la guía (su hueco está siempre, así nada se mueve al elegir).
  Widget _guiaRemision(BuildContext context, DespachoEmbalaje d) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final guia = d.guia;
    final conGuia = guia != null || _conGuia;
    final elegible = d.editable && guia == null;

    Widget opcion(String texto, bool valor) {
      final elegida = conGuia == valor;
      return Semantics(
        selected: elegida,
        button: true,
        child: Material(
          color: elegida ? scheme.surfaceContainerHighest : Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: elegible && !elegida
                ? () {
                    _conGuia = valor;
                    _alCambiar();
                  }
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
              child: Text(
                texto,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: elegida ? FontWeight.w600 : null,
                  color: elegida ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _encabezado(context, Icons.description_outlined, 'Guía de remisión'),
        const SizedBox(height: 10),
        Row(children: [opcion('Sin guía', false), const SizedBox(width: 8), opcion('Con guía', true)]),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: guia != null
              ? Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${guia.numero} registrada', style: theme.textTheme.bodyMedium),
                    Builder(
                      builder: (boton) => OutlinedButton.icon(
                        onPressed: _cargandoGuiaPdf ? null : () => _guiaPdf(boton, guia, compartir: false),
                        icon: const Icon(Icons.print_outlined, size: 18),
                        label: const Text('Imprimir'),
                      ),
                    ),
                    Builder(
                      builder: (boton) => OutlinedButton.icon(
                        onPressed: _cargandoGuiaPdf ? null : () => _guiaPdf(boton, guia, compartir: true),
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('Compartir'),
                      ),
                    ),
                  ],
                )
              : _conGuia
              // En una sola línea: si pasara a dos, correría lo de abajo.
              ? Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Pendiente de registro',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    if (d.editable) ...[
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                        onPressed: _abriendoGuia ? null : _registrarGuia,
                        icon: _abriendoGuia
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.add, size: 18),
                        label: const Text('Registrar guía'),
                      ),
                    ],
                  ],
                )
              : null,
        ),
      ],
    );
  }

  /// Las etiquetas (una por bulto) con su botón a la derecha.
  Widget _etiquetas(BuildContext context, DespachoEmbalaje d, int n) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: _encabezado(
            context,
            Icons.sell_outlined,
            'Etiquetas de despacho',
            n > 0
                ? '$n etiqueta${n == 1 ? '' : 's'} disponible${n == 1 ? '' : 's'}'
                : 'Escribe la cantidad de bultos',
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            foregroundColor: scheme.onSurface,
            side: BorderSide(color: scheme.outlineVariant),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: n > 0 && _guardado != _Guardado.no ? () => _verEtiquetas(d) : null,
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text('Ver etiquetas'),
        ),
      ],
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
