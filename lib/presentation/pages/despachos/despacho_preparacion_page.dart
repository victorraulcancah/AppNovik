import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/failures.dart';
import '../../../core/utils/either.dart';
import '../../../core/utils/format.dart';
import '../../../domain/entities/despacho_almacen_entity.dart';
import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/repositories/despacho_almacen_repository.dart';
import '../../components/components.dart';
import '../../utils/success_snack.dart';
import 'despacho_acciones.dart';
import 'despacho_almacen_comun.dart';
import 'despacho_embalaje_view.dart';
import 'despacho_incidencia_sheet.dart';
import 'despacho_recuento_view.dart';
import 'despacho_tema.dart';
import 'despacho_verificacion_view.dart';
import 'despachos_page.dart' show nombreEInicial;

/// El "ojito" de la Gestión de despachos desde "Por preparar" en adelante: abre a pantalla completa el pedido con
/// lo que toca según su estado y el rol (lo decide el servidor): la preparación (verificar los productos con la
/// cámara), el embalaje (bultos, peso, guía y etiquetas), la salida, la entrega y el historial de pasos.
///
/// Devuelve `true` si algo cambió, para que la lista se recargue.
///
/// Con [verificar] abre directo la verificación adicional (desde el ⋮ de la lista).
Future<bool> openDespachoPreparacion(
  BuildContext context, {
  required int saleId,
  required String documento,
  bool verificar = false,
}) async {
  var cambio = false;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DespachoPreparacionPage(
        saleId: saleId,
        documento: documento,
        verificar: verificar,
        onCambio: () => cambio = true,
      ),
    ),
  );
  return cambio;
}

/// Paso 1 de almacén (pedido del cliente): la lista de productos del pedido. Con "Comenzar preparación" el pedido
/// pasa a Preparando y empieza a contar el tiempo; cada producto se verifica y se confirma, y con todos confirmados
/// se finaliza la preparación. "Volver" sin comenzar no cambia nada. El vendedor solo mira. En el paso 2 (y después,
/// ya listo) se ve el embalaje, que trae la salida y la entrega.
class DespachoPreparacionPage extends StatefulWidget {
  final int saleId;
  final String documento;

  /// Algo cambió en el servidor (la lista tendrá que recargarse).
  final VoidCallback onCambio;

  /// Abre directo la verificación adicional.
  final bool verificar;

  const DespachoPreparacionPage({
    super.key,
    required this.saleId,
    required this.documento,
    required this.onCambio,
    this.verificar = false,
  });

  @override
  State<DespachoPreparacionPage> createState() => _DespachoPreparacionPageState();
}

class _DespachoPreparacionPageState extends State<DespachoPreparacionPage> {
  late final DespachoAlmacenRepository _repo;

  DespachoPreparacion? _data;
  String? _error;
  bool _cargando = false;
  bool _enviando = false;

  /// Producto abierto en la verificación (`product_sale_id`).
  int? _abierto;

  /// Volviendo a contar los productos (segunda verificación, tercera…).
  late bool _recontando = widget.verificar;

  /// En el paso 2, volver a ver la lista de productos del paso 1 (pedido del cliente: ver los códigos y las series).
  bool _verPaso1 = false;

  /// Lo escrito en el buscador de productos; `null`, cerrado. Se guarda aquí para que siga al volver de un producto.
  String? _buscar;

  /// Refresca los minutos de preparación.
  Timer? _reloj;

  /// El servidor no avisa solo: mientras el pedido está abierto se revisa cada tanto si anularon el documento.
  Timer? _vigia;
  bool _avisado = false;

