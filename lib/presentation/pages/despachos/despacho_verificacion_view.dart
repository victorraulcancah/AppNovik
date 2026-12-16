import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/utils/format.dart';
import '../../../domain/entities/despacho_almacen_entity.dart';
import '../../components/components.dart';
import 'despacho_almacen_comun.dart';

/// Verificación de un producto (pedido del cliente): se escanea su código de barras con la cámara —o se escribe—
/// y se pone verde si coincide con el del sistema; luego los números de serie de cada unidad. Las dos cosas son
/// opcionales: se puede confirmar igual, solo que sin series guardadas. Volver con cambios guarda el avance sin
/// confirmar (como la web).
class DespachoVerificacionView extends StatefulWidget {
  final DespachoProductoPreparacion producto;

  /// Preparando, con permiso y sin confirmar todavía.
  final bool editable;

  /// Guarda la verificación; devuelve `true` si el servidor la aceptó (la pantalla vuelve a la lista).
  final Future<bool> Function({required bool codigoOk, required List<String> series, required bool confirmar})
  onGuardar;

  /// Vuelve a la lista sin guardar nada.
  final VoidCallback onVolver;

  const DespachoVerificacionView({
    super.key,
    required this.producto,
    required this.editable,
    required this.onGuardar,
    required this.onVolver,
  });

  @override
  State<DespachoVerificacionView> createState() => _DespachoVerificacionViewState();
}

class _DespachoVerificacionViewState extends State<DespachoVerificacionView> {
  late final _codigo = TextEditingController(
    text: widget.producto.codigoOk ? widget.producto.codBarra ?? widget.producto.codigo : '',
  );
  final _serie = TextEditingController();
  final _serieFoco = FocusNode();
  late final List<String> _series = [...widget.producto.series];

  /// Aviso bajo el campo de series (repetida, ya están todas).
  String? _aviso;
  bool _guardando = false;

  DespachoProductoPreparacion get _p => widget.producto;
  int get _total => _p.unidades;

  bool _esCodigoBarras(String s) => s == _p.codBarra?.trim();
  bool _esCodigoProducto(String s) => s.toLowerCase() == _p.codigo.trim().toLowerCase();

  /// Vale el código de barras o el código del producto en el sistema (video del cliente del 10/12).
  bool get _codigoOk {
    final leido = _codigo.text.trim();
    if (leido.isEmpty) return false;
    return _esCodigoBarras(leido) || _esCodigoProducto(leido);
  }

  bool get _codigoMal => _codigo.text.trim().isNotEmpty && !_codigoOk;
  bool get _cambiado => _codigoOk != _p.codigoOk || _series.join('|') != _p.series.join('|');

  @override
  void dispose() {
    _codigo.dispose();
    _serie.dispose();
    _serieFoco.dispose();
    super.dispose();
  }

  void _alCambiarCodigo({bool teclado = true}) {
    setState(() {});
    if (_codigoOk) {
      HapticFeedback.mediumImpact();
      // Como en la web: con el código bueno se sigue con las series.
      if (teclado && _series.length < _total) _serieFoco.requestFocus();
    }
  }

  /// Lo leído con la cámara no abre el teclado (video del cliente del 12/12): tapaba la lista y no se veía el código
  /// que se acababa de escanear. Al volver de la cámara el campo que tenía el cursor lo recupera, así que se le quita.
  void _sinTeclado() => FocusManager.instance.primaryFocus?.unfocus();

  void _agregarSerie([String? leida]) {
    final s = (leida ?? _serie.text).trim();
    _serie.clear();
    if (s.isEmpty) return;
    setState(() {
      // El código del producto no es la serie de una unidad (captura del cliente del 14/12).
      // Lo escrito en "Código de barras" tampoco es una serie, aunque sea de otro producto (video del cliente del 15/12).
      if (_esCodigoBarras(s) || s == _codigo.text.trim()) {
        _aviso = 'Es el código de barras, no la serie';
      } else if (_esCodigoProducto(s)) {
        _aviso = 'Es el código, no la serie';
      } else if (_series.contains(s)) {
        _aviso = 'Serie ya registrada';
      } else if (_series.length >= _total) {
        _aviso = 'Ya están todas las unidades';
      } else {
        _aviso = null;
        _series.add(s);
        HapticFeedback.selectionClick();
      }
    });
    // Escrita a mano o con pistola lectora, el cursor sigue en el campo para la siguiente.
    if (leida == null && _series.length < _total) _serieFoco.requestFocus();
  }

  Future<void> _guardar({required bool confirmar}) async {
    setState(() => _guardando = true);
    final ok = await widget.onGuardar(codigoOk: _codigoOk, series: [..._series], confirmar: confirmar);
    if (!ok && mounted) setState(() => _guardando = false);
  }

  /// Volver: con cambios se guarda el avance (sin confirmar); sin cambios, nada.
  void _volver() {
    if (_guardando) return;
    if (widget.editable && _cambiado) {
      _guardar(confirmar: false);
    } else {
      widget.onVolver();
    }
  }

