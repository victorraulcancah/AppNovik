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
import 'despacho_tema.dart';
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
  final _bultosFoco = FocusNode();
  final _peso = TextEditingController();
  final _pesoFoco = FocusNode();

  /// Lo que sigue a los bultos: "Vincular despacho" con 0 y, con bultos, las etiquetas.
  final _loQueSigue = GlobalKey();
  Timer? _teclado;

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

  /// La cantidad de bultos, de 0 a 999 como la web; vacío es `null`. 0: va dentro del paquete de otro despacho.
  int? get _nBultos {
    final n = int.tryParse(_bultos.text.trim());
    return n != null && n >= 0 ? n : null;
  }

  /// Con 0 bultos, el despacho listo del mismo cliente en cuyo paquete va (pedido del cliente, 15/12).
  int? _incluidoEn;

  /// El vínculo solo cuenta con 0 bultos; con bultos propios el pedido va en su paquete.
  int? get _vinculo => _nBultos == 0 ? _incluidoEn : null;

  /// Bultos escritos y, con 0, el despacho elegido: se puede finalizar.
  bool get _completo => _nBultos != null && (_nBultos! > 0 || _vinculo != null);

  /// Escribió un número fuera de rango: no se guarda.
  bool get _bultosInvalidos => _bultos.text.trim().isNotEmpty && _nBultos == null;
  String get _valores => '$_nBultos|$_vinculo|$_pesoManual|$_conGuia';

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
      _repo.guardarEmbalaje(
        widget.saleId,
        bultos: _nBultos,
        incluidoEnId: _vinculo,
        peso: _pesoManual,
        conGuia: _conGuia,
      );
      widget.onGuardado();
    }
    _teclado?.cancel();
    _bultos.dispose();
    _bultosFoco.dispose();
    _peso.dispose();
    _pesoFoco.dispose();
    super.dispose();
  }

  /// Escritos los bultos ya no hay más que teclear: al rato de la última cifra (para poder escribir 12) se baja el
  /// teclado y se deja a la vista lo que sigue (video del cliente, 16/12).
  void _bajarTeclado() {
    _teclado?.cancel();
    if (_nBultos == null) return;
    _teclado = Timer(const Duration(milliseconds: 800), () {
      if (!mounted || !_bultosFoco.hasFocus) return;
      _bultosFoco.unfocus();
      // Se espera a que el teclado termine de bajar: con él arriba la pantalla todavía es chica.
      _teclado = Timer(const Duration(milliseconds: 350), () {
        final sigue = _loQueSigue.currentContext;
        if (!mounted || sigue == null || !sigue.mounted) return;
        Scrollable.ensureVisible(
          sigue,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      });
    });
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
        _incluidoEn = d.incluidoEn?.id;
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
    // Bultos entre 0 y 999 (como la web).
    if (_bultosInvalidos) {
      setState(() {
        _guardado = _Guardado.no;
        _errorGuardado = 'Entre 0 y 999';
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
    final r = await _repo.guardarEmbalaje(
      widget.saleId,
      bultos: _nBultos,
      incluidoEnId: _vinculo,
      peso: _pesoManual,
      conGuia: _conGuia,
    );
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

  Future<void> _cambiarComprobante(DespachoEmbalaje d) async {
    final ok = await showCambiarComprobante(context, embalaje: d);
    if (ok && mounted) await _cargar();
  }

  Future<void> _salida(DespachoEmbalaje d, DespachoAccionSalida accion) async {
    final ok = accion == DespachoAccionSalida.enCamino
        ? await showDespachoEnCamino(context, embalaje: d)
        : await showDespachoEntregado(context, embalaje: d);
    if (!ok || !mounted) return;
    // Pedido del cliente (video del 13/12): al salir o entregar, la pantalla se cierra y se vuelve a la lista; quien
    // marca "En camino" no es quien entrega.
    widget.onGuardado();
    widget.onCerrar();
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
                  children: [
                    Expanded(
                      child: Text(
                        'Embalaje y documentación',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      d.estado.etiqueta,
                      style: theme.textTheme.bodySmall?.copyWith(color: despachoAzul(context), fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.check_circle_outline, size: 16, color: verde),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${d.verificadas} de ${d.unidades} unidades verificadas',
                        style: theme.textTheme.bodySmall?.copyWith(color: verde),
                      ),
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
                Text('Embalaje', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                _bultosYPeso(context, d),
                // 0 bultos: se elige el despacho en cuyo paquete va; sin etiquetas propias.
                if (_nBultos == 0)
                  KeyedSubtree(key: _loQueSigue, child: _vincular(context, d))
                else
                  _notaPeso(context, d),
                const Divider(height: 24),
                _guiaRemision(context, d),
                if (_nBultos != 0) ...[
                  const Divider(height: 24),
                  KeyedSubtree(key: _loQueSigue, child: _etiquetas(context, d, n)),
                ],
                const SizedBox(height: 4),
                if (d.historial.isNotEmpty) ...[const Divider(height: 24), ..._seguimiento(context, d)],
              ],
            ),
          ),
        ),
        if (d.editaBultos) _estadoGuardado(context),
        if (d.editable)
          DespachoPie(
            secundario: 'Guardar',
            iconoSecundario: Icons.arrow_back,
            onSecundario: _guardarYSalir,
            principal: 'Finalizar preparación',
            iconoPrincipal: Icons.check,
            onPrincipal: _completo && _guardado != _Guardado.no && d.incidenciasAbiertas == 0 ? _continuar : null,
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
                // La misma tarjeta del paso 2, con el estado (pedido del cliente, 11/12).
                _DatosDelVendedor(d: d.detalle, estado: DespachoEstadoPill(estado: d.estado)),
                const SizedBox(height: 12),
                // Lo que va en el paquete de otro pedido no se edita aquí (sus bultos son 0).
                DespachoEmbalajeInfo(
                  d: d,
                  onEditar: d.editaBultos && d.incluidoEn == null ? () => _editarEmbalaje(d) : null,
                ),
                if (d.incluidoEn != null)
                  _vinculoInfo(context, 'Va en el paquete de ${d.incluidoEn!.documento}: sale y se entrega con él.'),
                if (d.incluidos.isNotEmpty)
                  _vinculoInfo(context, 'Lleva dentro: ${d.incluidos.map((i) => i.documento).join(', ')}'),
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
                if (d.incluidoEn == null) ...[
                  raya(),
                  DespachoFilaDetalle(
                    icono: Icons.sell_outlined,
                    titulo: 'Etiquetas de despacho',
                    subtitulo: n > 0 ? '$n etiqueta${n == 1 ? '' : 's'}' : null,
                    trailing: DespachoEnlace('Ver etiquetas', onPressed: n > 0 ? () => _verEtiquetas(d) : null),
                  ),
                ],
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
                    // En los 5 minutos después de entregar se puede cambiar (pedido del cliente, 17/12).
                    if (d.puedeCambiarComprobante)
                      DespachoFilaDetalle(
                        icono: Icons.sync,
                        titulo: 'Cambiar comprobante',
                        subtitulo: d.cambiarComprobanteHasta == null
                            ? null
                            : 'Hasta las ${despachoHora(d.cambiarComprobanteHasta!)}',
                        trailing: DespachoEnlace('Cambiar', onPressed: () => _cambiarComprobante(d)),
                      ),
                  ],
                  // La constancia de entrega (delivery y retiro en tienda) también (pedido del cliente, 17/12).
                  if (_verSeguimiento && d.tieneConstancia) ...[
                    const SizedBox(height: 8),
                    DespachoFilaDetalle(
                      icono: Icons.picture_as_pdf_outlined,
                      titulo: 'Constancia de entrega',
                      trailing: DespachoEnlace(
                        'Ver PDF',
                        onPressed: () => showComprobante(
                          context,
                          saleId: widget.saleId,
                          codigo: d.codigo ?? d.documento,
                          constancia: true,
                        ),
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
                  child: Text('Seguimiento', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      enabledBorder: borde(scheme.outlineVariant),
      disabledBorder: borde(scheme.outlineVariant),
      focusedBorder: borde(scheme.primary, 1.6),
    );
  }

  /// Cantidad de bultos y peso total, lado a lado.
  Widget _bultosYPeso(BuildContext context, DespachoEmbalaje d) => Row(
    children: [
      Expanded(
        child: DespachoCampo(
          icono: Icons.inventory_2_outlined,
          etiqueta: 'Cantidad de bultos',
          child: TextField(
            key: const Key('bultos'),
            controller: _bultos,
            focusNode: _bultosFoco,
            enabled: d.editaBultos,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            onChanged: (_) {
              _alCambiar();
              _bajarTeclado();
            },
            decoration: _pildora(context),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: DespachoCampo(
          icono: Icons.scale_outlined,
          etiqueta: 'Peso total (kg)',
          child: TextField(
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

  Widget _encabezado(BuildContext context, IconData icono, String titulo, String detalle, [Color? colorDetalle]) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icono, size: 20, color: scheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // En una línea: en un teléfono angosto se achica en vez de partirse.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(titulo, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
              Text(
                detalle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: colorDetalle ?? scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// "Guía de remisión" con su interruptor (PDF del cliente). Con la guía pendiente se registra tocando "Registrar
  /// guía"; ya registrada, se imprime o se comparte. La fila mide siempre lo mismo: nada se mueve al elegir.
  Widget _guiaRemision(BuildContext context, DespachoEmbalaje d) {
    final scheme = Theme.of(context).colorScheme;
    final guia = d.guia;
    final pendiente = guia == null && _conGuia && d.editable;
    final detalle = guia != null
        ? '${guia.numero} registrada'
        : !_conGuia
        ? 'Sin guía'
        : !d.editable
        ? 'Pendiente de registro'
        : _abriendoGuia
        ? 'Abriendo…'
        : 'Registrar guía';

    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: pendiente && !_abriendoGuia ? _registrarGuia : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: _encabezado(
                context,
                Icons.description_outlined,
                'Guía de remisión',
                detalle,
                pendiente ? scheme.primary : null,
              ),
            ),
          ),
        ),
        if (guia != null)
          for (final compartir in [false, true])
            Builder(
              builder: (boton) => IconButton(
                tooltip: compartir ? 'Compartir guía' : 'Imprimir guía',
                onPressed: _cargandoGuiaPdf ? null : () => _guiaPdf(boton, guia, compartir: compartir),
                icon: Icon(compartir ? Icons.share_outlined : Icons.print_outlined),
              ),
            )
        else
          Semantics(
            label: 'Con guía de remisión',
            child: Switch(
              value: _conGuia,
              onChanged: d.editable
                  ? (v) {
                      _conGuia = v;
                      _alCambiar();
                    }
                  : null,
            ),
          ),
      ],
    );
  }

  /// Con 0 bultos (pedido del cliente, 15/12): el despacho listo del mismo cliente en cuyo paquete va esta mercadería.
  Widget _vincular(BuildContext context, DespachoEmbalaje d) {
    final theme = Theme.of(context);
    final azul = despachoAzul(context);
    final opciones = [
      ...d.vinculables,
      if (d.incluidoEn != null && !d.vinculables.any((v) => v.id == d.incluidoEn!.id)) d.incluidoEn!,
    ];
    return Container(
      key: const Key('vincular-despacho'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: azul.withValues(alpha: 0.06),
        border: Border.all(color: azul.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.link, size: 18, color: azul),
              const SizedBox(width: 6),
              Text('Vincular despacho', style: theme.textTheme.titleSmall?.copyWith(color: azul, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Selecciona el despacho en el que se incluirá esta mercadería.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          if (opciones.isEmpty)
            Text(
              'No hay despachos listos de este cliente.',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
            )
          else
            DropdownButtonFormField<int>(
              key: const Key('despacho-vinculado'),
              initialValue: opciones.any((o) => o.id == _incluidoEn) ? _incluidoEn : null,
              isExpanded: true,
              hint: const Text('Seleccionar despacho'),
              decoration: _pildora(context).copyWith(hintText: null),
              items: [
                for (final o in opciones)
                  DropdownMenuItem(value: o.id, child: Text(o.texto, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: d.editaBultos
                  ? (v) {
                      _incluidoEn = v;
                      _alCambiar();
                    }
                  : null,
            ),
        ],
      ),
    );
  }

  /// Una línea con el vínculo del paquete en el detalle ("Va en el paquete de…" o "Lleva dentro…").
  Widget _vinculoInfo(BuildContext context, String texto) {
    final theme = Theme.of(context);
    final azul = despachoAzul(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.link, size: 16, color: azul),
          const SizedBox(width: 6),
          Expanded(child: Text(texto, style: theme.textTheme.bodySmall?.copyWith(color: azul))),
        ],
      ),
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
            n > 0 ? '$n etiqueta${n == 1 ? '' : 's'}' : 'Ingresa la cantidad de bultos',
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            foregroundColor: scheme.primary,
            side: BorderSide(color: scheme.outlineVariant),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: n > 0 && _guardado != _Guardado.no ? () => _verEtiquetas(d) : null,
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text('Ver etiquetas'),
        ),
      ],
    );
  }
}

/// Lo que registró el vendedor, según la modalidad, en la tarjeta del PDF del cliente: el receptor (RUC y teléfono
/// lado a lado), adónde va y lo que se cobra o quién paga el flete. Es la del paso 2 y la del "Detalle de despacho".
class _DatosDelVendedor extends StatelessWidget {
  final DespachoDetalle d;

  /// Solo en el detalle: el estado junto al título; además el teléfono llama y salen los datos que ya se usaban ahí.
  final Widget? estado;
  const _DatosDelVendedor({required this.d, this.estado});

  static String? _con(String? texto) => texto == null || texto.trim().isEmpty ? null : texto.trim();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gris = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final fuerte = theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700);
    final titulo = switch (d.modalidad) {
      ModalidadDespacho.agencia => 'Envío a agencia',
      ModalidadDespacho.delivery => 'Delivery',
      ModalidadDespacho.tienda => 'Retiro en tienda',
      null => 'Despacho',
    };
    final agencia = d.modalidad == ModalidadDespacho.agencia;
    final domicilio = agencia && d.entregaAgencia == 'domicilio';

    // Un dato con su nombre encima.
    Widget dato(String nombre, String? valor, [IconData? icono]) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icono == null)
          Text(nombre, style: gris)
        else
          Row(
            children: [
              Icon(icono, size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Flexible(child: Text(nombre, style: gris)),
            ],
          ),
        const SizedBox(height: 2),
        Text(_con(valor) ?? '—', style: fuerte),
      ],
    );
    Widget dosColumnas(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ],
    );
    // El nombre a la izquierda y el dato a la derecha, en una fila.
    Widget fila(String nombre, String valor, {IconData? icono, Color? color, TextStyle? estilo}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          if (icono != null) ...[Icon(icono, size: 16, color: scheme.onSurfaceVariant), const SizedBox(width: 8)],
          Text(nombre, style: gris),
          const SizedBox(width: 12),
          Expanded(
            child: Text(valor, textAlign: TextAlign.end, style: (estilo ?? fuerte)?.copyWith(color: color)),
          ),
        ],
      ),
    );
    Widget direccion() {
      final entrega = [d.fechaEntrega, d.horario].map(_con).whereType<String>().join(' · ');
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.location_on_outlined, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Dirección de entrega', style: gris),
                const SizedBox(height: 2),
                Text(_con(d.direccion) ?? '—', style: fuerte),
                if (_con(d.ubicacion) case final u?) Text(u, style: theme.textTheme.bodySmall),
                if (_con(d.referencia) case final r?) Text('Ref. $r', style: gris),
                if (!agencia && entrega.isNotEmpty) Text('Entrega: $entrega', style: gris),
              ],
            ),
          ),
        ],
      );
    }

    final importe = d.cobrar && d.importe != null
        ? '${d.simbolo} ${NumberFormat('#,##0.00', 'en_US').format(d.importe)}'
        : null;
    Widget cobro() => fila(
      'Importe por cobrar',
      importe ?? 'No cobrar',
      icono: Icons.account_balance_wallet_outlined,
      color: importe == null ? null : despachoAzul(context),
      estilo: importe == null ? fuerte : theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
    );

    // Cada bloque va separado del siguiente con una línea.
    final bloques = <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          dato('Cliente / Consignatario', d.receptor),
          const SizedBox(height: 8),
          dosColumnas(
            dato(d.documentoTipo ?? 'RUC / DNI', d.documento),
            estado != null && _con(d.telefono) != null
                ? InkWell(onTap: () => llamarDespacho(context, d.telefono!), child: dato('Teléfono', d.telefono))
                : dato('Teléfono', d.telefono),
          ),
        ],
      ),
      if (agencia) ...[
        // A domicilio, el tipo de entrega va con la agencia y la dirección en su propio bloque (PDF del cliente).
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A domicilio no hay sucursal: el lugar sale con la dirección de entrega.
            if (domicilio && _con(d.sucursal) == null)
              dato('Agencia de transporte', d.agencia, Icons.apartment_outlined)
            else
              dosColumnas(
                dato('Agencia de transporte', d.agencia, Icons.apartment_outlined),
                dato('Sucursal de destino', d.sucursal),
              ),
            if (domicilio) ...[
              const SizedBox(height: 8),
              fila('Tipo de entrega', 'Entrega a domicilio', icono: Icons.home_outlined, color: despachoAzul(context)),
            ],
          ],
        ),
        if (domicilio) ...[
          direccion(),
          fila(
            'Pago del flete',
            d.pagoFlete == 'origen' ? 'Pagado en origen' : 'Pago en destino',
            icono: Icons.account_balance_wallet_outlined,
          ),
        ] else
          Column(
            children: [
              fila('Tipo de entrega', 'Recojo en agencia', icono: Icons.storefront_outlined),
              fila(
                'Pago del flete',
                d.pagoFlete == 'origen' ? 'Pagado en origen' : 'Pago en destino',
                icono: Icons.account_balance_wallet_outlined,
              ),
            ],
          ),
      ],
      if (d.modalidad == ModalidadDespacho.delivery) ...[direccion(), cobro()],
      if (d.modalidad == ModalidadDespacho.tienda) ...[
        Column(
          children: [
            fila('Punto de retiro', _con(d.almacen) ?? '—'),
            if (estado != null && _con(d.fechaEntrega) != null) fila('Fecha de retiro', d.fechaEntrega!),
          ],
        ),
        cobro(),
      ],
      // De dónde sale por agencia: lo mira quien lo lleva.
      if (estado != null && agencia)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.location_on_outlined, size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(child: dato('Dirección de la agencia en Lima', d.agenciaDireccionOrigen ?? 'Pendiente de registrar')),
          ],
        ),
      if (_con(d.indicaciones) case final i?)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Indicaciones de despacho', style: gris),
            const SizedBox(height: 2),
            Text(i, style: theme.textTheme.bodyMedium),
          ],
        ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (d.modalidad != null) ...[
                Icon(d.modalidad!.icono, size: 18, color: despachoAzul(context)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(titulo, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
              ?estado,
            ],
          ),
          for (final bloque in bloques) ...[const Divider(height: 22), bloque],
        ],
      ),
    );
  }
}