  @override
  void initState() {
    super.initState();
    _repo = context.read<DespachoAlmacenRepository>();
    _reloj = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _data?.inicio != null && _data?.fin == null) setState(() {});
    });
    _vigia = Timer.periodic(const Duration(seconds: 10), (_) => _revisarAnulado());
    _cargar();
  }

  Future<void> _revisarAnulado() async {
    final d = _data;
    if (!mounted || _avisado || d == null || d.estado == EstadoDespacho.entregado) return;
    final r = await _repo.getPreparacion(widget.saleId);
    if (mounted && !r.isLeft && r.right.anulado != null) await _anulado(r.right);
  }

  /// Aviso y de vuelta a la lista (PDF del cliente del 14/12), cerrando lo que hubiera abierto encima.
  Future<void> _anulado(DespachoPreparacion d) async {
    if (_avisado) return;
    _avisado = true;
    FocusManager.instance.primaryFocus?.unfocus();
    final ruta = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    await showDocumentoAnulado(context, documento: d.documento, anulacion: d.anulado!, estado: d.estado);
    widget.onCambio();
    if (ruta == null || !ruta.isActive) return;
    navigator.popUntil((r) => r == ruta);
    navigator.pop();
  }

  @override
  void dispose() {
    _vigia?.cancel();
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    final r = await _repo.getPreparacion(widget.saleId);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      if (r.isLeft) {
        _error = r.left.message;
      } else {
        _data = r.right;
        _error = null;
        // Si el producto abierto ya no está (se canceló la preparación), se vuelve a la lista.
        if (_abierto != null && !r.right.productos.any((p) => p.productSaleId == _abierto)) _abierto = null;
      }
    });
    if (!r.isLeft && r.right.anulado != null) await _anulado(r.right);
  }

  void _aviso(String mensaje) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(mensaje)));

  /// Una acción del paso 1: avisa el resultado, marca el cambio y recarga (también si falló: el pedido pudo cambiar,
  /// por ejemplo, con una incidencia nueva).
  Future<bool> _accion(
    Future<Either<Failure, String?>> Function() hacer,
    String exito, {
    bool mensajeFijo = false,
  }) async {
    setState(() => _enviando = true);
    final r = await hacer();
    if (!mounted) return false;
    setState(() => _enviando = false);
    if (r.isLeft) {
      _aviso(r.left.message);
    } else {
      showSuccessSnack(context, mensajeFijo ? exito : r.right ?? exito);
      widget.onCambio();
    }
    await _cargar();
    return r.isRight;
  }

  Future<bool> _guardarProducto(
    DespachoProductoPreparacion p, {
    required bool codigoOk,
    required List<String> series,
    required bool confirmar,
  }) async {
    final r = await _repo.verificarProducto(
      widget.saleId,
      productSaleId: p.productSaleId,
      codigoOk: codigoOk,
      series: series,
      confirmar: confirmar,
    );
    if (!mounted) return false;
    if (r.isLeft) {
      _aviso(r.left.message);
      return false;
    }
    showSuccessSnack(context, confirmar ? 'Producto confirmado' : 'Avance guardado');
    widget.onCambio();
    setState(() => _abierto = null);
    await _cargar();
    return true;
  }

  /// Lo que se va contando se guarda solo, un envío detrás de otro para que no lleguen cruzados.
  Future<void> _guardados = Future.value();
  bool _hayAvance = false;

  void _guardarAvance(List<int> productos) {
    final numero = _data!.recuentoQueToca.numero;
    _hayAvance = true;
    widget.onCambio();
    _guardados = _guardados.then((_) async {
      final r = await _repo.guardarVerificacion(widget.saleId, numero: numero, productos: productos, finalizar: false);
      if (r.isLeft && mounted) _aviso(r.left.message);
    });
  }

  Future<void> _salirRecuento() async {
    setState(() => _enviando = true);
    await _guardados;
    if (!mounted) return;
    if (_hayAvance) {
      _hayAvance = false;
      await _cargar();
    }
    if (mounted) {
      setState(() {
        _recontando = false;
        _enviando = false;
      });
    }
  }

  Future<void> _finalizarRecuento(List<int> productos) async {
    final toca = _data!.recuentoQueToca;
    setState(() => _enviando = true);
    await _guardados;
    final r = await _repo.guardarVerificacion(widget.saleId, numero: toca.numero, productos: productos, finalizar: true);
    if (!mounted) return;
    if (r.isLeft) {
      setState(() => _enviando = false);
      _aviso(r.left.message);
      return;
    }
    showSuccessSnack(context, '${toca.titulo} registrada');
    _hayAvance = false;
    widget.onCambio();
    setState(() => _recontando = false);
    await _cargar();
    if (mounted) setState(() => _enviando = false);
  }

  Future<void> _cancelar() async {
    final si = await showAppModal(
      context,
      title: '¿Cancelar la preparación?',
      subtitle: _data?.documento ?? widget.documento,
      icon: Icons.restart_alt,
      tone: AppModalTone.danger,
      primaryLabel: 'Sí, cancelar',
      secondaryLabel: 'No',
      child: const Text('El pedido vuelve a Por preparar y se borra lo avanzado: códigos, series, bultos y peso.'),
    );
    if (si != true || !mounted) return;
    final ok = await _accion(
      () => _repo.cancelarPreparacion(widget.saleId),
      'Preparación cancelada',
      mensajeFijo: true,
    );
    if (ok && mounted) {
      setState(() {
        _abierto = null;
        _verPaso1 = false;
      });
    }
  }

  /// "Volver a preparación" (pedido del cliente, video del 11/12): desde el embalaje, regresar al paso 1 a corregir
  /// códigos o series sin cancelar todo. Lo avanzado se conserva; los productos quedan por confirmar otra vez.
  Future<void> _retroceder() async {
    final si = await showAppModal(
      context,
      title: '¿Volver a la preparación?',
      subtitle: _data?.documento ?? widget.documento,
      icon: Icons.undo,
      primaryLabel: 'Sí, volver',
      secondaryLabel: 'No',
      child: const Text(
        'Podrás agregar códigos de barras y números de serie. Se conserva lo avanzado, incluido el embalaje; '
        'solo hay que confirmar de nuevo los productos.',
      ),
    );
    if (si != true || !mounted) return;
    final ok = await _accion(
      () => _repo.retrocederPreparacion(widget.saleId),
      'Volviste a la preparación',
      mensajeFijo: true,
    );
    if (ok && mounted) {
      setState(() {
        _abierto = null;
        _verPaso1 = false;
      });
    }
  }

  /// "Registrar incidencia" desde la preparación (pedido del cliente): al registrarla el pedido sale de la preparación
  /// y pasa a "Incidencias" (video "resolver incidencias"), así que la pantalla se cierra y la lista se recarga.
  Future<void> _incidencia() async {
    final d = _data;
    final ok = await showRegistrarIncidencia(
      context,
      saleId: widget.saleId,
      documento: d?.documento ?? widget.documento,
    );
    if (!ok || !mounted) return;
    widget.onCambio();
    Navigator.of(context).pop();
  }

  /// El ⋮ de la cabecera: el mismo panel que en la lista (captura del cliente del 13/12).
  Future<void> _panel(List<AccionPedido> acciones) async {
    final key = await showAccionesPedido(
      context,
      documento: _data?.documento ?? widget.documento,
      cliente: _data?.cliente,
      acciones: acciones,
    );
    if (!mounted) return;
    switch (key) {
      case 'verificar':
        setState(() => _recontando = true);
      case 'incidencia':
        await _incidencia();
      case 'retroceder':
        await _retroceder();
      case 'cancelar':
        await _cancelar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final estado = d?.estado;

    // El ⋮ de la cabecera (propuesta del cliente): "Registrar incidencia" y "Cancelar", como la web.
    // El chofer también, con el pedido En camino (como en la lista).
    final conIncidencia =
        d != null &&
        (d.puedePreparar &&
                [EstadoDespacho.preparando, EstadoDespacho.listo, EstadoDespacho.enCamino].contains(d.estado) ||
            d.esChofer && d.estado == EstadoDespacho.enCamino);
    final conCancelar = d != null && d.puedePreparar && d.estado == EstadoDespacho.preparando;
    final conVerificar =
        d != null &&
        d.puedePreparar &&
        d.verificaciones != null &&
        const [EstadoDespacho.listo, EstadoDespacho.enCamino].contains(d.estado);
    final recuento = conVerificar && _recontando ? d.recuentoQueToca : null;
    // Ya en el embalaje (paso 2) también se puede volver a la verificación, sin cancelar todo.
    final conRetroceder = d != null && conCancelar && d.paso == 2;
    // Ya embalado: "Detalle de despacho" (diseño del cliente).
    final detalle =
        d != null && const [EstadoDespacho.listo, EstadoDespacho.enCamino, EstadoDespacho.entregado].contains(d.estado);

    // Sin empezar no hay embalaje, aunque el pedido traiga el paso 2 de antes (volvió del vendedor): ahí no se podía
    // finalizar.
    final enEmbalaje =
        d != null &&
        d.paso == 2 &&
        !_verPaso1 &&
        d.estado != EstadoDespacho.porPreparar &&
        d.estado != EstadoDespacho.porConfirmar;
    final producto = d == null || _abierto == null
        ? null
        : d.productos.where((p) => p.productSaleId == _abierto).firstOrNull;
    final pasoTexto = d != null && estado != EstadoDespacho.porPreparar ? ' · Paso ${_verPaso1 ? 1 : d.paso} de 2' : '';

    Widget cuerpo;
    if (d == null) {
      cuerpo = _error != null
          ? AppEmptyState(
              key: const ValueKey('error'),
              icon: Icons.cloud_off_outlined,
              error: true,
              title: 'No se pudo abrir el pedido',
              message: _error,
              action: AppButton(label: 'Reintentar', icon: Icons.refresh, onPressed: _cargar),
            )
          : const Padding(key: ValueKey('cargando'), padding: EdgeInsets.all(16), child: AppSkeletonDetail(rows: 8));
    } else if (recuento != null) {
      cuerpo = DespachoRecuentoView(
        key: ValueKey('recuento-${recuento.numero}'),
        data: d,
        recuento: recuento,
        enviando: _enviando,
        onAvance: _guardarAvance,
        onFinalizar: _finalizarRecuento,
      );
    } else if (producto != null) {
      cuerpo = DespachoVerificacionView(
        key: ValueKey('producto-${producto.productSaleId}'),
        producto: producto,
        editable: d.puedePreparar && d.preparando && !producto.verificado,
        onGuardar: ({required codigoOk, required series, required confirmar}) =>
            _guardarProducto(producto, codigoOk: codigoOk, series: series, confirmar: confirmar),
        onVolver: () => setState(() => _abierto = null),
      );
    } else if (enEmbalaje) {
      cuerpo = DespachoEmbalajeView(
        key: const ValueKey('embalaje'),
        saleId: widget.saleId,
        onCambio: () {
          widget.onCambio();
          // Refresca también el estado del encabezado.
          _cargar();
        },
        onGuardado: widget.onCambio,
        onVerProductos: () => setState(() => _verPaso1 = true),
        onCerrar: () => Navigator.of(context).pop(),
      );
    } else {
      cuerpo = _Lista(
        key: const ValueKey('lista'),
        data: d,
        verPaso1: _verPaso1,
        enviando: _enviando,
        onAbrir: (p) => setState(() => _abierto = p.productSaleId),
        onComenzar: () => _accion(() => _repo.comenzarPreparacion(widget.saleId), 'Preparación iniciada'),
        onFinalizar: () => _accion(() => _repo.finalizarPreparacion(widget.saleId), 'Preparación finalizada'),
        onVolverEmbalaje: () => setState(() => _verPaso1 = false),
        onCerrar: () => Navigator.of(context).pop(),
        buscar: _buscar,
        onBuscar: (texto) => setState(() => _buscar = texto),
      );
    }

    final pantalla = PopScope(
      // La flecha del sistema vuelve al embalaje si se estaba viendo el paso 1; la verificación tiene la suya.
      canPop: !_verPaso1 && producto == null && recuento == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || producto != null) return;
        if (recuento != null) {
          _salirRecuento();
        } else if (_verPaso1) {
          setState(() => _verPaso1 = false);
        }
      },
      child: Scaffold(
        body: Column(
          children: [
            AppPageHeader(
              icon: detalle ? Icons.local_shipping_outlined : Icons.inventory_2_outlined,
              tituloCompleto: true,
              title: recuento != null
                  ? 'Verificación adicional'
                  : detalle && !_verPaso1
                  ? 'Detalle de despacho'
                  : enEmbalaje
                  ? 'Despacho'
                  : 'Preparación de despacho',
              subtitle: detalle && (!_verPaso1 || recuento != null)
                  ? [d.documento, d.codigo].whereType<String>().join(' · ')
                  : '${d?.documento ?? widget.documento}$pasoTexto',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if ((conIncidencia || conCancelar || conVerificar) && recuento == null)
                    IconButton(
                      tooltip: 'Más opciones',
                      icon: const Icon(Icons.more_vert),
                      onPressed: () => _panel([
                        if (conVerificar) AccionPedido.verificar,
                        if (conIncidencia) AccionPedido.incidencia,
                        if (conRetroceder) AccionPedido.retroceder,
                        if (conCancelar) AccionPedido.cancelar,
                      ]),
                    ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            // Siempre ocupa su lugar: al recargar se ve la barra sin mover nada.
            SizedBox(
              height: 3,
              child: _cargando && d != null || _enviando ? const LinearProgressIndicator(minHeight: 3) : null,
            ),
            Expanded(child: AppFadeSwitcher(child: cuerpo)),
          ],
        ),
      ),
    );
    // El estilo blanco y azul del PDF del cliente, para la preparación y todo lo que se abre desde ella.
    return DespachoTema(child: pantalla);
  }
}

