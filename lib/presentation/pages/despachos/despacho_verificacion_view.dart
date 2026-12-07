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
  late final _codigo = TextEditingController(text: widget.producto.codigoOk ? widget.producto.codBarra ?? '' : '');
  final _serie = TextEditingController();
  final _serieFoco = FocusNode();
  late final List<String> _series = [...widget.producto.series];

  /// Aviso bajo el campo de series (repetida, ya están todas).
  String? _aviso;
  bool _guardando = false;

  DespachoProductoPreparacion get _p => widget.producto;
  int get _total => _p.unidades;

  bool get _codigoOk => _p.codBarra != null && _codigo.text.trim() == _p.codBarra!.trim();
  bool get _codigoMal => _codigo.text.trim().isNotEmpty && !_codigoOk;
  bool get _cambiado => _codigoOk != _p.codigoOk || _series.join('|') != _p.series.join('|');

  @override
  void dispose() {
    _codigo.dispose();
    _serie.dispose();
    _serieFoco.dispose();
    super.dispose();
  }

  void _alCambiarCodigo() {
    setState(() {});
    if (_codigoOk) {
      HapticFeedback.mediumImpact();
      // Como en la web: con el código bueno se sigue con las series.
      if (_series.length < _total) _serieFoco.requestFocus();
    }
  }

  void _agregarSerie([String? leida]) {
    final s = (leida ?? _serie.text).trim();
    _serie.clear();
    if (s.isEmpty) return;
    setState(() {
      if (_series.contains(s)) {
        _aviso = 'Serie ya registrada';
      } else if (_series.length >= _total) {
        _aviso = 'Ya están todas las unidades';
      } else {
        _aviso = null;
        _series.add(s);
        HapticFeedback.selectionClick();
      }
    });
    if (_series.length < _total) _serieFoco.requestFocus();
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
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Row(
        children: [
          Text(titulo, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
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
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: ancho),
    );
    return InputDecoration(
      hintText: hint,
      hintMaxLines: 1,
      fillColor: scheme.surfaceContainerLowest,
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: BarcodeScanButton(
        onScanned: onScanned,
        style: IconButton.styleFrom(
          fixedSize: const Size(56, 56),
          backgroundColor: dark ? const Color(0xFF1E3A5F) : const Color(0xFFE8F1FF),
          foregroundColor: dark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  Color _fondoSuave(ColorScheme scheme) => scheme.surfaceContainerHighest.withValues(alpha: 0.55);

  /// Solicitado, verificado y pendiente, con su barra (diseño del cliente).
  Widget _resumen(BuildContext context, int verificadas) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final verde = despachoVerde(context);
    Widget dato(String etiqueta, String valor, [Color? color]) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          Text(
            valor,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _fondoSuave(scheme), borderRadius: BorderRadius.circular(16)),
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
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: _total == 0 ? 0 : (verificadas / _total).clamp(0.0, 1.0),
              minHeight: 6,
              color: verde,
              backgroundColor: scheme.outlineVariant,
            ),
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
    final tenue = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.only(left: 16),
      constraints: const BoxConstraints(minHeight: 56),
      decoration: BoxDecoration(color: _fondoSuave(scheme), borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Text(
            'Unidad ${'${i + 1}'.padLeft(2, '0')}',
            style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              s ?? (_p.verificado ? 'Sin serie' : 'Pendiente'),
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: s == null ? tenue : theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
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
    final tieneCodigo = _p.codBarra != null;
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
              enabled: widget.editable && tieneCodigo && !_guardando,
              // Texto libre como la web: hay códigos de barras con letras.
              keyboardType: TextInputType.visiblePassword,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              onChanged: (_) => _alCambiarCodigo(),
              onSubmitted: (_) => _serieFoco.requestFocus(),
              decoration: _campo(
                context,
                hint: tieneCodigo ? 'Escanear o ingresar código' : 'Sin código de barras',
                prefijo: const Icon(CupertinoIcons.barcode),
                sufijo: _codigoOk
                    ? Icon(Icons.check_circle, color: verde)
                    : (_codigoMal ? Icon(Icons.cancel, color: scheme.error) : null),
                mal: _codigoMal,
              ),
            ),
          ),
          if (widget.editable && tieneCodigo)
            _escanear(context, (code) {
              _codigo.text = code.trim();
              _alCambiarCodigo();
            }),
        ],
      ),
      _seccion(
        context,
        'Números de serie',
        derecha: _aviso ?? '${_series.length} de $_total registrados',
        colorDerecha: _aviso == null ? null : scheme.error,
      ),
      if (widget.editable) ...[
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('numero-serie'),
                controller: _serie,
                focusNode: _serieFoco,
                enabled: !completas && !_guardando,
                maxLength: 100,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _agregarSerie(),
                decoration: _campo(
                  context,
                  hint: completas ? 'Ya están todas las unidades' : 'Escanear o ingresar serie',
                  sufijo: IconButton(
                    tooltip: 'Agregar serie',
                    icon: const Icon(Icons.add),
                    onPressed: completas ? null : _agregarSerie,
                  ),
                ),
              ),
            ),
            _escanear(context, completas ? (_) {} : _agregarSerie),
          ],
        ),
        const SizedBox(height: 14),
      ],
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
                          '${_p.codigo} · ${_p.nombre}',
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
              principal: widget.editable ? 'Confirmar producto' : null,
              iconoPrincipal: Icons.check,
              onPrincipal: () => _guardar(confirmar: true),
              cargando: _guardando,
            ),
          ],
        ),
      ),
    );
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
