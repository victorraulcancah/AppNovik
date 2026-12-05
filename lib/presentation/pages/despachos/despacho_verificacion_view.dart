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
        _aviso = 'La serie $s ya está registrada';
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

  Widget _seccion(BuildContext context, String titulo, {String? derecha}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(titulo, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          ),
          if (derecha != null)
            Text(derecha, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _unidad(BuildContext context, int i) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = i < _series.length ? _series[i] : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.only(left: 12),
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Text(
            'Unidad ${'${i + 1}'.padLeft(2, '0')}',
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              s ?? 'Pendiente de escaneo',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: s != null ? FontWeight.w600 : null,
                color: s != null ? scheme.onSurface : scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (s != null && widget.editable && !_guardando)
            IconButton(
              tooltip: 'Quitar serie',
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => setState(() {
                _series.removeAt(i);
                _aviso = null;
              }),
            )
          else
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: s != null ? despachoVerde(context) : scheme.outline,
                ),
              ),
            ),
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
      Row(
        children: [
          DespachoFotoProducto(img: _p.img, codigo: _p.codigo, nombre: _p.nombre, size: 64),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_p.codigo, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(_p.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
                Text(
                  [_p.categoria ?? 'Sin categoría', ?_p.marca].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
      const Divider(height: 24),
      Row(
        children: [
          Expanded(
            child: DespachoDato(etiqueta: 'Solicitado', valor: formatQuantity(_p.cantidad)),
          ),
          Expanded(
            child: DespachoDato(etiqueta: 'Verificado', valor: '$verificadas', color: verde),
          ),
          Expanded(
            child: DespachoDato(etiqueta: 'Pendiente', valor: '${(_total - verificadas).clamp(0, _total)}'),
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
      _seccion(context, 'Código de barras'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: _codigo,
              enabled: widget.editable && tieneCodigo && !_guardando,
              // Texto libre como la web: hay códigos de barras con letras.
              keyboardType: TextInputType.visiblePassword,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              onChanged: (_) => _alCambiarCodigo(),
              onSubmitted: (_) => _serieFoco.requestFocus(),
              decoration: InputDecoration(
                labelText: tieneCodigo ? 'Código de barras' : 'Sin código de barras',
                hintText: _p.codBarra ?? '—',
                prefixIcon: const Icon(Icons.qr_code_2),
                // Siempre con su línea de ayuda: el campo no cambia de alto al escribir.
                helperText: !tieneCodigo
                    ? 'El producto no tiene código de barras registrado.'
                    : _codigoOk
                    ? 'Coincide con el del sistema'
                    : 'Escanea el código de barras del producto.',
                errorText: _codigoMal ? 'No coincide' : null,
                suffixIcon: _codigoOk ? Icon(Icons.check_circle, color: verde) : null,
              ),
            ),
          ),
          if (widget.editable && tieneCodigo) ...[
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: BarcodeScanButton(
                onScanned: (code) {
                  _codigo.text = code.trim();
                  _alCambiarCodigo();
                },
              ),
            ),
          ],
        ],
      ),
      _seccion(context, 'Números de serie', derecha: '${_series.length} de $_total registrados'),
      if (widget.editable) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _serie,
                focusNode: _serieFoco,
                enabled: !completas && !_guardando,
                maxLength: 100,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _agregarSerie(),
                decoration: InputDecoration(
                  labelText: 'Escanear número de serie',
                  prefixIcon: const Icon(Icons.pin_outlined),
                  counterText: '',
                  helperText: _aviso == null ? (completas ? 'Ya están todas las unidades' : ' ') : null,
                  errorText: _aviso,
                  suffixIcon: IconButton(
                    tooltip: 'Agregar serie',
                    icon: const Icon(Icons.add),
                    onPressed: completas ? null : _agregarSerie,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: BarcodeScanButton(onScanned: completas ? (_) {} : _agregarSerie),
            ),
          ],
        ),
        const SizedBox(height: 6),
      ],
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _volver();
      },
      child: Column(
        children: [
          Material(
            color: scheme.surfaceContainerLowest,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
              child: Row(
                children: [
                  IconButton(tooltip: 'Volver', icon: const Icon(Icons.arrow_back), onPressed: _volver),
                  Expanded(
                    child: Text(
                      'Verificación de producto',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          Expanded(
            child: ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              itemCount: cabecera.length + _total,
              itemBuilder: (context, i) => i < cabecera.length ? cabecera[i] : _unidad(context, i - cabecera.length),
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
    );
  }
}