/// La lista de productos del pedido (paso 1) con el avance y el pie según el estado.
class _Lista extends StatefulWidget {
  final DespachoPreparacion data;
  final bool verPaso1;
  final bool enviando;
  final ValueChanged<DespachoProductoPreparacion> onAbrir;
  final VoidCallback onComenzar;
  final VoidCallback onFinalizar;
  final VoidCallback onVolverEmbalaje;
  final VoidCallback onCerrar;

  /// Lo escrito en el buscador de productos; `null`, cerrado.
  final String? buscar;
  final ValueChanged<String?> onBuscar;

  const _Lista({
    super.key,
    required this.data,
    required this.verPaso1,
    required this.enviando,
    required this.onAbrir,
    required this.onComenzar,
    required this.onFinalizar,
    required this.onVolverEmbalaje,
    required this.onCerrar,
    required this.buscar,
    required this.onBuscar,
  });

  @override
  State<_Lista> createState() => _ListaState();
}

class _ListaState extends State<_Lista> with WidgetsBindingObserver {
  DespachoPreparacion get data => widget.data;
  bool get verPaso1 => widget.verPaso1;
  bool get enviando => widget.enviando;
  ValueChanged<DespachoProductoPreparacion> get onAbrir => widget.onAbrir;
  VoidCallback get onComenzar => widget.onComenzar;
  VoidCallback get onFinalizar => widget.onFinalizar;
  VoidCallback get onVolverEmbalaje => widget.onVolverEmbalaje;
  VoidCallback get onCerrar => widget.onCerrar;
  String? get buscar => widget.buscar;
  ValueChanged<String?> get onBuscar => widget.onBuscar;