  /// Título de una sección y, a la derecha, su estado: en una sola línea, así nada se mueve al cambiar.
  Widget _seccion(BuildContext context, String titulo, {String? derecha, Color? colorDerecha}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        children: [
          Text(titulo, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              derecha ?? '',
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: colorDerecha ?? theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  /// Los campos de esta pantalla (diseño del cliente): blancos y con borde.
  InputDecoration _campo(BuildContext context, {required String hint, Widget? prefijo, Widget? sufijo, bool mal = false}) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder borde(Color color, [double ancho = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color, width: ancho),
    );
    return InputDecoration(
      hintText: hint,
      hintMaxLines: 1,
      // Chica para que el aviso del campo entre entero junto a los dos botones.
      hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      prefixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 24),
      prefixIcon: prefijo,
      suffixIcon: sufijo,
      counterText: '',
      enabledBorder: borde(mal ? scheme.error : scheme.outlineVariant),
      disabledBorder: borde(scheme.outlineVariant),
      focusedBorder: borde(mal ? scheme.error : scheme.primary, 1.6),
    );
  }

  /// El botón celeste de la cámara, a la derecha de cada campo.
  Widget _escanear(BuildContext context, ValueChanged<String> onScanned) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: BarcodeScanButton(
        onScanned: onScanned,
        enabled: widget.editable,
        style: IconButton.styleFrom(
          fixedSize: const Size(48, 48),
          disabledBackgroundColor: scheme.primaryContainer.withValues(alpha: 0.5),
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }

  /// Solicitado, verificado y pendiente, con su barra (diseño del cliente).
  Widget _resumen(BuildContext context, int verificadas) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final verde = despachoVerde(context);
    Widget dato(String etiqueta, String valor, [Color? color]) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text(
            valor,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    return Container(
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
              dato('Solicitado', formatQuantity(_p.cantidad)),
              dato('Verificado', '$verificadas', verde),
              dato('Pendiente', '${(_total - verificadas).clamp(0, _total)}'),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: _total == 0 ? 0 : (verificadas / _total).clamp(0.0, 1.0),
                    minHeight: 6,
                    color: verde,
                    backgroundColor: scheme.outlineVariant,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Sin redondear hacia arriba: 100% solo cuando están todas.
              Text(
                '${_total == 0 ? 0 : verificadas.clamp(0, _total) * 100 ~/ _total}%',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (_p.verificado) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.check_circle_outline, color: verde, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Producto confirmado',
                    style: TextStyle(color: verde, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// "Unidad 01" con su serie o "Pendiente" y el círculo punteado.
  Widget _unidad(BuildContext context, int i) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = i < _series.length ? _series[i] : null;
    final texto = s ?? (_p.verificado ? 'Sin serie' : 'Pendiente');
    // Las unidades van juntas en un solo recuadro, separadas con líneas: cada fila dibuja su parte.
    final linea = BorderSide(color: scheme.outlineVariant);
    final primera = i == 0;
    final ultima = i == _total - 1;
    const radio = Radius.circular(12);
    return Container(
      padding: const EdgeInsets.only(left: 14),
      constraints: const BoxConstraints(minHeight: 48),
      foregroundDecoration: _RecuadroDeFila(color: linea.color, primera: primera, ultima: ultima, radio: radio),
      child: Row(
        children: [
          Text(
            'Unidad ${'${i + 1}'.padLeft(2, '0')}',
            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: s != null
                  ? Text(
                      texto,
                      textAlign: TextAlign.end,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    )
                  // "Pendiente" en su etiqueta gris.
                  : Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        texto,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 8),
          if (s == null) ...[
            if (!_p.verificado)
              CustomPaint(size: const Size.square(18), painter: _CirculoPunteado(scheme.onSurfaceVariant)),
            const SizedBox(width: 16),
          ] else ...[
            Icon(Icons.check_circle, size: 20, color: despachoVerde(context)),
            if (widget.editable && !_guardando)
              IconButton(
                tooltip: 'Quitar serie',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => setState(() {
                  _series.removeAt(i);
                  _aviso = null;
                }),
              )
            else
              const SizedBox(width: 16),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final verde = despachoVerde(context);
    final verificadas = _p.verificado ? _total : _series.length;
    final completas = _series.length >= _total;

    final cabecera = <Widget>[
      _resumen(context, verificadas),
      _seccion(
        context,
        'Código de barras',
        derecha: _codigoOk ? 'Coincide' : (_codigoMal ? 'No coincide' : null),
        colorDerecha: _codigoOk ? verde : scheme.error,
      ),
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('codigo-barras'),
              controller: _codigo,
              enabled: widget.editable && !_guardando,
              // Texto libre como la web: hay códigos de barras con letras.
              keyboardType: TextInputType.visiblePassword,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              onChanged: (_) => _alCambiarCodigo(),
              onSubmitted: (_) => _serieFoco.requestFocus(),
              decoration: _campo(
                context,
                hint: widget.editable ? 'Escanear o ingresar código' : 'Sin código escaneado',
                prefijo: const Icon(CupertinoIcons.barcode),
                sufijo: _codigoOk
                    ? Icon(Icons.check_circle, color: verde)
                    : (_codigoMal ? Icon(Icons.cancel, color: scheme.error) : null),
                mal: _codigoMal,
              ),
            ),
          ),
          _escanear(context, (code) {
            _sinTeclado();
            _codigo.text = code.trim();
            _alCambiarCodigo(teclado: false);
          }),
        ],
      ),
      _seccion(
        context,
        'Números de serie',
        derecha: _aviso ?? '${_series.length} de $_total registrados',
        colorDerecha: _aviso == null ? null : scheme.error,
      ),
      // Ya confirmado (o para quien solo mira) la pantalla es la misma, con los campos y botones apagados.
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('numero-serie'),
              controller: _serie,
              focusNode: _serieFoco,
              enabled: widget.editable && !completas && !_guardando,
              maxLength: 100,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _agregarSerie(),
              decoration: _campo(
                context,
                hint: completas
                    ? 'Ya están todas las unidades'
                    : widget.editable
                    ? 'Escanear o ingresar serie'
                    : _series.isEmpty
                    ? 'Sin series escaneadas'
                    : 'Series registradas',
                prefijo: const Icon(Icons.pin_outlined),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Agregar serie',
            icon: const Icon(Icons.add),
            // Celeste sin borde, como el de la cámara (ejemplo del cliente).
            style: IconButton.styleFrom(
              fixedSize: const Size(48, 48),
              backgroundColor: scheme.primaryContainer,
              disabledBackgroundColor: scheme.primaryContainer.withValues(alpha: 0.5),
              foregroundColor: scheme.onSurface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: !widget.editable || completas || _guardando ? null : _agregarSerie,
          ),
          _escanear(context, (code) {
            _sinTeclado();
            if (!completas) _agregarSerie(code);
          }),
        ],
      ),
      const SizedBox(height: 14),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _volver();
      },
      child: Material(
        color: scheme.surfaceContainerLowest,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 4),
              child: Row(
                children: [
                  IconButton(tooltip: 'Volver', icon: const Icon(Icons.arrow_back), onPressed: _volver),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verificación de producto',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        // Qué producto se está verificando (tocando la foto se ve en grande).
                        Text(
                          [_p.codigo, _p.categoria, _p.marca].whereType<String>().join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  DespachoFotoProducto(img: _p.img, codigo: _p.codigo, nombre: _p.nombre, size: 40),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                itemCount: cabecera.length + _total,
                itemBuilder: (context, i) =>
                    i < cabecera.length ? cabecera[i] : _unidad(context, i - cabecera.length),
              ),
            ),
            DespachoPie(
              secundario: 'Volver',
              iconoSecundario: Icons.arrow_back,
              onSecundario: _volver,
              principal: 'Confirmar producto',
              iconoPrincipal: Icons.check,
              onPrincipal: widget.editable ? () => _guardar(confirmar: true) : null,
              cargando: _guardando,
            ),
          ],
        ),
      ),
    );
  }
}

/// El borde de una fila dentro de un recuadro de filas: los lados, la línea de abajo y, en la primera y la última,
/// las esquinas redondeadas.
class _RecuadroDeFila extends Decoration {
  final Color color;
  final bool primera;
  final bool ultima;
  final Radius radio;
  const _RecuadroDeFila({required this.color, required this.primera, required this.ultima, required this.radio});

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _PintorDeFila(this);
}

class _PintorDeFila extends BoxPainter {
  final _RecuadroDeFila d;
  _PintorDeFila(this.d);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final area = offset & configuration.size!;
    final pincel = Paint()
      ..color = d.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    // El recuadro se alarga fuera de la fila por donde sigue otra y se recorta: así solo quedan sus lados.
    final recuadro = Rect.fromLTRB(
      area.left + 0.5,
      d.primera ? area.top + 0.5 : area.top - 20,
      area.right - 0.5,
      d.ultima ? area.bottom - 0.5 : area.bottom + 20,
    );
    canvas
      ..save()
      ..clipRect(area)
      ..drawRRect(RRect.fromRectAndRadius(recuadro, d.radio), pincel);
    if (!d.ultima) canvas.drawLine(area.bottomLeft.translate(0, -0.5), area.bottomRight.translate(0, -0.5), pincel);
    canvas.restore();
  }
}

/// El círculo punteado de una unidad pendiente.
class _CirculoPunteado extends CustomPainter {
  final Color color;
  const _CirculoPunteado(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const trazos = 8;
    const paso = 2 * math.pi / trazos;
    final pincel = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    final area = (Offset.zero & size).deflate(1);
    for (var i = 0; i < trazos; i++) {
      canvas.drawArc(area, i * paso, paso * 0.5, false, pincel);
    }
  }

  @override
  bool shouldRepaint(_CirculoPunteado old) => old.color != color;
}