  final _scroll = ScrollController();
  final _tituloKey = GlobalKey();
  final _foco = FocusNode();
  Timer? _espera;

  /// Ya se subió el buscador al borde de arriba para este teclado abierto.
  bool _alineado = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _espera?.cancel();
    _scroll.dispose();
    _foco.dispose();
    super.dispose();
  }

  /// Con el teclado abierto, el buscador sube al borde de arriba (una sola vez) y la lista queda debajo, a la vista;
  /// antes la pantalla se corría a un extremo y saltaba al ir bajando los resultados. (El `Scaffold` no le pasa al
  /// cuerpo el alto del teclado, por eso se mira la ventana.)
  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final abierto = View.of(context).viewInsets.bottom > 0;
    if (!abierto) {
      _alineado = false;
      return;
    }
    if (buscar == null || _alineado) return;
    _alineado = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _tituloKey.currentContext;
      if (mounted && c != null) {
        Scrollable.ensureVisible(c, alignment: 0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  @override
  void didUpdateWidget(_Lista old) {
    super.didUpdateWidget(old);
    if (widget.buscar == null) {
      _espera?.cancel();
      _alineado = false;
    }
  }

  /// Los productos que coinciden con lo escrito (todos, sin búsqueda).
  List<DespachoProductoPreparacion> _filtrados() {
    final texto = buscar?.trim().toLowerCase() ?? '';
    return texto.isEmpty
        ? data.productos
        : data.productos
              .where((p) => '${p.codigo} ${p.nombre} ${p.categoria ?? ''} ${p.marca ?? ''}'.toLowerCase().contains(texto))
              .toList();
  }

  /// Pedido del cliente (video del 11/12): al escribir, cuando ya hay resultado, el teclado baja solo para verlo.
  /// Espera a que se deje de escribir; sin resultado, el teclado sigue para corregir lo escrito.
  void _programarCierre() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      final hay = (buscar?.trim().isNotEmpty ?? false) && _filtrados().isNotEmpty;
      if (hay) _foco.unfocus();
    });
  }

  /// "Productos · 22 códigos 🔍"; al tocar los códigos o la lupa, en el mismo sitio y del mismo alto, el buscador.
  /// Ya en preparación no se repite cuántos códigos son (PDF del cliente).
  Widget _tituloProductos(BuildContext context) {
    final theme = Theme.of(context);
    final gris = theme.colorScheme.onSurfaceVariant;
    final codigos = data.productos.length;
    return SizedBox(
      key: _tituloKey,
      height: 28 + MediaQuery.textScalerOf(context).scale(20),
      child: buscar == null
          ? Row(
              children: [
                Expanded(
                  child: Text('Productos', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ),
                Tooltip(
                  message: 'Buscar producto',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onBuscar(''),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (data.estado == EstadoDespacho.porPreparar) ...[
                            Text(
                              '$codigos código${codigos == 1 ? '' : 's'}',
                              style: theme.textTheme.bodySmall?.copyWith(color: gris),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Icon(Icons.search, color: gris),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            )
          : Center(
              child: TextFormField(
                initialValue: buscar,
                focusNode: _foco,
                autofocus: buscar!.isEmpty,
                textInputAction: TextInputAction.search,
                onChanged: (t) {
                  onBuscar(t);
                  _programarCierre();
                },
                onFieldSubmitted: (_) => _foco.unfocus(),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Buscar',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'Cerrar buscador',
                    icon: const Icon(Icons.close),
                    onPressed: () => onBuscar(null),
                  ),
                ),
              ),
            ),
    );
  }

  /// Cliente y estado; debajo el nombre y la modalidad (diseño del cliente, 07/12).
  Widget _cliente(BuildContext context) {
    final theme = Theme.of(context);
    final gris = theme.colorScheme.onSurfaceVariant;
    final modalidad = data.modalidad;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Cliente', style: theme.textTheme.bodySmall?.copyWith(color: gris))),
            Text(
              data.estado.etiqueta,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: data.estado == EstadoDespacho.preparando
                    ? despachoAzul(context)
                    : despachoTextoDe(context, data.estado.color),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          data.cliente == null ? '—' : nombrePropio(data.cliente!),
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (modalidad != null) ...[
              Icon(modalidad.icono, size: 18, color: gris),
              const SizedBox(width: 8),
              Text(modalidad.lista, style: theme.textTheme.bodyMedium),
            ],
            const Spacer(),
            // Las indicaciones de despacho, en una ventana (pedido del cliente, 10/12).
            DespachoIndicaciones(
              texto: data.indicaciones,
              vendedor: data.vendedor == null ? null : nombrePropio(nombreEInicial(data.vendedor!)),
            ),
          ],
        ),
      ],
    );
  }

  /// La barra con su porcentaje y, desde que se comienza, quién prepara y cuántos minutos lleva (o tardó).
  Widget _avance(BuildContext context, Color color) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gris = scheme.onSurfaceVariant;
    final unidades = data.totalUnidades;
    final verificadas = data.totalVerificadas;
    final inicio = data.inicio;
    final minutos = inicio == null ? 0 : (data.fin ?? DateTime.now()).difference(inicio).inMinutes.abs();
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: unidades > 0 ? verificadas / unidades : 0,
                  minHeight: 7,
                  color: color,
                  backgroundColor: scheme.surfaceContainerHighest,
                  semanticsLabel: 'Unidades verificadas',
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Sin redondear hacia arriba: 100% solo cuando están todas.
            Text(
              '${unidades > 0 ? verificadas * 100 ~/ unidades : 0}%',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        if (inicio != null) ...[
          const Divider(height: 20),
          Row(
            children: [
              Icon(Icons.how_to_reg_outlined, size: 18, color: gris),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  data.preparadoPor == null ? '—' : nombrePropio(data.preparadoPor!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.schedule, size: 18, color: gris),
              const SizedBox(width: 6),
              Text('$minutos min', style: theme.textTheme.bodyMedium),
            ],
          ),
        ],
      ],
    );
  }

  Widget _pie() {
    if (verPaso1) {
      return DespachoPie(
        secundario: 'Cerrar',
        onSecundario: onCerrar,
        principal: data.estado == EstadoDespacho.preparando ? 'Volver al embalaje' : 'Volver al detalle',
        iconoPrincipal: Icons.arrow_back,
        onPrincipal: onVolverEmbalaje,
      );
    }
    // Como la web: "Volver" y "Guardar y salir" los ve cualquiera; el botón principal, solo quien prepara.
    if (data.estado == EstadoDespacho.porPreparar) {
      return DespachoPie(
        secundario: 'Volver',
        iconoSecundario: Icons.arrow_back,
        onSecundario: onCerrar,
        principal: data.puedePreparar ? 'Comenzar preparación' : null,
        iconoPrincipal: Icons.play_circle_outline,
        onPrincipal: onComenzar,
        cargando: enviando,
      );
    }
    if (data.preparando) {
      return DespachoPie(
        secundario: 'Guardar',
        iconoSecundario: Icons.arrow_back,
        onSecundario: onCerrar,
        principal: data.puedePreparar ? 'Finalizar preparación' : null,
        onPrincipal: data.todosConfirmados && data.incidenciasAbiertas == 0 ? onFinalizar : null,
        cargando: enviando,
      );
    }
    return DespachoPie(secundario: 'Cerrar', onSecundario: onCerrar);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final unidades = data.totalUnidades;
    final verificadas = data.totalVerificadas;
    final porPreparar = data.estado == EstadoDespacho.porPreparar;
    // Azul mientras se prepara; verde con todas las unidades.
    final color = unidades > 0 && verificadas >= unidades ? despachoVerde(context) : despachoAzul(context);
    final productos = _filtrados();

    // La razón de que "Finalizar" no se pueda tocar (en la web es un globo al pasar el mouse).
    final motivo = !data.preparando || !data.puedePreparar
        ? null
        : data.incidenciasAbiertas > 0
        ? 'Hay incidencias abiertas'
        : !data.todosConfirmados
        ? 'Confirma todos los productos'
        : null;

    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => ListView(
            controller: _scroll,
            // Buscando, espacio de sobra abajo: así la pantalla no se acorta ni salta al filtrar o al bajar el teclado.
            padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + (buscar != null ? c.maxHeight : 0)),
            children: [
              _cliente(context),
              const SizedBox(height: 12),
              // Las cifras, la barra y quién prepara, juntos en un recuadro (PDF del cliente).
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  border: Border.all(color: scheme.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DespachoDato(etiqueta: 'Códigos', valor: '${data.productos.length}', grande: true),
                        ),
                        Expanded(
                          child: DespachoDato(etiqueta: 'Unidades', valor: '$unidades', grande: true),
                        ),
                        Expanded(
                          child: DespachoDato(
                            etiqueta: 'Verificadas',
                            valor: '$verificadas/$unidades',
                            color: color,
                            grande: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _avance(context, color),
                  ],
                ),
              ),
              if (data.preparando && data.incidenciasAbiertas > 0) ...[
                const SizedBox(height: 12),
                DespachoAvisoDetenido(abiertas: data.incidenciasAbiertas),
              ],
              Divider(height: 32, color: scheme.outlineVariant),
              _tituloProductos(context),
              if (productos.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    data.productos.isEmpty
                        ? 'La venta no tiene productos para despachar.'
                        : 'Ningún producto coincide con la búsqueda.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                )
              else
                // Separados con líneas; ya en preparación, además dentro de un recuadro (PDF del cliente).
                Material(
                  color: scheme.surfaceContainerLowest,
                  clipBehavior: Clip.antiAlias,
                  shape: porPreparar
                      ? null
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: scheme.outlineVariant),
                        ),
                  child: Column(
                    children: [
                      for (final p in productos)
                        _FilaProducto(
                          producto: p,
                          verificaciones: [
                            for (final v in data.verificaciones ?? const <DespachoRecuento>[])
                              if (v.finalizada && v.productos.contains(p.productSaleId)) v,
                          ],
                          porPreparar: porPreparar,
                          onTap: porPreparar ? null : () => onAbrir(p),
                          ultima: identical(p, productos.last),
                        ),
                    ],
                  ),
                ),
            ],
            ),
          ),
        ),
        // Por qué "Finalizar" está apagado, junto al botón.
        if (motivo != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text(
              motivo,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        _pie(),
      ],
    );
  }
}

class _FilaProducto extends StatelessWidget {
  final DespachoProductoPreparacion producto;

  /// Las verificaciones adicionales en las que ya se contó: un check más por cada una, de su color.
  final List<DespachoRecuento> verificaciones;
  final bool porPreparar;
  final VoidCallback? onTap;
  final bool ultima;

  const _FilaProducto({
    required this.producto,
    required this.verificaciones,
    required this.porPreparar,
    required this.onTap,
    required this.ultima,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final p = producto;
    return InkWell(
      onTap: onTap,
      child: Container(
        // Sin recuadro, la foto va al borde, debajo de "Productos".
        padding: EdgeInsets.symmetric(horizontal: porPreparar ? 0 : 12, vertical: 10),
        decoration: BoxDecoration(
          border: ultima ? null : Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Row(
          children: [
            DespachoFotoProducto(img: p.img, codigo: p.codigo, nombre: p.nombre),
            const SizedBox(width: 12),
            // El código, la categoría y la marca, sin la descripción. Antes de comenzar, la marca va debajo; ya en
            // preparación, junto a la categoría (PDF del cliente).
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.codigo, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                  if (porPreparar) ...[
                    Text(
                      p.categoria ?? 'Sin categoría',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    Text(
                      p.marca ?? 'Sin marca',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ] else
                    Text(
                      '${p.categoria ?? 'Sin categoría'} · ${p.marca ?? 'Sin marca'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (porPreparar)
              Text('${formatQuantity(p.cantidad)} und.', style: theme.textTheme.bodyMedium)
            else ...[
              Text(
                '${p.verificadas}/${p.unidades}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              p.verificado
                  ? DespachoCheck(color: despachoVerde(context), etiqueta: 'Confirmado')
                  : Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              for (final v in verificaciones) ...[
                const SizedBox(width: 3),
                DespachoCheck(color: despachoColorVerificacion(context, v.numero), etiqueta: v.titulo),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
